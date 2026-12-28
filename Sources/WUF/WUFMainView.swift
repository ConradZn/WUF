import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum WUFSection: String, CaseIterable, Identifiable {
    case flash, tweaks, partitions, log
    var id: String { rawValue }
}

private struct SettingsBadge: View {
    let systemName: String
    let color: Color
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .fill(LinearGradient(colors: [color.opacity(0.95), color], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 22)
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

private struct SettingsCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.75)
            )
    }
}

struct WUFMainView: View {
    @ObservedObject var store: WUFStore
    @State private var selection: WUFSection? = .flash
    @State private var isDropTargeted = false
    @State private var showEraseConfirm = false
    @State private var showXMLSheet = false

    private var t: WUFL10n { store.l10n }
    private var cyanAccent: Color { Color(red: 0.14, green: 0.72, blue: 1.0) }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                // Header badge matching Apple System Settings
                HStack(spacing: 11) {
                    if let icon = NSApp.applicationIconImage {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 44, height: 44)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("WUF")
                            .font(.system(size: 16, weight: .bold))
                        Text("v1.0 · USB Flasher")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 6)

                Section {
                    Label {
                        Text(t.tabFlash).font(.system(size: 13))
                    } icon: {
                        SettingsBadge(systemName: "bolt.fill", color: cyanAccent)
                    }
                    .tag(WUFSection.flash)

                    Label {
                        HStack {
                            Text(t.tabTweaks).font(.system(size: 13))
                            Spacer()
                            if store.tweaks.isAnyEnabled {
                                Text("ON")
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(cyanAccent)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(cyanAccent.opacity(0.16)))
                            }
                        }
                    } icon: {
                        SettingsBadge(systemName: "slider.horizontal.3", color: .indigo)
                    }
                    .tag(WUFSection.tweaks)

                    Label {
                        Text(t.tabMode).font(.system(size: 13))
                    } icon: {
                        SettingsBadge(systemName: "externaldrive.fill", color: .orange)
                    }
                    .tag(WUFSection.partitions)

