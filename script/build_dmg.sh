#!/usr/bin/env bash
# Usage: script/build_dmg.sh <BeamMac.app> <output.dmg>
# A disk image with a background, a link to Applications and a volume icon.
# Finder is not involved, so it works on a build machine without a screen.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
app="$1" dmg="$2" volume="/Volumes/BeamMac"
# The window's settings hold this path; a second image would be mounted elsewhere.
[[ ! -e "$volume" ]] || { echo "$volume is in use, eject that disk image first" >&2; exit 1; }

work="$(mktemp -d)"
device=""
cleanup() {
  [[ -z "$device" ]] || hdiutil detach "$device" -force >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

size=$(($(du -sk "$app" | cut -f1) / 1024 + 20))
hdiutil create -size "${size}m" -fs HFS+ -volname BeamMac -layout SPUD -type UDIF "$work/image.dmg" >/dev/null
device="$(hdiutil attach "$work/image.dmg" -nobrowse -noverify -noautoopen | awk -v volume="$volume" 'index($0, volume) { print $1 }')"
[[ -n "$device" && -d "$volume" ]] || { echo "the new disk image is not at $volume" >&2; exit 1; }

ditto "$app" "$volume/BeamMac.app"
ln -s /Applications "$volume/Applications"
mkdir "$volume/.background"
tiffutil -cathidpicheck "$ROOT_DIR/Assets/DMG/background.png" "$ROOT_DIR/Assets/DMG/background@2x.png" \
  -out "$volume/.background/background.tiff" >/dev/null 2>&1
swift "$ROOT_DIR/script/dmg_layout.swift" "$volume" "$volume/.background/background.tiff"
cp "$app/Contents/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns"
# Says that the volume has its own icon.
xattr -wx com.apple.FinderInfo "0000000000000000040000000000000000000000000000000000000000000000" "$volume"
rm -rf "$volume/.fseventsd" "$volume/.Trashes"

# Spotlight can hold a new volume for a moment.
for _ in 1 2 3 4 5; do
  if hdiutil detach "$device" >/dev/null 2>&1; then device=""; break; fi
  sleep 1
done
[[ -z "$device" ]] || { echo "could not detach $volume" >&2; exit 1; }
rm -f "$dmg"
hdiutil convert "$work/image.dmg" -format ULFO -o "$dmg" >/dev/null
