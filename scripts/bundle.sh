#!/usr/bin/env bash
# Builds "To Do List.app" for Apple silicon and Intel Macs (ad-hoc signed).
# It is put together in the temp folder: iCloud tags apps on a synced Desktop, and codesign refuses the tags.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${TMPDIR:-/tmp}/job-done-build/To Do List.app"
# One build per chip, joined with lipo: `swift build --arch a --arch b` needs full Xcode.
# Each build is copied aside at once, since both can land in the same folder.
SLICES="$(mktemp -d)"
trap 'rm -rf "$SLICES"' EXIT
for arch in arm64 x86_64; do
  swift build -c release --triple "$arch-apple-macosx14.0"
  cp "$(swift build -c release --triple "$arch-apple-macosx14.0" --show-bin-path)/Nook" "$SLICES/$arch"
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$SLICES/arm64" "$SLICES/x86_64" -output "$APP/Contents/MacOS/JobDone"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Icon (optional): skipped silently if generation fails.
ICON_TMP="$(mktemp -d)"
if swift scripts/make-icon.swift "$ICON_TMP/icon.png" 2>/dev/null; then
  SET="$ICON_TMP/AppIcon.iconset"; mkdir -p "$SET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ICON_TMP/icon.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$ICON_TMP/icon.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIcon.icns" || true
fi
rm -rf "$ICON_TMP"

codesign --force --deep -s - --options runtime --entitlements Resources/Nook.entitlements "$APP"
codesign --verify --deep "$APP" && echo "Signature OK (ad-hoc)."
lipo -archs "$APP/Contents/MacOS/JobDone" | sed 's/^/Architectures: /'
echo "$APP"
