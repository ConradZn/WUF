import Foundation
import CryptoKit

struct WindowsISOInfo: Equatable, Sendable {
    let url: URL
    let fileName: String
    let fileSizeBytes: UInt64
    let volumeLabel: String
    let detectedOS: String          // e.g. "Windows 11 (x64)"
    let architecture: String        // "x64", "ARM64", "x86"
    let installImageName: String?   // "install.wim" or "install.esd"
    let installImageSizeBytes: UInt64
    let hasBootWim: Bool
    let hasUEFIBoot: Bool
    let totalFilesCount: Int

    var needsSplitForFAT32: Bool {
        installImageSizeBytes > 4_294_967_295
    }

    var formattedISOSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(fileSizeBytes), countStyle: .decimal)
    }

    var formattedInstallImageSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(installImageSizeBytes), countStyle: .decimal)
    }
}

enum WindowsISOInspector {
    enum InspectError: LocalizedError {
        case mountFailed(String)
        case notWindowsISO

        var errorDescription: String? {
            switch self {
            case .mountFailed(let msg): return "Could not mount ISO: \(msg)"
            case .notWindowsISO: return "This ISO does not look like a Windows installation image (missing sources/boot.wim or install.wim/esd)."
            }
        }
    }

    static func mountISO(_ isoURL: URL) throws -> (device: String, mountPoint: URL) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["attach", "-readonly", "-nobrowse", "-noverify", "-plist", isoURL.path]
        let out = Pipe()
        let err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        guard p.terminationStatus == 0,
              let plist = try? PropertyListSerialization.propertyList(from: outData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "hdiutil error"
            throw InspectError.mountFailed(errStr)
        }

        for ent in entities {
            if let mp = ent["mount-point"] as? String, !mp.isEmpty {
                let dev = (ent["dev-entry"] as? String) ?? mp
                return (dev, URL(fileURLWithPath: mp))
            }
        }
        throw InspectError.mountFailed("No mountable volume inside ISO.")
    }

    static func detachISO(deviceOrPath: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        p.arguments = ["detach", "-force", deviceOrPath]
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        try? p.run()
        p.waitUntilExit()
    }

    static func inspect(isoURL: URL) throws -> WindowsISOInfo {
        let fm = FileManager.default
        let attrs = try fm.attributesOfItem(atPath: isoURL.path)
        let isoSize = (attrs[.size] as? NSNumber)?.uint64Value ?? 0

        let (dev, mp) = try mountISO(isoURL)
        defer { detachISO(deviceOrPath: dev) }

        let volumeLabel = mp.lastPathComponent
        let sourcesDir = findCaseInsensitive(named: "sources", in: mp)
        guard let srcDir = sourcesDir else {
            throw InspectError.notWindowsISO
        }

        let bootWim = findCaseInsensitive(named: "boot.wim", in: srcDir)
        let installWim = findCaseInsensitive(named: "install.wim", in: srcDir)
        let installEsd = findCaseInsensitive(named: "install.esd", in: srcDir)
        let installSwm = findCaseInsensitive(named: "install.swm", in: srcDir)
        let mainInstall = installWim ?? installEsd ?? installSwm

        guard bootWim != nil || mainInstall != nil else {
            throw InspectError.notWindowsISO
        }

        var installSize: UInt64 = 0
        if let mi = mainInstall, let a = try? fm.attributesOfItem(atPath: mi.path) {
            installSize = (a[.size] as? NSNumber)?.uint64Value ?? 0
        }

        // Detect UEFI boot & architecture
        var arch = "x64"
        var hasUEFI = false
        if let efiDir = findCaseInsensitive(named: "efi", in: mp),
           let bootDir = findCaseInsensitive(named: "boot", in: efiDir) {
            if findCaseInsensitive(named: "bootx64.efi", in: bootDir) != nil {
                arch = "x64"
                hasUEFI = true
            } else if findCaseInsensitive(named: "bootaa64.efi", in: bootDir) != nil {
                arch = "ARM64"
                hasUEFI = true
            } else if findCaseInsensitive(named: "bootia32.efi", in: bootDir) != nil {
                arch = "x86"
                hasUEFI = true
            }
        }

        // Heuristic Windows version detection from filename / label / install.wim XML header
        let lowerHint = (isoURL.lastPathComponent + " " + volumeLabel)
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        var osName = "Windows"
        if lowerHint.contains("win11") || lowerHint.contains("windows 11") || lowerHint.contains("windows11") || lowerHint.contains("27h2") || lowerHint.contains("27h1") || lowerHint.contains("26h2") || lowerHint.contains("26h1") || lowerHint.contains("25h2") || lowerHint.contains("24h2") || lowerHint.contains("23h2") || lowerHint.contains("22h2 11") {
            osName = "Windows 11"
        } else if lowerHint.contains("win10") || lowerHint.contains("windows 10") || lowerHint.contains("windows10") {
            osName = "Windows 10"
        } else if lowerHint.contains("win7") || lowerHint.contains("windows 7") {
            osName = "Windows 7"
        } else if lowerHint.contains("win8") || lowerHint.contains("windows 8") {
            osName = "Windows 8.1"
        } else if let mi = mainInstall, let wimGuess = sniffWimOSName(at: mi) {
            osName = wimGuess
        } else if lowerHint.contains("cccoma") {
            osName = "Windows 10 / 11"
        }

        var fileCount = 0
        if let en = fm.enumerator(at: mp, includingPropertiesForKeys: [.isRegularFileKey], options: []) {
            for case let u as URL in en {
                if (try? u.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    fileCount += 1
                }
            }
        }

        return WindowsISOInfo(
            url: isoURL,
            fileName: isoURL.lastPathComponent,
            fileSizeBytes: isoSize,
            volumeLabel: volumeLabel,
            detectedOS: "\(osName) (\(arch))",
            architecture: arch,
            installImageName: mainInstall?.lastPathComponent,
            installImageSizeBytes: installSize,
            hasBootWim: bootWim != nil,
            hasUEFIBoot: hasUEFI,
            totalFilesCount: fileCount
        )
    }

    static func computeSHA256(url: URL, onProgress: @escaping @Sendable (Double) -> Void) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let total = Double((attrs[.size] as? NSNumber)?.uint64Value ?? 1)
        var hasher = SHA256()
        var readSoFar: Double = 0
        let chunkSize = 4 * 1024 * 1024
        while true {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
            readSoFar += Double(chunk.count)
            onProgress(min(1.0, readSoFar / max(1, total)))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func findCaseInsensitive(named target: String, in dir: URL) -> URL? {
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return nil
        }
        let lower = target.lowercased()
        return items.first { $0.lastPathComponent.lowercased() == lower }
    }

    /// Reads the tail of a WIM file where Microsoft stores UTF-16LE XML metadata (`<NAME>Windows 11 Pro</NAME>`).
    private static func sniffWimOSName(at url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        let end = (try? fh.seekToEnd()) ?? 0
        let tailLen: UInt64 = min(end, 256 * 1024)
        guard tailLen > 64 else { return nil }
        try? fh.seek(toOffset: end - tailLen)
        guard let data = try? fh.readToEnd(),
              let utf16 = String(data: data, encoding: .utf16LittleEndian) else {
            return nil
        }
        if utf16.contains("Windows 11") { return "Windows 11" }
        if utf16.contains("Windows 10") { return "Windows 10" }
        if utf16.contains("Windows Server") { return "Windows Server" }
        return nil
    }
}
