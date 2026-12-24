#!/usr/bin/env bash
# Usage: script/design_lab.sh [DesignLab arguments]
#   Builds the design drafts into dist/DesignLab.app and runs them with sample data.
#   DESIGN_LAB_LANGUAGE=de runs them in German.
#   --classic shows the look of macOS 14 and 15 on a newer system.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT_DIR/dist/DesignLab.app"
cd "$ROOT_DIR"

swift build --product DesignLab
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build --show-bin-path)/DesignLab" "$APP/Contents/MacOS/DesignLab"
cp Sources/DesignLab/Icon/*.png "$APP/Contents/Resources/"
xcrun xcstringstool compile Sources/DesignLab/Localizable.xcstrings --output-directory "$APP/Contents/Resources"

cat >"$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>at.johannesgrof.BeamMac.DesignLab</string>
  <key>CFBundleName</key><string>DesignLab</string>
  <key>CFBundleExecutable</key><string>DesignLab</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# swift build stamps the deployment target as the SDK version, and macOS picks
# the window chrome by that stamp: 14.0 gets the look from before Liquid Glass.
sdk="$(xcrun --sdk macosx --show-sdk-version)"
[[ " $* " == *" --classic "* ]] && sdk=15.0
vtool -set-build-version macos 14.0 "$sdk" -replace \
  -output "$APP/Contents/MacOS/DesignLab" "$APP/Contents/MacOS/DesignLab" 2>/dev/null
codesign --force --sign - "$APP" >/dev/null

case "${DESIGN_LAB_LANGUAGE:-en}" in
  de) locale=de_AT ;;
  *) locale=en_US ;;
esac
exec "$APP/Contents/MacOS/DesignLab" "$@" \
  -AppleLanguages "(${DESIGN_LAB_LANGUAGE:-en})" -AppleLocale "$locale"
