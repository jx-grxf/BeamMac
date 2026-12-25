#!/usr/bin/env bash
# Collects the texts from the source into Resources/Localizable.xcstrings and
# lists the ones without a German translation. New keys are added, keys that no
# longer appear are marked stale.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CATALOG="$ROOT_DIR/Resources/Localizable.xcstrings"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

swift build --package-path "$ROOT_DIR" >/dev/null
frameworks="$(swift build --package-path "$ROOT_DIR" --show-bin-path)"
cd "$work"
find "$ROOT_DIR/Sources/BeamMac" -name '*.swift' -print0 | xargs -0 xcrun swiftc -swift-version 6 \
  -target arm64-apple-macos14.0 -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-name BeamMac \
  -F "$frameworks" -emit-localized-strings -emit-localized-strings-path "$work" \
  -emit-module -emit-module-path "$work/BeamMac.swiftmodule" -c
xcrun xcstringstool sync "$CATALOG" --stringsdata "$work"/*.stringsdata
python3 - "$CATALOG" <<'PY'
import json, sys
strings = json.load(open(sys.argv[1]))["strings"]
for key, entry in sorted(strings.items()):
    if entry.get("extractionState") == "stale":
        print("stale:", repr(key))
    elif "de" not in entry.get("localizations", {}) and entry.get("shouldTranslate", True):
        print("no German:", repr(key))
PY
