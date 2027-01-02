import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct RufusCard<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.75)
            )
    }
}

private struct SubtleActionButton: View {
    let title: String
    var width: CGFloat = 78
    var height: CGFloat = 28
    var disabled: Bool = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(disabled ? .tertiary : .primary)
                .frame(width: width, height: height)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(nsColor: .controlColor).opacity(hovered && !disabled ? 0.95 : 0.72))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color(nsColor: .separatorColor).opacity(hovered && !disabled ? 0.85 : 0.6), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovered = $0 }
    }
}

struct WUFMainView: View {
    @ObservedObject var store: WUFStore
    @State private var isDropTargeted = false
    @State private var showEraseConfirm = false
    @State private var showDoneAlert = false
    @State private var donateHovered = false
    @State private var startHovered = false

    private var t: WUFL10n { store.l10n }
    private var accentBlue: Color { Color(red: 0.08, green: 0.58, blue: 1.0) }
    private let donateURL = URL(string: "https://buymeacoffee.com/ieu8wenfjg")!

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar
            deviceAndISOCard
            optionsCard
            logConsole
            progressSection
            bottomActionBar
        }
        .padding(16)
        .frame(minWidth: 460, idealWidth: 480, maxWidth: 560, minHeight: 500, idealHeight: 530)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard !store.isFlashing, let first = providers.first else { return false }
            _ = first.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.pathExtension.lowercased() == "iso" else { return }
                Task { @MainActor in store.loadISO(url: url) }
            }
            return true
        }
        .confirmationDialog(
            t.eraseConfirmTitle,
            isPresented: $showEraseConfirm,
            titleVisibility: .visible
        ) {
            Button(t.eraseConfirmAction, role: .destructive) {
                store.startFlash()
            }
            Button(t.cancelButton, role: .cancel) {}
        } message: {
            if let d = store.selectedDrive {
                Text("All data on \(d.mediaName) (/dev/\(d.deviceID), \(d.formattedSize)) will be permanently erased.")
            }
        }
        .onChange(of: store.flashSuccess) { ok in
            if ok { showDoneAlert = true }
        }
        .alert(t.doneTitle, isPresented: $showDoneAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(t.doneMessage)
        }
    }

    // MARK: - Subviews

    private var headerBar: some View {
        HStack(spacing: 10) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("WUF")
                    .font(.system(size: 15, weight: .bold))
                Text("v1.2")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("UEFI · MBR · FAT32 Auto-Split")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(Color(nsColor: .controlBackgroundColor).opacity(0.8))
                )
                .overlay(
                    Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.6)
                )
        }
    }

    private var deviceAndISOCard: some View {
        RufusCard(padding: 12) {
            VStack(alignment: .leading, spacing: 11) {
                deviceRow
                Divider().opacity(0.6)
                isoRow
            }
        }
    }

    private var deviceRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t.usbSection)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                if store.drives.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "externaldrive.badge.questionmark")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Text(t.noUSBFound)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.45))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.75)
                    )
                } else {
                    Picker("", selection: $store.selectedDriveID) {
                        ForEach(store.drives) { d in
                            Text(d.displayLabel).tag(Optional(d.id))
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .disabled(store.isFlashing)
                }

                SubtleActionButton(title: t.refreshDrives, width: 78, height: 28, disabled: store.isFlashing) {
                    store.refreshDrives()
                }
            }
        }
    }

    private var isoRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(t.isoSection)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let iso = store.isoInfo {
                    Text("\(iso.detectedOS) · \(iso.formattedISOSize)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accentBlue)
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    if store.isInspectingISO {
                        ProgressView().controlSize(.small)
                        Text(t.inspectingISO)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else if let iso = store.isoInfo {
                        Image(systemName: "opticaldisc.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(accentBlue)
                        Text(iso.fileName)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Text(t.dropISO)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isDropTargeted ? accentBlue : Color(nsColor: .separatorColor).opacity(0.6), lineWidth: isDropTargeted ? 1.5 : 0.75)
                )

                SubtleActionButton(title: t.chooseISO, width: 78, height: 28, disabled: store.isFlashing) {
                    store.pickISOFile()
                }
            }

            if let err = store.isoError {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
    }

    private var optionsCard: some View {
        RufusCard(padding: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(t.optionsHeader)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Toggle(t.bypassHardware, isOn: $store.tweaks.bypassWin11Hardware)
                    Toggle(t.bypassMSA, isOn: Binding(
                        get: { store.tweaks.bypassMicrosoftAccount },
                        set: {
                            store.tweaks.bypassMicrosoftAccount = $0
                            store.tweaks.skipPrivacyPrompts = $0
                        }
                    ))
                    Toggle(t.disableBitLocker, isOn: $store.tweaks.disableBitLocker)
                }
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .disabled(store.isFlashing)
            }
        }
    }

    private var logConsole: some View {
        ZStack(alignment: .topTrailing) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if store.logs.isEmpty {
                            Text(t.readyLog)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(store.logs.enumerated()), id: \.offset) { idx, line in
                                Text(line)
                                    .foregroundStyle(logColor(line))
                                    .textSelection(.enabled)
                                    .id(idx)
                            }
                        }
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: store.logs.count) { _ in
                    if let last = store.logs.indices.last {
                        proxy.scrollTo(last, anchor: .bottom)
                    }
                }
            }
            .frame(minHeight: 112, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.75)
            )

            if !store.logs.isEmpty {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(store.logs.joined(separator: "\n"), forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .padding(5)
                }
                .buttonStyle(.borderless)
                .help(t.copyLog)
                .padding(4)
            }
        }
    }

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(statusLine)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(store.flashError != nil ? .red : .secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if store.isFlashing {
                    Text(progressRightLabel)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            ProgressView(value: store.isFlashing ? store.progress.fraction : (store.flashSuccess ? 1.0 : 0.0))
                .tint(accentBlue)
        }
    }

    private var bottomActionBar: some View {
        HStack(spacing: 8) {
            languageMenuButton
            donateButton
            Spacer()
            primaryStartStopButton
        }
        .padding(.top, 2)
    }

    private var languageMenuButton: some View {
        Menu {
            ForEach(WUFLang.allCases) { l in
                Button {
                    store.lang = l
                } label: {
                    HStack {
                        Text(l.label)
                        if store.lang == l {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(store.lang.label)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(height: 36)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlColor).opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 0.75)
        )
    }

    private var donateButton: some View {
        let gold = Color(red: 1.0, green: 0.84, blue: 0.08)
        return Button {
            NSWorkspace.shared.open(donateURL)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(gold)
                Text(t.donateLabel)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(gold.opacity(donateHovered ? 0.22 : 0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(gold.opacity(donateHovered ? 0.65 : 0.38), lineWidth: 0.85)
            )
        }
        .buttonStyle(.plain)
        .onHover { donateHovered = $0 }
        .help("Buy Me a Coffee")
    }

    @ViewBuilder
    private var primaryStartStopButton: some View {
        if store.isFlashing {
            let stopGrad = LinearGradient(
                colors: [Color(red: 0.96, green: 0.28, blue: 0.26), Color(red: 0.82, green: 0.16, blue: 0.16)],
                startPoint: .top, endPoint: .bottom
            )
            Button {
                store.cancelFlash()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 11.5, weight: .bold))
                    Text(t.stopButton)
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(width: 156, height: 36)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(stopGrad))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 0.75))
                .shadow(color: Color.red.opacity(0.35), radius: 6, y: 2)
            }
            .buttonStyle(.plain)
        } else {
            let ready = store.canStartFlash
            let startGrad = LinearGradient(
                colors: [Color(red: 0.08, green: 0.66, blue: 1.0), Color(red: 0.0, green: 0.44, blue: 0.98)],
                startPoint: .top, endPoint: .bottom
            )
            let strokeAlpha: Double = ready ? (startHovered ? 0.50 : 0.34) : 0.24
            let glowAlpha: Double = ready ? (startHovered ? 0.60 : 0.45) : 0.28

            Button {
                guard ready else { return }
                showEraseConfirm = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13.5, weight: .bold))
                    Text(t.startButton)
                        .font(.system(size: 14.5, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(width: 156, height: 36)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(startGrad))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(strokeAlpha), lineWidth: 0.9))
                .shadow(color: Color(red: 0.04, green: 0.54, blue: 1.0).opacity(glowAlpha), radius: 10, y: 2)
                .opacity(ready ? 1.0 : 0.80)
                .brightness(ready && startHovered ? 0.06 : 0)
            }
            .buttonStyle(.plain)
            .onHover { startHovered = $0 }
        }
    }

    // MARK: - Helpers

    private var statusLine: String {
        if let err = store.flashError { return err }
        if store.isFlashing { return store.progress.statusText }
        if store.flashSuccess { return t.doneTitle }
        return t.readyStatus
    }

    private var progressRightLabel: String {
        let copiedGB = Double(store.progress.bytesCopied) / 1_000_000_000.0
        let totalGB = Double(max(1, store.progress.totalBytes)) / 1_000_000_000.0
        if store.progress.speedMBps > 0.1 {
            return String(format: "%.2f / %.2f GB · %.0f MB/s", copiedGB, totalGB, store.progress.speedMBps)
        }
        return String(format: "%.2f / %.2f GB · %d%%", copiedGB, totalGB, Int(store.progress.fraction * 100))
    }

    private func logColor(_ line: String) -> Color {
        if line.contains("Error:") || line.contains("[Fail]") { return .red }
        if line.contains("[OK]") { return .green }
        return .primary
    }
}
