import Foundation

enum USBPartitionMode: String, CaseIterable, Identifiable, Sendable {
    case fat32Split  // MBR (or GPT -noEFI >2TiB): Single FAT32 (WUFWIN), auto-splits >4GB install.wim via wimlib-imagex
    case exfatSingle // MBR (or GPT -noEFI >2TiB): Single ExFAT (WUFWIN)
    var id: String { rawValue }
}

struct FlashProgress: Sendable {
    let fraction: Double      // 0.0 ... 1.0
    let statusText: String
    let bytesCopied: UInt64
    let totalBytes: UInt64
    let speedMBps: Double
}

enum USBFlasherError: LocalizedError {
    case cancelled
    case unsafeDrive
    case missingWimlib
    case formatFailed(String)
    case mountMissing(String)
    case copyFailed(String)

    var errorDescription: String? {
        switch self {
        case .cancelled: return "Flashing cancelled by user."
        case .unsafeDrive: return "Refusing to format an unsafe or internal disk."
        case .missingWimlib: return "install.wim is larger than 4 GB and wimlib-imagex was not found. Use UEFI Dual-Partition mode (no tools required) or run `brew install wimlib`."
        case .formatFailed(let m): return "Could not partition USB drive: \(m)"
        case .mountMissing(let m): return "Formatted partition did not mount: \(m)"
        case .copyFailed(let m): return "File copy failed: \(m)"
        }
    }
}

final class FlashCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancelled = false
    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }
    func cancel() {
        lock.lock(); _cancelled = true; lock.unlock()
    }
}

enum USBFlasherEngine {
    static func findWimlib() -> String? {
        let candidates = [
            Bundle.main.resourcePath.map { "\($0)/wimlib-imagex" } ?? "",
            "/opt/homebrew/bin/wimlib-imagex",
            "/usr/local/bin/wimlib-imagex"
        ]
        for c in candidates where !c.isEmpty && FileManager.default.isExecutableFile(atPath: c) {
            return c
        }
        return nil
    }

