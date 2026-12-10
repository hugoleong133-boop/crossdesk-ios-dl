#!/usr/bin/env bash
# Verify a built Xuankong macOS .pkg/.dmg
set -euo pipefail
TARGET="${1:?usage: verify_xuankong_macos.sh <artifact.pkg|artifact.dmg>}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [[ "$TARGET" == *.dmg ]]; then
  hdiutil attach "$TARGET" -nobrowse -readonly -mountpoint "$WORK/mnt" >/dev/null
  PKG="$(find "$WORK/mnt" -maxdepth 1 -name '*.pkg' | head -1)"
  [[ -n "$PKG" ]] || { echo "no pkg inside dmg"; exit 1; }
  pkgutil --expand-full "$PKG" "$WORK/expanded"
  hdiutil detach "$WORK/mnt" >/dev/null
else
  pkgutil --expand-full "$TARGET" "$WORK/expanded"
fi

APP="$(find "$WORK/expanded" -name '*.app' -maxdepth 6 | head -1)"
[[ -n "$APP" ]] || { echo "no .app in pkg"; exit 1; }

BIN="$(find "$APP/Contents/MacOS" -maxdepth 1 -type f | head -1)"
echo "app=$APP"
echo "bin=$BIN"
echo "arch=$(lipo -archs "$BIN")"
echo "bundle_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$APP/Contents/Info.plist")"
echo "display_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/Contents/Info.plist")"
echo "icon=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$APP/Contents/Info.plist")"
strings "$BIN" | grep -E '合并屏|Touch ID|玄控' | sort -u | head -20 || true
if ! lipo -archs "$BIN" | grep -q x86_64; then echo "FAIL: not x86_64"; exit 1; fi
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/Contents/Info.plist")" != "玄控" ]]; then echo "FAIL: display name"; exit 1; fi
echo "OK: Xuankong macOS artifact verified"