                    Label {
                        Text(t.tabLog).font(.system(size: 13))
                    } icon: {
                        SettingsBadge(systemName: "terminal.fill", color: .gray)
                    }
                    .tag(WUFSection.log)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 215, ideal: 230, max: 260)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selection ?? .flash {
                    case .flash: flashPane
                    case .tweaks: tweaksPane
                    case .partitions: partitionsPane
                    case .log: logPane
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(sectionTitle)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Picker("", selection: $store.lang) {
                        ForEach(WUFLang.allCases) { l in
                            Text(l.label).tag(l)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 112)
                }
            }
        }
        .frame(minWidth: 720, minHeight: 420)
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
        .sheet(isPresented: $showXMLSheet) {
            xmlPreviewSheet
        }
    }

    private var sectionTitle: String {
        switch selection ?? .flash {
        case .flash: return t.tabFlash
        case .tweaks: return t.tabTweaks
        case .partitions: return t.tabMode
        case .log: return t.tabLog
        }
    }

    // MARK: - 1. Flash USB Pane

    private var flashPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            // ISO Dropzone & Inspector
            VStack(alignment: .leading, spacing: 6) {
                Text(t.isoSection)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                SettingsCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(cyanAccent.opacity(isDropTargeted ? 0.25 : 0.12))
                                    .frame(width: 44, height: 44)
                                Image(systemName: store.isoInfo != nil ? "opticaldisc.fill" : "arrow.down.doc.fill")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(cyanAccent)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                if store.isInspectingISO {
                                    HStack(spacing: 8) {
                                        ProgressView().controlSize(.small)
                                        Text(t.inspectingISO).font(.system(size: 13.5, weight: .medium))
                                    }
                                } else if let iso = store.isoInfo {
                                    Text(iso.fileName)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .lineLimit(1)
                                    HStack(spacing: 8) {
                                        pill(iso.detectedOS, color: cyanAccent)
                                        pill(iso.formattedISOSize, color: .secondary)
                                        if let imgName = iso.installImageName {
                                            pill("\(imgName) · \(iso.formattedInstallImageSize)", color: iso.needsSplitForFAT32 ? .orange : .green)
                                        }
                                    }
                                } else {
                                    Text(t.dropISO)
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text("Windows 11 / 10 / 8.1 / 7 · x64 & ARM64")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button(t.chooseISO) { store.pickISOFile() }
                                .controlSize(.regular)
                                .disabled(store.isFlashing)
                        }

                        if let err = store.isoError {
                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.red)
                        }
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(cyanAccent, style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 0, dash: [6]))
                )
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    guard let first = providers.first else { return false }
                    _ = first.loadObject(ofClass: URL.self) { url, _ in
                        guard let url, url.pathExtension.lowercased() == "iso" else { return }
                        Task { @MainActor in store.loadISO(url: url) }
                    }
                    return true
                }
            }

            // Target USB Drive Picker
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(t.usbSection)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(t.refreshDrives) { store.refreshDrives() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(cyanAccent)
                        .disabled(store.isFlashing)
                }

                SettingsCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        if store.drives.isEmpty {
                            HStack(spacing: 10) {
                                Image(systemName: "externaldrive.badge.questionmark")
                                    .font(.system(size: 18))
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.noUSBFound)
                                        .font(.system(size: 13))
                                    Text(t.internalProtected)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            Picker("", selection: $store.selectedDriveID) {
                                ForEach(store.drives) { d in
                                    Text(d.displayLabel).tag(Optional(d.id))
                                }
                            }
                            .labelsHidden()
                            .disabled(store.isFlashing)

                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.shield.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.green)
                                Text(t.internalProtected)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            // Quick Summary Strip (Partition Mode + Tweaks)
            SettingsCard(padding: 13) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(modeLabel(store.partitionMode))
                            .font(.system(size: 13, weight: .semibold))
                        Text(tweaksSummary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(t.tabTweaks) { selection = .tweaks }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }

            // Progress / Action Area
            if store.isFlashing {
                SettingsCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(store.progress.statusText)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            if store.progress.speedMBps > 0.1 {
                                Text(String(format: "%.1f MB/s · %d%%", store.progress.speedMBps, Int(store.progress.fraction * 100)))
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("\(Int(store.progress.fraction * 100))%")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        ProgressView(value: store.progress.fraction)
                            .tint(cyanAccent)
                        HStack {
                            Spacer()
                            Button(t.cancelButton, role: .destructive) { store.cancelFlash() }
                                .controlSize(.small)
                        }
                    }
                }
            } else {
                if store.flashSuccess {
                    SettingsCard(padding: 13) {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.doneTitle).font(.system(size: 13.5, weight: .semibold))
                                Text(store.progress.statusText).font(.system(size: 11.5)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let ferr = store.flashError {
                    SettingsCard(padding: 13) {
                        Label(ferr, systemImage: "xmark.octagon.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.red)
                    }
                }

                HStack {
                    Spacer()
                    Button {
                        showEraseConfirm = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "bolt.fill")
                            Text(t.flashButton)
                        }
                        .font(.system(size: 13.5, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(cyanAccent)
                    .controlSize(.large)
                    .disabled(!store.canStartFlash)
                }
            }
        }
    }

    // MARK: - 2. Windows 11 Tweaks Pane

    private var tweaksPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(t.tweaksTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)

            SettingsCard(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    toggleRow(t.bypassHardware, isOn: $store.tweaks.bypassWin11Hardware)
                    Divider().padding(.leading, 14)
                    toggleRow(t.bypassMSA, isOn: $store.tweaks.bypassMicrosoftAccount)
                    Divider().padding(.leading, 14)
                    toggleRow(t.disableBitLocker, isOn: $store.tweaks.disableBitLocker)
                    Divider().padding(.leading, 14)
                    toggleRow(t.skipPrivacy, isOn: $store.tweaks.skipPrivacyPrompts)
                    Divider().padding(.leading, 14)
                    HStack {
                        Text(t.localUserLabel)
                            .font(.system(size: 13))
                        Spacer(minLength: 16)
                        TextField("e.g. Radek", text: $store.tweaks.localUsername)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 170)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                }
            }

            HStack {
                Spacer()
                Button(t.previewXML) { showXMLSheet = true }
                    .buttonStyle(.bordered)
                    .disabled(!store.tweaks.isAnyEnabled)
            }
        }
    }

    // MARK: - 3. Partitions & Compatibility Pane

    private var partitionsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            modeOption(.fat32Split, title: t.modeFAT32Title, desc: t.modeFAT32Desc, badge: store.wimlibAvailable ? "Built-in · Secure Boot" : "brew install wimlib")
            modeOption(.uefiDual, title: t.modeDualTitle, desc: t.modeDualDesc, badge: "FAT32 + ExFAT")
            modeOption(.exfatSingle, title: t.modeExFATTitle, desc: t.modeExFATDesc, badge: "ExFAT only")
        }
    }

    private func modeOption(_ mode: USBPartitionMode, title: String, desc: String, badge: String) -> some View {
        let selected = store.partitionMode == mode
        return Button {
            store.partitionMode = mode
        } label: {
            SettingsCard(padding: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(selected ? cyanAccent : .secondary)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.primary)
                            pill(badge, color: selected ? cyanAccent : .secondary)
                        }
                        Text(desc)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? cyanAccent.opacity(0.7) : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. Log & SHA-256 Pane

    private var logPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.isoInfo != nil {
                SettingsCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("ISO SHA-256")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            if let p = store.sha256Progress {
                                ProgressView(value: p).frame(width: 140)
                            } else {
                                Button(t.computeSHA) { store.computeSHA256() }
                                    .controlSize(.small)
                            }
                        }
                        if let hash = store.sha256Value {
                            Text(hash)
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            SettingsCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(t.tabLog).font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button(t.copyLog) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(store.logs.joined(separator: "\n"), forType: .string)
                        }
                        .controlSize(.small)
                        .disabled(store.logs.isEmpty)
                    }
                    ScrollView {
                        Text(store.logs.isEmpty ? "Ready." : store.logs.joined(separator: "\n"))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 220)
                }
            }
        }
    }

    private var xmlPreviewSheet: some View {
        let xml = UnattendGenerator.generateXML(config: store.tweaks, architecture: store.isoInfo?.architecture ?? "x64")
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("autounattend.xml")
                        .font(.system(size: 15, weight: .bold))
                    Text("Placed in USB root for Windows Setup")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Copy XML") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(xml, forType: .string)
                }
                .buttonStyle(.bordered)
                Button("Done") { showXMLSheet = false }
                    .buttonStyle(.borderedProminent)
                    .tint(cyanAccent)
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView([.vertical, .horizontal]) {
                Text(xml)
                    .font(.system(size: 11.5, design: .monospaced))
                    .lineSpacing(3)
                    .fixedSize(horizontal: true, vertical: false)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
            )
        }
        .padding(18)
        .frame(width: 680, height: 400)
    }

    private func toggleRow(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
            Spacer(minLength: 16)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(color)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    private func modeLabel(_ m: USBPartitionMode) -> String {
        switch m {
        case .uefiDual: return t.modeDualTitle
        case .fat32Split: return t.modeFAT32Title
        case .exfatSingle: return t.modeExFATTitle
        }
    }

    private var tweaksSummary: String {
        var parts: [String] = []
        if store.tweaks.bypassWin11Hardware { parts.append("Bypass TPM/Secure Boot/RAM") }
        if store.tweaks.bypassMicrosoftAccount { parts.append("Local Account") }
        if store.tweaks.disableBitLocker { parts.append("No BitLocker") }
        if store.tweaks.skipPrivacyPrompts { parts.append("No Telemetry") }
        return parts.isEmpty ? "Stock Windows installer (no autounattend.xml)" : parts.joined(separator: " · ")
    }
}
