<p align="center">
  <img src="assets/icon-macos.png?v=20" width="112" height="112" alt="WUF Icon" />
</p>

<h1 align="center">WUF — Windows USB Flasher</h1>

<p align="center">
  <strong>Create bootable Windows 10 &amp; 11 USB drives on macOS. 
    Universal (Apple Silicon &amp; Intel), native SwiftUI, zero external tools required.</strong>
</p>

<p align="center">
  <a href="https://conradzn.github.io/WUF/"><strong>Website</strong></a> ·
  <a href="https://github.com/ConradZn/WUF/releases/latest">Download v1.2</a> ·
  <a href="#quick-install-zero-quarantine-on-tahoe--golden-gate">Quick Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#build-from-source">Build from Source</a>
</p>

<p align="center">
  <img src="docs/screenshots/main.png" width="460" alt="WUF — Minimal Windows USB Flasher on macOS" />
</p>

## Why WUF?

Older Windows USB creators for macOS often break on **macOS 26 Tahoe** and **macOS 27 Golden Gate** with *"App is damaged"* / Gatekeeper quarantine errors (forcing users to manually hunt down `xattr -dr com.apple.quarantine` and `codesign --force --deep --sign -`), require legacy Rosetta or external tools to handle `install.wim` files over 4 GB, and use dated interfaces.

**WUF** is written from scratch in pure SwiftUI + AppKit for **macOS 13 Ventura through macOS 27 Golden Gate** as a **Universal Binary (`arm64` + `x86_64`)**:

- **Zero quarantine friction on Tahoe & Golden Gate:** Deep-signed universal release bundle + 1-line Terminal installer (`curl`) that installs cleanly into `/Applications` without browser `com.apple.quarantine`.
- **Handles > 4 GB `install.wim` out of the box (100% FAT32 + UEFI/Secure Boot):** Automatically formats USB drives cleanly as MBR + FAT32 (no hidden EFI partition that can hijack Windows Boot Manager) and splits `install.wim` files over 4 GB into Microsoft-native `.swm` chunks using a bundled Universal `wimlib-imagex` binary (zero Homebrew required), with automatic ExFAT fallback only for solid > 4 GB `install.esd` images.
- **Minimal single-window UI:** Pick your USB drive, drop or pick your `.iso`, toggle Windows 11 patches (`autounattend.xml`), hit **Start** — with live inline logs and progress bar right in one compact window.
- **Automatic ISO detection:** Drag and drop any Windows 10 or 11 `.iso` to automatically detect OS version and `install.wim` size, and apply Windows User Experience tweaks (bypass TPM 2.0 / Secure Boot / RAM / CPU, skip Microsoft Account & privacy questions, disable automatic BitLocker).
- **Safe USB-only drive picker:** Hard-blocks internal Mac SSDs and virtual disk images so you can never wipe your system drive by mistake.
- **16 languages & native macOS UI:** English default with quick language switcher, adaptive Light & Dark Mode, and Universal Binary (`arm64` + `x86_64`).

---

## Quick Install (Zero Quarantine on Tahoe & Golden Gate)

Install directly to `/Applications/WUF.app` without Safari/Chrome quarantine warnings:

```bash
curl -fsSL https://raw.githubusercontent.com/ConradZn/WUF/main/install.sh | sh
```

Or download **`WUF-v1.2.dmg`** / **`WUF-v1.2.zip`** manually from [GitHub Releases](https://github.com/ConradZn/WUF/releases/latest) and drag **`WUF.app`** into `/Applications`.

---

## Build from Source

Requires macOS 13+ and Xcode Command Line Tools (`swiftc`, `lipo`):

```bash
git clone https://github.com/ConradZn/WUF.git
cd WUF
./build_app.sh
```

Produces a verified Universal Binary (`x86_64` + `arm64`) at `build/WUF.app`, plus `build/WUF-v1.2.dmg` and `build/WUF-v1.2.zip`.

---

## License

MIT © 2026 [ConradZn](https://github.com/ConradZn)

*Bundles standalone [`wimlib-imagex`](https://wimlib.net/) (LGPL-3.0) for > 4 GB FAT32 `install.wim` splitting.*
