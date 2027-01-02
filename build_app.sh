#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="WUF"
BUNDLE_ID="io.github.conradzn.wuf"
VERSION="1.1.0"
BUILD_NUM="2"

BUILD_DIR="${ROOT_DIR}/build"
APP_DIR="${BUILD_DIR}/${APP_NAME}.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RES_DIR="${APP_DIR}/Contents/Resources"
ASSETS_DIR="${ROOT_DIR}/assets"

SOURCES=(
  "${ROOT_DIR}/Sources/WUF/WUFL10n.swift"
  "${ROOT_DIR}/Sources/WUF/USBDriveScanner.swift"
  "${ROOT_DIR}/Sources/WUF/WindowsISOInspector.swift"
  "${ROOT_DIR}/Sources/WUF/UnattendGenerator.swift"
  "${ROOT_DIR}/Sources/WUF/USBFlasherEngine.swift"
  "${ROOT_DIR}/Sources/WUF/WUFStore.swift"
  "${ROOT_DIR}/Sources/WUF/WUFMainView.swift"
  "${ROOT_DIR}/Sources/WUF/main.swift"
)

rm -rf "${APP_DIR}" "${BUILD_DIR}/WUF-arm64" "${BUILD_DIR}/WUF-x86_64"
mkdir -p "${MACOS_DIR}" "${RES_DIR}" "${ASSETS_DIR}"

echo "==> Compiling Universal Binary (x86_64 + arm64, macOS 13+)..."
swiftc -O -parse-as-library \
  -target x86_64-apple-macosx13.0 \
  -framework SwiftUI -framework AppKit -framework Foundation -framework UniformTypeIdentifiers -framework CryptoKit \
  "${SOURCES[@]}" \
  -o "${BUILD_DIR}/WUF-x86_64"

swiftc -O -parse-as-library \
  -target arm64-apple-macosx13.0 \
  -framework SwiftUI -framework AppKit -framework Foundation -framework UniformTypeIdentifiers -framework CryptoKit \
  "${SOURCES[@]}" \
  -o "${BUILD_DIR}/WUF-arm64"

lipo -create "${BUILD_DIR}/WUF-x86_64" "${BUILD_DIR}/WUF-arm64" -output "${MACOS_DIR}/${APP_NAME}"
rm -f "${BUILD_DIR}/WUF-x86_64" "${BUILD_DIR}/WUF-arm64"
strip -x "${MACOS_DIR}/${APP_NAME}" || true
chmod +x "${MACOS_DIR}/${APP_NAME}"

echo "==> Packaging HIG-padded AppIcon.icns..."
if [ -f "${ASSETS_DIR}/icon-macos.png" ]; then
  TMP_WORK="$(mktemp -d)"
  PADDED="${TMP_WORK}/icon-padded-1024.png"
  swift - "${ASSETS_DIR}/icon-macos.png" "${PADDED}" <<'SWIFT'
import AppKit
let src = CommandLine.arguments[1]
let dst = CommandLine.arguments[2]
guard let img = NSImage(contentsOfFile: src),
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
      ) else { exit(1) }
rep.size = NSSize(width: 1024, height: 1024)
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
let clip = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.cgContext.saveGState()
ctx.cgContext.setShadow(offset: CGSize(width: 0, height: -12), blur: 20, color: NSColor.black.withAlphaComponent(0.32).cgColor)
ctx.cgContext.addPath(clip)
ctx.cgContext.setFillColor(NSColor.black.cgColor)
ctx.cgContext.fillPath()
ctx.cgContext.restoreGState()
ctx.cgContext.addPath(clip)
ctx.cgContext.clip()
img.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), from: .zero, operation: .sourceOver, fraction: 1.0)
NSGraphicsContext.restoreGraphicsState()
if let data = rep.representation(using: .png, properties: [:]) {
    try? data.write(to: URL(fileURLWithPath: dst))
}
SWIFT
  ICONSET="${TMP_WORK}/AppIcon.iconset"
  mkdir -p "${ICONSET}"
  for sz in 16 32 128 256 512; do
    sips -z "${sz}" "${sz}" "${PADDED}" --out "${ICONSET}/icon_${sz}x${sz}.png" >/dev/null
    dbl=$((sz * 2))
    sips -z "${dbl}" "${dbl}" "${PADDED}" --out "${ICONSET}/icon_${sz}x${sz}@2x.png" >/dev/null
  done
  iconutil -c icns "${ICONSET}" -o "${RES_DIR}/AppIcon.icns"
  cp "${RES_DIR}/AppIcon.icns" "${ASSETS_DIR}/AppIcon.icns"
  rm -rf "${TMP_WORK}"
fi

cat > "${APP_DIR}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key>
  <string>WUF</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUM}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 ConradZn. MIT License.</string>
</dict>
</plist>
EOF

plutil -lint "${APP_DIR}/Contents/Info.plist" >/dev/null

if [ -f "${ASSETS_DIR}/wimlib-imagex" ]; then
  echo "==> Bundling Universal wimlib-imagex inside Contents/Resources..."
  cp "${ASSETS_DIR}/wimlib-imagex" "${RES_DIR}/wimlib-imagex"
  chmod +x "${RES_DIR}/wimlib-imagex"
fi

echo "==> Clean deep ad-hoc code signing (macOS 13–27 Golden Gate compatible)..."
xattr -cr "${APP_DIR}" 2>/dev/null || true
if [ -f "${RES_DIR}/wimlib-imagex" ]; then
  codesign --force --sign - "${RES_DIR}/wimlib-imagex"
fi
codesign --force --deep --sign - --identifier "${BUNDLE_ID}" "${APP_DIR}"
codesign --verify --deep --strict "${APP_DIR}"

echo "==> Packaging WUF-v1.1.zip & WUF-v1.1.dmg..."
rm -f "${BUILD_DIR}/WUF-v1.1.zip" "${BUILD_DIR}/WUF-v1.1.dmg"
ditto -c -k --sequesterRsrc --keepParent "${APP_DIR}" "${BUILD_DIR}/WUF-v1.1.zip"

DMG_STAGE="$(mktemp -d)"
cp -R "${APP_DIR}" "${DMG_STAGE}/WUF.app"
ln -s /Applications "${DMG_STAGE}/Applications"
hdiutil create -volname "WUF" -srcfolder "${DMG_STAGE}" -ov -format UDZO "${BUILD_DIR}/WUF-v1.1.dmg" >/dev/null
rm -rf "${DMG_STAGE}"

lipo -info "${MACOS_DIR}/${APP_NAME}"
ls -lh "${BUILD_DIR}/WUF-v1.1.dmg" "${BUILD_DIR}/WUF-v1.1.zip"
echo "==> Done!"