    static func flash(
        iso: WindowsISOInfo,
        drive: USBDrive,
        mode: USBPartitionMode,
        tweaks: WindowsTweaksConfig,
        cancelToken: FlashCancellation,
        onLog: @escaping @Sendable (String) -> Void,
        onProgress: @escaping @Sendable (FlashProgress) -> Void
    ) throws {
        // Hard safety gate: re-verify external disk ID is not boot disk
        guard USBDriveScanner.isSafeWholeDisk(drive.deviceID),
              drive.deviceID != USBDriveScanner.detectBootWholeDisk() else {
            throw USBFlasherError.unsafeDrive
        }

        let wimlibPath = findWimlib()
        if mode == .fat32Split && iso.needsSplitForFAT32 && wimlibPath == nil {
            throw USBFlasherError.missingWimlib
        }

        onLog("Mounting ISO: \(iso.fileName)…")
        onProgress(FlashProgress(fraction: 0.02, statusText: "Mounting Windows ISO…", bytesCopied: 0, totalBytes: iso.fileSizeBytes, speedMBps: 0))
        let (isoDev, isoMP) = try WindowsISOInspector.mountISO(iso.url)
        defer {
            WindowsISOInspector.detachISO(deviceOrPath: isoDev)
            onLog("Detached ISO image.")
        }

        if cancelToken.isCancelled { throw USBFlasherError.cancelled }

        // Step 1: Partition USB drive cleanly with macOS admin prompt
        onLog("Formatting /dev/\(drive.deviceID) (\(drive.mediaName)) using \(mode.rawValue)…")
        onProgress(FlashProgress(fraction: 0.06, statusText: "Partitioning \(drive.mediaName)…", bytesCopied: 0, totalBytes: iso.fileSizeBytes, speedMBps: 0))

        // Automatically choose FAT32 (MBR + wimlib auto-split for >4 GB install.wim — 100% UEFI & Secure Boot).
        // Only fall back to ExFAT if the ISO contains a solid >4 GB install.esd (which wimlib cannot split).
        let isSolidOversizedESD = iso.needsSplitForFAT32 && (iso.installImageName?.lowercased().hasSuffix(".esd") == true)
        let effectiveMode: USBPartitionMode = isSolidOversizedESD ? .exfatSingle : .fat32Split

        let useGPTNoEFI = drive.sizeBytes > 2_199_023_255_552
        let diskCmd: String
        switch effectiveMode {
        case .fat32Split:
            if useGPTNoEFI {
                diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk -noEFI MS-DOS WUFWIN GPT /dev/\(drive.deviceID)"
            } else {
                diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk MS-DOS WUFWIN MBR /dev/\(drive.deviceID)"
            }
        case .exfatSingle:
            if useGPTNoEFI {
                diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk -noEFI ExFAT WUFWIN GPT /dev/\(drive.deviceID)"
            } else {
                diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk ExFAT WUFWIN MBR /dev/\(drive.deviceID)"
            }
        }
        onLog("[Start] Formatting /dev/\(drive.deviceID) (\(effectiveMode == .fat32Split ? "FAT32" : "ExFAT"), \(useGPTNoEFI ? "GPT -noEFI" : "MBR"))…")

        let osaScript = "do shell script \"\(diskCmd)\" with administrator privileges with prompt \"WUF needs administrator permission to format \(drive.mediaName) (/dev/\(drive.deviceID)).\""
        let (fmtCode, fmtOut, fmtErr) = runProcess("/usr/bin/osascript", ["-e", osaScript])
        if fmtCode != 0 {
            let combined = (fmtErr + "\n" + fmtOut).lowercased()
            if combined.contains("user canceled") || combined.contains("-128") {
                throw USBFlasherError.cancelled
            }
            throw USBFlasherError.formatFailed(fmtErr.isEmpty ? fmtOut : fmtErr)
        }
        onLog("Partitioning completed.")
        Thread.sleep(forTimeInterval: 1.2)

        if cancelToken.isCancelled { throw USBFlasherError.cancelled }

        let fm = FileManager.default
        let startTime = Date()
        let targetVol = try waitForVolume(named: "WUFWIN", timeout: 12)
        fm.createFile(atPath: targetVol.appendingPathComponent(".metadata_never_index").path, contents: nil)
        onLog("[OK] Mounted WUFWIN at \(targetVol.path)")

        let allFiles = enumerateFiles(in: isoMP)
        let totalBytes = allFiles.reduce(UInt64(0)) { $0 + $1.1 }

        // Check free space on target volume before copying
        if let avail = try? targetVol.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity,
           UInt64(max(0, avail)) < totalBytes {
            let needGB = String(format: "%.1f", Double(totalBytes) / 1_000_000_000.0)
            let haveGB = String(format: "%.1f", Double(avail) / 1_000_000_000.0)
            throw USBFlasherError.copyFailed("Not enough space on USB drive (need \(needGB) GB, available \(haveGB) GB).")
        }

        var copied: UInt64 = 0

        switch effectiveMode {
        case .fat32Split:
            let shouldSplit = iso.needsSplitForFAT32
            let copyFiles = shouldSplit ? allFiles.filter { rel, _ in
                let l = rel.lowercased()
                return l != "sources/install.wim" && l != "sources/install.esd"
            } : allFiles

            onLog("[Start] Copying Windows files to WUFWIN…")
            try copyFileList(
                copyFiles, from: isoMP, to: targetVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Copying", cancelToken: cancelToken, onProgress: onProgress
            )
            onLog("[OK] Copied \(copyFiles.count) installation files.")

            if shouldSplit, let wimlib = wimlibPath {
                if cancelToken.isCancelled { throw USBFlasherError.cancelled }
                let srcWim = findInstallImage(in: isoMP)!
                if srcWim.pathExtension.lowercased() == "esd" {
                    throw USBFlasherError.copyFailed("install.esd is larger than 4 GB and uses solid compression that cannot be split for FAT32. Switch File System to ExFAT.")
                }
                let dstSources = targetVol.appendingPathComponent("sources", isDirectory: true)
                try fm.createDirectory(at: dstSources, withIntermediateDirectories: true)
                let dstSwm = dstSources.appendingPathComponent("install.swm")
                onLog("[Start] Splitting \(srcWim.lastPathComponent) (>4 GB) into .swm chunks…")
                try runWimSplitWithProgress(
                    wimlib: wimlib,
                    srcWim: srcWim,
                    dstSwm: dstSwm,
                    dstSources: dstSources,
                    baseCopied: copied,
                    wimSize: iso.installImageSizeBytes,
                    totalBytes: totalBytes,
                    cancelToken: cancelToken,
                    onProgress: onProgress
                )
                copied += iso.installImageSizeBytes
                onLog("[OK] Split install.wim → install.swm completed.")
            }

        case .exfatSingle:
            onLog("[Start] Copying Windows files to WUFWIN (ExFAT)…")
            try copyFileList(
                allFiles, from: isoMP, to: targetVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Copying", cancelToken: cancelToken, onProgress: onProgress
            )
            onLog("[OK] Copied \(allFiles.count) installation files.")
        }

        // WinDiskWriter-style EFI bootloader extraction for older Windows 7/Vista ISOs missing efi/boot/bootx64.efi
        if !iso.hasUEFIBoot, let wimlib = wimlibPath, let srcWim = findInstallImage(in: isoMP) {
            let efiBootDir = targetVol.appendingPathComponent("efi/boot", isDirectory: true)
            try? fm.createDirectory(at: efiBootDir, withIntermediateDirectories: true)
            onLog("[Start] Extracting UEFI bootloader (bootmgfw.efi → efi/boot/bootx64.efi)…")
            let (rc, _, _) = runProcess(wimlib, [
                "extract", srcWim.path, "1",
                "/Windows/Boot/EFI/bootmgfw.efi",
                "--dest-dir=\(efiBootDir.path)", "--no-acls", "--no-attributes"
            ])
            let extracted = efiBootDir.appendingPathComponent("bootmgfw.efi")
            let bootx64 = efiBootDir.appendingPathComponent("bootx64.efi")
            if rc == 0, fm.fileExists(atPath: extracted.path) {
                try? fm.removeItem(at: bootx64)
                try? fm.moveItem(at: extracted, to: bootx64)
                onLog("[OK] Added UEFI bootloader efi/boot/bootx64.efi.")
            }
        }

        if tweaks.isAnyEnabled {
            let xml = UnattendGenerator.generateXML(config: tweaks, architecture: iso.architecture)
            try xml.write(to: targetVol.appendingPathComponent("autounattend.xml"), atomically: true, encoding: .utf8)
            onLog("[OK] Wrote autounattend.xml (Windows 11 patches).")
        }

        // Flush filesystem caches and cleanly eject
        onProgress(FlashProgress(fraction: 0.97, statusText: "Flushing caches & ejecting USB…", bytesCopied: iso.fileSizeBytes, totalBytes: iso.fileSizeBytes, speedMBps: 0))
        onLog("Syncing filesystem buffers…")
        _ = runProcess("/bin/sync", [])
        _ = runProcess("/usr/sbin/diskutil", ["eject", "/dev/\(drive.deviceID)"])
        onLog("Ejected /dev/\(drive.deviceID). Ready to boot!")
        onProgress(FlashProgress(fraction: 1.0, statusText: "Done! You can safely unplug your USB.", bytesCopied: iso.fileSizeBytes, totalBytes: iso.fileSizeBytes, speedMBps: 0))
    }

