#!/usr/bin/env sh
set -eu

REPO="ConradZn/WUF"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Downloading latest WUF release from github.com/${REPO}..."
ZIP_URL="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" \
  | grep -Eo 'https://github\.com/ConradZn/WUF/releases/download/[^"]+\.zip' \
  | head -n 1)"

if [ -z "$ZIP_URL" ]; then
  echo "Error: Could not find WUF release ZIP URL." >&2
  exit 1
fi

curl -fL "$ZIP_URL" -o "$TMP_DIR/WUF.zip"
ditto -xk "$TMP_DIR/WUF.zip" "$TMP_DIR/extracted"

if [ ! -d "$TMP_DIR/extracted/WUF.app" ]; then
  echo "Error: WUF.app not found in archive." >&2
  exit 1
fi

echo "Installing to /Applications/WUF.app..."
rm -rf /Applications/WUF.app
cp -R "$TMP_DIR/extracted/WUF.app" /Applications/WUF.app
xattr -dr com.apple.quarantine /Applications/WUF.app 2>/dev/null || true

echo "Installed /Applications/WUF.app! Launching..."
open /Applications/WUF.app
