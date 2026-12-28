import Foundation

enum USBPartitionMode: String, CaseIterable, Identifiable, Sendable {
    case uefiDual   // GPT: 1.5GB FAT32 (WUFBOOT) + ExFAT (WUFDATA) — Zero external tools, zero >4GB limit!
    case fat32Split // GPT/MBR: Single FAT32 (WUFWIN), splits >4GB install.wim via wimlib-imagex
    case exfatSingle // GPT: Single ExFAT (WUFWIN)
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
            "/opt/homebrew/bin/wimlib-imagex",
            "/usr/local/bin/wimlib-imagex",
            Bundle.main.resourcePath.map { "\($0)/wimlib-imagex" } ?? ""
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

        let diskCmd: String
        switch mode {
        case .uefiDual:
            // Partition 1: 1.5 GB FAT32 for UEFI boot + boot.wim; Partition 2: ExFAT for full Windows installer
            diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil partitionDisk /dev/\(drive.deviceID) GPT MS-DOS WUFBOOT 1500M ExFAT WUFDATA R"
        case .fat32Split:
            diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk MS-DOS WUFWIN GPT /dev/\(drive.deviceID)"
        case .exfatSingle:
            diskCmd = "/usr/sbin/diskutil unmountDisk force /dev/\(drive.deviceID) && /usr/sbin/diskutil eraseDisk ExFAT WUFWIN GPT /dev/\(drive.deviceID)"
        }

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

        switch mode {
        case .uefiDual:
            let bootVol = try waitForVolume(named: "WUFBOOT", timeout: 12)
            let dataVol = try waitForVolume(named: "WUFDATA", timeout: 12)
            onLog("Mounted WUFBOOT at \(bootVol.path) and WUFDATA at \(dataVol.path)")

            // Gather files for WUFBOOT (everything except sources/install.*) + full ISO for WUFDATA
            let allFiles = enumerateFiles(in: isoMP)
            let bootFiles = allFiles.filter { rel, _ in
                let l = rel.lowercased()
                return !(l.hasPrefix("sources/install.") || l.hasPrefix("sources/install_"))
            }
            let totalBytes = bootFiles.reduce(UInt64(0)) { $0 + $1.1 } + allFiles.reduce(UInt64(0)) { $0 + $1.1 }
            var copied: UInt64 = 0

            onLog("Copying UEFI boot files & boot.wim to WUFBOOT…")
            try copyFileList(
                bootFiles, from: isoMP, to: bootVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Writing UEFI boot files…", cancelToken: cancelToken, onProgress: onProgress
            )

            onLog("Copying full Windows installer & install.wim to WUFDATA…")
            try copyFileList(
                allFiles, from: isoMP, to: dataVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Writing Windows installation files…", cancelToken: cancelToken, onProgress: onProgress
            )

            if tweaks.isAnyEnabled {
                let xml = UnattendGenerator.generateXML(config: tweaks, architecture: iso.architecture)
                try xml.write(to: bootVol.appendingPathComponent("autounattend.xml"), atomically: true, encoding: .utf8)
                try xml.write(to: dataVol.appendingPathComponent("autounattend.xml"), atomically: true, encoding: .utf8)
                onLog("Wrote autounattend.xml (Windows 11 tweaks) to WUFBOOT & WUFDATA.")
            }

        case .fat32Split:
            let targetVol = try waitForVolume(named: "WUFWIN", timeout: 12)
            onLog("Mounted WUFWIN at \(targetVol.path)")

            let allFiles = enumerateFiles(in: isoMP)
            let shouldSplit = iso.needsSplitForFAT32
            let copyFiles = shouldSplit ? allFiles.filter { rel, _ in
                let l = rel.lowercased()
                return l != "sources/install.wim" && l != "sources/install.esd"
            } : allFiles

            let totalBytes = allFiles.reduce(UInt64(0)) { $0 + $1.1 }
            var copied: UInt64 = 0

            try copyFileList(
                copyFiles, from: isoMP, to: targetVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Copying Windows files…", cancelToken: cancelToken, onProgress: onProgress
            )

            if shouldSplit, let wimlib = wimlibPath {
                if cancelToken.isCancelled { throw USBFlasherError.cancelled }
                let srcWim = findInstallImage(in: isoMP)!
                let dstSources = targetVol.appendingPathComponent("sources", isDirectory: true)
                try fm.createDirectory(at: dstSources, withIntermediateDirectories: true)
                let dstSwm = dstSources.appendingPathComponent("install.swm")
                onLog("Splitting \(srcWim.lastPathComponent) (>4 GB) into 3.8 GB .swm chunks via wimlib-imagex…")
                onProgress(FlashProgress(fraction: 0.72, statusText: "Splitting install.wim for FAT32…", bytesCopied: copied, totalBytes: totalBytes, speedMBps: 0))
                let (wCode, _, wErr) = runProcess(wimlib, ["split", srcWim.path, dstSwm.path, "3800"])
                guard wCode == 0 else {
                    throw USBFlasherError.copyFailed("wimlib-imagex split failed: \(wErr)")
                }
                onLog("Split install.swm completed.")
            }

            if tweaks.isAnyEnabled {
                let xml = UnattendGenerator.generateXML(config: tweaks, architecture: iso.architecture)
                try xml.write(to: targetVol.appendingPathComponent("autounattend.xml"), atomically: true, encoding: .utf8)
                onLog("Wrote autounattend.xml to WUFWIN.")
            }

        case .exfatSingle:
            let targetVol = try waitForVolume(named: "WUFWIN", timeout: 12)
            onLog("Mounted WUFWIN at \(targetVol.path)")
            let allFiles = enumerateFiles(in: isoMP)
            let totalBytes = allFiles.reduce(UInt64(0)) { $0 + $1.1 }
            var copied: UInt64 = 0

            try copyFileList(
                allFiles, from: isoMP, to: targetVol,
                alreadyCopied: &copied, totalBytes: totalBytes, startTime: startTime,
                label: "Copying Windows files…", cancelToken: cancelToken, onProgress: onProgress
            )

            if tweaks.isAnyEnabled {
                let xml = UnattendGenerator.generateXML(config: tweaks, architecture: iso.architecture)
                try xml.write(to: targetVol.appendingPathComponent("autounattend.xml"), atomically: true, encoding: .utf8)
                onLog("Wrote autounattend.xml to WUFWIN.")
            }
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
