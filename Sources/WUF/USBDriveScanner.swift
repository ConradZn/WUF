import Foundation

struct USBDrive: Identifiable, Hashable, Sendable {
    let deviceID: String          // e.g. "disk4"
    let mediaName: String         // e.g. "SanDisk Ultra USB 3.2"
    let sizeBytes: UInt64
    let busProtocol: String       // e.g. "USB"
    let partitionScheme: String   // e.g. "GUID_partition_scheme"
    let mountPoints: [String]

    var id: String { deviceID }
    var devPath: String { "/dev/\(deviceID)" }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(sizeBytes), countStyle: .decimal)
    }

    var displayLabel: String {
        "\(mediaName) · \(formattedSize) (\(deviceID))"
    }
}

enum USBDriveScanner {
    /// Lists ONLY safe, external, physical, removable USB drives (never internal macOS disks or disk images).
    static func scanExternalUSBDrives() -> [USBDrive] {
        guard let listData = runCapture("/usr/sbin/diskutil", ["list", "-plist", "external", "physical"]),
              let plist = try? PropertyListSerialization.propertyList(from: listData, format: nil) as? [String: Any],
              let wholeDisks = plist["WholeDisks"] as? [String] else {
            return []
        }

        let bootWhole = detectBootWholeDisk()
        var results: [USBDrive] = []

        for dev in wholeDisks {
            guard isSafeWholeDisk(dev), dev != bootWhole else { continue }
            guard let infoData = runCapture("/usr/sbin/diskutil", ["info", "-plist", dev]),
                  let info = try? PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any] else {
                continue
            }

            // Hard safety gates: must be external, not internal, not virtual/disk image, >= 3.5 GB
            let isInternal = (info["Internal"] as? Bool) ?? true
            let isVirtual = (info["VirtualOrPhysical"] as? String)?.lowercased() == "virtual"
            let mediaType = ((info["MediaType"] as? String) ?? "").lowercased()
            let bus = (info["BusProtocol"] as? String) ?? ""
            let busLower = bus.lowercased()
            let totalSize = (info["TotalSize"] as? NSNumber)?.uint64Value ?? 0

            if isInternal || isVirtual { continue }
            if mediaType.contains("disk image") || busLower.contains("disk image") { continue }
            if totalSize < 3_500_000_000 { continue }

            let name = ((info["MediaName"] as? String) ?? (info["IORegistryEntryName"] as? String) ?? "USB Drive")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let scheme = (info["Content"] as? String) ?? "Unknown"

            // Collect any mount points on partitions of this disk
            var mounts: [String] = []
            if let all = plist["AllDisksAndPartitions"] as? [[String: Any]] {
                for entry in all where (entry["DeviceIdentifier"] as? String) == dev {
                    if let mp = entry["MountPoint"] as? String, !mp.isEmpty { mounts.append(mp) }
                    if let parts = entry["Partitions"] as? [[String: Any]] {
                        for p in parts {
                            if let mp = p["MountPoint"] as? String, !mp.isEmpty { mounts.append(mp) }
                        }
                    }
                }
            }

            results.append(USBDrive(
                deviceID: dev,
                mediaName: name.isEmpty ? "External USB Drive" : name,
                sizeBytes: totalSize,
                busProtocol: bus.isEmpty ? "USB" : bus,
                partitionScheme: scheme,
                mountPoints: mounts
            ))
        }

        return results.sorted { $0.deviceID < $1.deviceID }
    }

    static func detectBootWholeDisk() -> String? {
        guard let data = runCapture("/usr/sbin/diskutil", ["info", "-plist", "/"]),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        if let stores = plist["APFSPhysicalStores"] as? [[String: Any]],
           let first = stores.first?["APFSPhysicalStore"] as? String,
           let range = first.range(of: "^disk[0-9]+", options: .regularExpression) {
            return String(first[range])
        }
        return plist["ParentWholeDisk"] as? String
    }

    static func isSafeWholeDisk(_ s: String) -> Bool {
        s.range(of: "^disk[0-9]+$", options: .regularExpression) != nil
    }

    static func runCapture(_ path: String, _ args: [String]) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? data : nil
    }
}
