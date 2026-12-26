#!/usr/bin/env bash
# Usage: script/make_appcast.sh dist/BeamMac-<version>.dmg
# Writes dist/appcast.xml, the feed Sparkle reads from the latest release. Run it
# after notarizing: stapling changes the DMG, and with it the signature.
# The private key comes from BEAMMAC_SPARKLE_PRIVATE_KEY or from the keychain
# (account "beammac").
set -euo pipefail
cd "$(dirname "$0")/.."

dmg="${1:?usage: script/make_appcast.sh <dmg>}"
info="dist/BeamMac.app/Contents/Info.plist"
value() { /usr/libexec/PlistBuddy -c "Print :$1" "$info"; }
version="$(value CFBundleShortVersionString)"
[[ "$(basename "$dmg")" == "BeamMac-$version.dmg" ]] || { echo "$dmg does not match the built app ($version)" >&2; exit 1; }
[[ -n "$(value SUPublicEDKey)" ]] || { echo "the app was built without the public key" >&2; exit 1; }
notes="docs/releases/v$version.md"
[[ -f "$notes" ]] || { echo "$notes is missing" >&2; exit 1; }

sign_update=".build/artifacts/sparkle/Sparkle/bin/sign_update"
if [[ -n "${BEAMMAC_SPARKLE_PRIVATE_KEY:-}" ]]; then
  key=(--ed-key-file -)
else
  key=(--account beammac)
fi
signature="$(printf '%s' "${BEAMMAC_SPARKLE_PRIVATE_KEY:-}" | "$sign_update" "${key[@]}" -p "$dmg")"
# A key that does not belong to the app would leave everybody on this version.
swift script/verify_update.swift "$(value SUPublicEDKey)" "$signature" "$dmg"

cat >dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>BeamMac</title>
    <item>
      <title>BeamMac $version</title>
      <link>https://github.com/jx-grxf/BeamMac/releases/tag/v$version</link>
      <description sparkle:format="markdown"><![CDATA[$(cat "$notes")]]></description>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$(value CFBundleVersion)</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(value LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/jx-grxf/BeamMac/releases/download/v$version/BeamMac-$version.dmg" length="$(stat -f %z "$dmg")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
xmllint --noout dist/appcast.xml
echo "dist/appcast.xml"
