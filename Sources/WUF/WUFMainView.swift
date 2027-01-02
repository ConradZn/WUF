import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct WUFMainView: View {
    @ObservedObject var store: WUFStore
    @State private var isDropTargeted = false
    @State private var showEraseConfirm = false
    @State private var showDoneAlert = false

    private var t: WUFL10n { store.l10n }
    private var accentBlue: Color { Color(red: 0.14, green: 0.64, blue: 1.0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 1. Windows Image
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(t.isoSection)
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    if let iso = store.isoInfo {
                        Text("\(iso.detectedOS) · \(iso.formattedISOSize)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        if store.isInspectingISO {
                            ProgressView().controlSize(.small)
                            Text(t.inspectingISO)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        } else if let iso = store.isoInfo {
                            Image(systemName: "opticaldisc.fill")
                                .font(.system(size: 12.5))
                                .foregroundStyle(accentBlue)
                            Text(iso.url.path)
                                .font(.system(size: 12))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } else {
                            Image(systemName: "arrow.down.doc")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                            Text(t.dropISO)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(isDropTargeted ? accentBlue : Color(nsColor: .separatorColor).opacity(0.65), lineWidth: isDropTargeted ? 1.5 : 0.75)
                    )

                    Button(t.chooseISO) { store.pickISOFile() }
                        .frame(width: 78)
                        .disabled(store.isFlashing)
                }

                if let err = store.isoError {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }

            // 2. Target Device
            VStack(alignment: .leading, spacing: 6) {
                Text(t.usbSection)
                    .font(.system(size: 12.5, weight: .semibold))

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
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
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
                        .frame(maxWidth: .infinity)
                        .disabled(store.isFlashing)
                    }

                    Button(t.refreshDrives) { store.refreshDrives() }
                        .frame(width: 78)
                        .disabled(store.isFlashing)
                }
            }

            // 3. Minimal Windows 11 Checkboxes (WinDiskWriter-style)
            VStack(alignment: .leading, spacing: 7) {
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

            // 4. File System Segmented Control (FAT32 | ExFAT)
            VStack(alignment: .leading, spacing: 6) {
                Text(t.fileSystemSection)
                    .font(.system(size: 12.5, weight: .semibold))

                Picker("", selection: $store.partitionMode) {
                    Text(t.fat32Label).tag(USBPartitionMode.fat32Split)
                    Text(t.exfatLabel).tag(USBPartitionMode.exfatSingle)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .disabled(store.isFlashing)
            }

            // 5. Live Log Box (WinDiskWriter-style)
            ZStack(alignment: .topTrailing) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            if store.logs.isEmpty {
                                Text("[Ready] Select a Windows ISO and USB drive to begin.")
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
                .frame(minHeight: 130, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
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

            // 6. Progress Bar & Status Line
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(statusLine)
                        .font(.system(size: 12))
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

            // 7. Start / Stop Button + Minimal Footer
            HStack {
                Text("WUF v1.2")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)

                Spacer()

                if store.isFlashing {
                    Button(t.stopButton, role: .destructive) {
                        store.cancelFlash()
                    }
                    .controlSize(.large)
                    .frame(minWidth: 130)
                } else {
                    Button(t.startButton) {
                        showEraseConfirm = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accentBlue)
                    .controlSize(.large)
                    .frame(minWidth: 130)
                    .disabled(!store.canStartFlash)
                }

                Spacer()

                Picker("", selection: $store.lang) {
                    ForEach(WUFLang.allCases) { l in
                        Text(l.label).tag(l)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .frame(width: 92)
            }
        }
        .padding(18)
        .frame(minWidth: 440, idealWidth: 460, maxWidth: 560, minHeight: 520, idealHeight: 560)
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
