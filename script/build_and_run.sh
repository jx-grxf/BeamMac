#!/usr/bin/env bash
# Usage: script/build_and_run.sh [run|build|install|release]
#   install copies BeamMac.app to ~/Applications
#   release builds a bundle that does not point at this checkout and packs it
#   into dist/BeamMac-<version>.dmg
set -euo pipefail

MODE="${1:-run}"
APP_NAME="BeamMac"
BUNDLE_ID="${BEAMMAC_BUNDLE_ID:-at.johannesgrof.BeamMac}"
APP_VERSION="${BEAMMAC_VERSION:-0.2.0}"
CONFIGURATION="${BEAMMAC_CONFIGURATION:-release}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_NUMBER="${BEAMMAC_BUILD:-$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 1)}"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
# Without the public key the app only points at new releases; with it, Sparkle
# installs them. The matching private key signs the appcast.
SPARKLE_PUBLIC_KEY="${BEAMMAC_SPARKLE_PUBLIC_KEY:-}"

cd "$ROOT_DIR"
[[ "$MODE" == run || "$MODE" == install ]] && { pkill -x "$APP_NAME" >/dev/null 2>&1 || true; }
swift build -c "$CONFIGURATION"
BIN_PATH="$(swift build -c "$CONFIGURATION" --show-bin-path)"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$APP_BUNDLE/Contents/Frameworks"
cp "$BIN_PATH/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
SPARKLE="$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
cp -R "$BIN_PATH/Sparkle.framework" "$SPARKLE"
if [[ "$(otool -l "$BINARY")" != *'@executable_path/../Frameworks'* ]]; then
  install_name_tool -add_rpath '@executable_path/../Frameworks' "$BINARY"
fi
# swift build stamps the deployment target as the SDK version, and macOS keeps
# apps built with an old SDK on the old look.
SDK_VERSION="${BEAMMAC_SDK_VERSION:-$(xcrun --sdk macosx --show-sdk-version)}"
vtool -set-build-version macos 14.0 "$SDK_VERSION" -replace -output "$BINARY" "$BINARY"

# Assets.car carries the light, dark and tinted icon, AppIcon.icns the one for
# the disk image and the game's own bundle.
xcrun actool "$ROOT_DIR/Assets/AppIcon.icon" --compile "$APP_BUNDLE/Contents/Resources" \
  --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon \
  --output-partial-info-plist "$DIST_DIR/icon.plist" >/dev/null
cp Resources/*.png "$APP_BUNDLE/Contents/Resources/"
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory "$APP_BUNDLE/Contents/Resources"
mkdir -p "$APP_BUNDLE/Contents/Resources/BeamMac"
cp -R bin lib config "$APP_BUNDLE/Contents/Resources/BeamMac/"
# Wine is an Intel program, and so is everything it loads.
ADDON="$APP_BUNDLE/Contents/Resources/BeamMac/lib/fullscreen.dylib"
xcrun clang -arch x86_64 -mmacosx-version-min=14.0 -fobjc-arc -Os -Wall -Werror -dynamiclib \
  -framework Foundation -o "$ADDON" lib/fullscreen.m
rm "$APP_BUNDLE/Contents/Resources/BeamMac/lib/fullscreen.m"
# Development builds also know the checkout, so an install that lives there
# keeps its data. Release builds keep everything in Application Support.
dev_keys=""
if [[ "$MODE" != release ]]; then
  dev_keys="<key>BeamMacRoot</key><string>$ROOT_DIR</string>"
fi
sparkle_keys=""
if [[ -n "$SPARKLE_PUBLIC_KEY" ]]; then
  sparkle_keys="<key>SUPublicEDKey</key><string>$SPARKLE_PUBLIC_KEY</string>
  <key>SUFeedURL</key><string>${BEAMMAC_FEED_URL:-https://github.com/jx-grxf/BeamMac/releases/latest/download/appcast.xml}</string>"
  # A feed on this Mac, to try an update before it is out.
  [[ -z "${BEAMMAC_FEED_URL:-}" ]] || sparkle_keys+="<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>"
fi

cat >"$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$APP_VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Johannes Grof</string>
  $dev_keys
  $sparkle_keys
</dict>
</plist>
PLIST

# BEAMMAC_SIGN_IDENTITY signs with a Developer ID and the hardened runtime that
# notarization requires; without it the bundle is only ad-hoc signed.
sign=(codesign --force --sign -)
if [[ -n "${BEAMMAC_SIGN_IDENTITY:-}" ]]; then
  sign=(codesign --force --options runtime --timestamp --sign "$BEAMMAC_SIGN_IDENTITY")
fi
# From the inside out; --deep would drop the entitlements of Sparkle's helpers.
for part in XPCServices/Downloader.xpc XPCServices/Installer.xpc Autoupdate Updater.app; do
  "${sign[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/$part"
done
"${sign[@]}" "$SPARKLE"
"${sign[@]}" "$ADDON"
"${sign[@]}" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

case "$MODE" in
  run) open "$APP_BUNDLE" ;;
  install)
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/$APP_NAME.app"
    cp -R "$APP_BUNDLE" "$HOME/Applications/"
    open "$HOME/Applications/$APP_NAME.app"
    ;;
  build) ;;
  release)
    dmg="$DIST_DIR/$APP_NAME-$APP_VERSION.dmg"
    staging="$DIST_DIR/dmg"
    rm -rf "$staging" "$dmg"
    mkdir -p "$staging"
    cp -R "$APP_BUNDLE" "$staging/"
    ln -s /Applications "$staging/Applications"
    cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$staging/.VolumeIcon.icns"
    # The volume shows its own icon only with a flag on its root folder, which
    # hdiutil does not copy, so it is set on a writable image first.
    writable="$DIST_DIR/$APP_NAME-writable.dmg"
    mount="$DIST_DIR/mount"
    rm -rf "$writable" "$mount"
    hdiutil create -volname "$APP_NAME" -srcfolder "$staging" -fs HFS+ -format UDRW "$writable" >/dev/null
    hdiutil attach "$writable" -mountpoint "$mount" -nobrowse -noautoopen >/dev/null
    xcrun SetFile -a C "$mount"
    hdiutil detach "$mount" >/dev/null
    hdiutil convert "$writable" -format UDZO -o "$dmg" >/dev/null
    rm -rf "$staging" "$writable" "$mount"
    [[ -n "${BEAMMAC_SIGN_IDENTITY:-}" ]] && codesign --force --timestamp --sign "$BEAMMAC_SIGN_IDENTITY" "$dmg"
    echo "$dmg"
    ;;
  *) echo "unknown mode: $MODE" >&2; exit 1 ;;
esac
echo "$APP_BUNDLE"