    private static func waitForVolume(named volName: String, timeout: TimeInterval) throws -> URL {
        let target = URL(fileURLWithPath: "/Volumes/\(volName)")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: target.path) {
                return target
            }
            Thread.sleep(forTimeInterval: 0.35)
        }
        throw USBFlasherError.mountMissing("/Volumes/\(volName) did not appear.")
    }

    private static func enumerateFiles(in root: URL) -> [(String, UInt64)] {
        let fm = FileManager.default
        var list: [(String, UInt64)] = []
        let baseLen = root.path.count + (root.path.hasSuffix("/") ? 0 : 1)
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: []) else {
            return list
        }
        for case let url as URL in en {
            guard let vals = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  vals.isRegularFile == true else { continue }
            let rel = String(url.path.dropFirst(baseLen))
            let sz = UInt64(max(0, vals.fileSize ?? 0))
            list.append((rel, sz))
        }
        return list
    }

    private static func findInstallImage(in root: URL) -> URL? {
        guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil),
              let src = items.first(where: { $0.lastPathComponent.lowercased() == "sources" }),
              let sItems = try? FileManager.default.contentsOfDirectory(at: src, includingPropertiesForKeys: nil) else {
            return nil
        }
        return sItems.first { $0.lastPathComponent.lowercased() == "install.wim" || $0.lastPathComponent.lowercased() == "install.esd" }
    }

    private static func copyFileList(
        _ files: [(String, UInt64)],
        from srcRoot: URL,
        to dstRoot: URL,
        alreadyCopied: inout UInt64,
        totalBytes: UInt64,
        startTime: Date,
        label: String,
        cancelToken: FlashCancellation,
        onProgress: @escaping @Sendable (FlashProgress) -> Void
    ) throws {
        let fm = FileManager.default
        let bufSize = 4 * 1024 * 1024
        var lastEmit = Date.distantPast

        for (rel, _) in files {
            if cancelToken.isCancelled { throw USBFlasherError.cancelled }
            let src = srcRoot.appendingPathComponent(rel)
            let dst = dstRoot.appendingPathComponent(rel)
            try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: dst.path) { try? fm.removeItem(at: dst) }
            fm.createFile(atPath: dst.path, contents: nil)

            let reader = try FileHandle(forReadingFrom: src)
            let writer = try FileHandle(forWritingTo: dst)
            defer {
                try? reader.close()
                try? writer.close()
            }

            while true {
                if cancelToken.isCancelled { throw USBFlasherError.cancelled }
                let chunk = try reader.read(upToCount: bufSize) ?? Data()
                if chunk.isEmpty { break }
                try writer.write(contentsOf: chunk)
                alreadyCopied += UInt64(chunk.count)

                let now = Date()
                if now.timeIntervalSince(lastEmit) >= 0.12 {
                    lastEmit = now
                    let elapsed = max(0.1, now.timeIntervalSince(startTime))
                    let speed = (Double(alreadyCopied) / 1_048_576.0) / elapsed
                    let frac = 0.08 + 0.88 * (Double(alreadyCopied) / Double(max(1, totalBytes)))
                    onProgress(FlashProgress(
                        fraction: min(0.96, frac),
                        statusText: "\(label) \(URL(fileURLWithPath: rel).lastPathComponent)",
                        bytesCopied: alreadyCopied,
                        totalBytes: totalBytes,
                        speedMBps: speed
                    ))
                }
            }
        }
    }

    private static func runWimSplitWithProgress(
        wimlib: String,
        srcWim: URL,
        dstSwm: URL,
        dstSources: URL,
        baseCopied: UInt64,
        wimSize: UInt64,
        totalBytes: UInt64,
        cancelToken: FlashCancellation,
        onProgress: @escaping @Sendable (FlashProgress) -> Void
    ) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: wimlib)
        p.arguments = ["split", srcWim.path, dstSwm.path, "3800"]
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe

        // Drain stdout/stderr concurrently so pipe buffers never block wimlib
        let errLock = NSLock()
        var errBuffer = Data()
        DispatchQueue.global(qos: .utility).async {
            _ = outPipe.fileHandleForReading.readDataToEndOfFile()
        }
        DispatchQueue.global(qos: .utility).async {
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            errLock.lock()
            errBuffer = data
            errLock.unlock()
        }

        do {
            try p.run()
        } catch {
            throw USBFlasherError.copyFailed("Failed to launch wimlib-imagex: \(error.localizedDescription)")
        }

        let fm = FileManager.default
        let splitStart = Date()
        let wimTotalGB = Double(max(1, wimSize)) / 1_000_000_000.0
        var prevBytes: UInt64 = 0
        var prevTime = splitStart
        var smoothSpeedMBps: Double = 0

        let initFrac = 0.08 + 0.88 * (Double(baseCopied) / Double(max(1, totalBytes)))
        onProgress(FlashProgress(
            fraction: min(0.95, initFrac),
            statusText: String(format: "Splitting %@ (0.0 / %.1f GB)…", srcWim.lastPathComponent, wimTotalGB),
            bytesCopied: baseCopied,
            totalBytes: totalBytes,
            speedMBps: 0
        ))

        while p.isRunning {
            if cancelToken.isCancelled {
                p.terminate()
                p.waitUntilExit()
                throw USBFlasherError.cancelled
            }

            Thread.sleep(forTimeInterval: 0.5)

            var swmBytes: UInt64 = 0
            var activePart = "install.swm"
            var partCount = 0
            if let items = try? fm.contentsOfDirectory(at: dstSources, includingPropertiesForKeys: [.fileSizeKey], options: []) {
                let swms = items
                    .filter {
                        let name = $0.lastPathComponent.lowercased()
                        return name.hasPrefix("install") && name.hasSuffix(".swm")
                    }
                    .sorted { $0.lastPathComponent < $1.lastPathComponent }
                partCount = swms.count
                if let last = swms.last {
                    activePart = last.lastPathComponent
                }
                for u in swms {
                    if let sz = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, sz > 0 {
                        swmBytes += UInt64(sz)
                    }
                }
            }

            let now = Date()
            let dt = now.timeIntervalSince(prevTime)
            if dt >= 0.4 {
                if swmBytes > prevBytes {
                    let instSpeed = (Double(swmBytes - prevBytes) / 1_048_576.0) / dt
                    smoothSpeedMBps = smoothSpeedMBps > 0.05 ? (smoothSpeedMBps * 0.65 + instSpeed * 0.35) : instSpeed
                } else {
                    let elapsed = max(0.5, now.timeIntervalSince(splitStart))
                    let avg = (Double(swmBytes) / 1_048_576.0) / elapsed
                    if avg > 0.05 { smoothSpeedMBps = avg }
                }
                prevBytes = swmBytes
                prevTime = now
            }

            let clampedSwm = min(swmBytes, wimSize)
            let combinedCopied = baseCopied + clampedSwm
            let frac = 0.08 + 0.88 * (Double(combinedCopied) / Double(max(1, totalBytes)))
            let writtenGB = Double(clampedSwm) / 1_000_000_000.0
            let status: String
            if partCount > 0 {
                status = String(format: "Splitting %@ → %@ (%.1f / %.1f GB)…", srcWim.lastPathComponent, activePart, writtenGB, wimTotalGB)
            } else {
                status = String(format: "Splitting %@ (%.1f / %.1f GB)…", srcWim.lastPathComponent, writtenGB, wimTotalGB)
            }

            onProgress(FlashProgress(
                fraction: min(0.96, frac),
                statusText: status,
                bytesCopied: combinedCopied,
                totalBytes: totalBytes,
                speedMBps: smoothSpeedMBps
            ))
        }

        p.waitUntilExit()
        if cancelToken.isCancelled {
            throw USBFlasherError.cancelled
        }
        guard p.terminationStatus == 0 else {
            errLock.lock()
            let errStr = String(data: errBuffer, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "exit code \(p.terminationStatus)"
            errLock.unlock()
            throw USBFlasherError.copyFailed("wimlib-imagex split failed: \(errStr)")
        }
    }

    private static func runProcess(_ path: String, _ args: [String]) -> (Int32, String, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        let err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return (1, "", error.localizedDescription) }
        let od = out.fileHandleForReading.readDataToEndOfFile()
        let ed = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: od, encoding: .utf8) ?? "", String(data: ed, encoding: .utf8) ?? "")
    }
}
