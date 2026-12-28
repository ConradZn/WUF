import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
final class WUFStore: ObservableObject {
    @Published var lang: WUFLang = {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--lang"), idx + 1 < args.count,
           let forced = WUFLang(rawValue: args[idx + 1].lowercased()) {
            return forced
        }
        return WUFLang.detectSystem()
    }()
    @Published var drives: [USBDrive] = []
    @Published var selectedDriveID: String?
    @Published var isoInfo: WindowsISOInfo?
    @Published var isInspectingISO = false
    @Published var isoError: String?

    @Published var partitionMode: USBPartitionMode = .fat32Split
    @Published var tweaks = WindowsTweaksConfig()
    @Published var wimlibAvailable = false

    @Published var isFlashing = false
    @Published var progress = FlashProgress(fraction: 0, statusText: "", bytesCopied: 0, totalBytes: 0, speedMBps: 0)
    @Published var flashSuccess = false
    @Published var flashError: String?

    @Published var logs: [String] = []
    @Published var sha256Value: String?
    @Published var sha256Progress: Double?

    private var cancelToken: FlashCancellation?
    private var mountObs: [NSObjectProtocol] = []

    var l10n: WUFL10n { WUFL10n(lang: lang) }
    var selectedDrive: USBDrive? { drives.first { $0.id == selectedDriveID } }
    var canStartFlash: Bool { isoInfo != nil && selectedDrive != nil && !isFlashing && !isInspectingISO }

    init() {
        wimlibAvailable = USBFlasherEngine.findWimlib() != nil
        refreshDrives()
        observeVolumes()
    }

    func appendLog(_ msg: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        logs.append("[\(df.string(from: Date()))] \(msg)")
    }

    func refreshDrives() {
        Task.detached {
            let found = USBDriveScanner.scanExternalUSBDrives()
            await MainActor.run {
                self.drives = found
                if let cur = self.selectedDriveID, !found.contains(where: { $0.id == cur }) {
                    self.selectedDriveID = found.first?.id
                } else if self.selectedDriveID == nil {
                    self.selectedDriveID = found.first?.id
                }
            }
        }
    }

    private func observeVolumes() {
        let nc = NSWorkspace.shared.notificationCenter
        let n1 = nc.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshDrives() }
        }
        let n2 = nc.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshDrives() }
        }
        mountObs = [n1, n2]
    }

    func pickISOFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "iso") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = l10n.dropISO
        if panel.runModal() == .OK, let url = panel.url {
            loadISO(url: url)
        }
    }

    func loadISO(url: URL) {
        isInspectingISO = true
        isoError = nil
        isoInfo = nil
        sha256Value = nil
        sha256Progress = nil
        flashSuccess = false
        flashError = nil
        appendLog("Inspecting \(url.lastPathComponent)…")

        Task.detached {
            do {
                let info = try WindowsISOInspector.inspect(isoURL: url)
                await MainActor.run {
                    self.isoInfo = info
                    self.isInspectingISO = false
                    self.appendLog("Detected \(info.detectedOS) · \(info.formattedISOSize) · \(info.installImageName ?? "no install image") (\(info.formattedInstallImageSize))")
                }
            } catch {
                await MainActor.run {
                    self.isoError = error.localizedDescription
                    self.isInspectingISO = false
                    self.appendLog("ISO error: \(error.localizedDescription)")
                }
            }
        }
    }

    func startFlash() {
        guard let iso = isoInfo, let drive = selectedDrive, !isFlashing else { return }
        let mode = partitionMode
        let cfg = tweaks
        let token = FlashCancellation()
        cancelToken = token

        isFlashing = true
        flashSuccess = false
        flashError = nil
        progress = FlashProgress(fraction: 0.01, statusText: "Starting…", bytesCopied: 0, totalBytes: iso.fileSizeBytes, speedMBps: 0)
        appendLog("Starting flash: \(iso.fileName) -> \(drive.displayLabel) [\(mode.rawValue)]")

        Task.detached(priority: .userInitiated) {
            do {
                try USBFlasherEngine.flash(
                    iso: iso,
                    drive: drive,
                    mode: mode,
                    tweaks: cfg,
                    cancelToken: token,
                    onLog: { line in
                        Task { @MainActor in self.appendLog(line) }
                    },
                    onProgress: { prog in
                        Task { @MainActor in self.progress = prog }
                    }
                )
                await MainActor.run {
                    self.isFlashing = false
                    self.flashSuccess = true
                    self.refreshDrives()
                }
            } catch {
                await MainActor.run {
                    self.isFlashing = false
                    self.flashError = error.localizedDescription
                    self.appendLog("Error: \(error.localizedDescription)")
                    self.refreshDrives()
                }
            }
        }
    }

    func cancelFlash() {
        cancelToken?.cancel()
        appendLog("Cancellation requested…")
    }

    func computeSHA256() {
        guard let iso = isoInfo, sha256Progress == nil else { return }
        sha256Progress = 0
        sha256Value = nil
        let url = iso.url
        Task.detached {
            do {
                let hash = try WindowsISOInspector.computeSHA256(url: url) { frac in
                    Task { @MainActor in self.sha256Progress = frac }
                }
                await MainActor.run {
                    self.sha256Value = hash
                    self.sha256Progress = nil
                    self.appendLog("SHA-256: \(hash)")
                }
            } catch {
                await MainActor.run {
                    self.sha256Progress = nil
                    self.appendLog("SHA-256 failed: \(error.localizedDescription)")
                }
            }
        }
    }
}
