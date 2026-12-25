#!/usr/bin/env bash
# Usage: Tests/Scripts/dx12.sh   checks lib/engine.sh: which D3DMetal runs
# DirectX 12 and how a newer one replaces it, with made-up templates
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
WORK="$(cd "$WORK" && pwd -P)"
trap 'rm -rf "$WORK"' EXIT
export BEAMMAC_HOME="$WORK/Test Home" BEAMMAC_LANG=en BEAMMAC_EVENTS=1 STEAM_POLL=0.1 STEAM_LIMIT_USER=2
source "$HERE/../../lib/common.sh"
source "$ROOT/lib/steam.sh"
source "$ROOT/lib/engine.sh"
set +e
DOWNLOAD_RETRY_DELAY=0
LSREGISTER=/usr/bin/true

failures=0
check() {
  if "${@:2}"; then echo "ok   $1"; else echo "FAIL $1"; failures=$((failures + 1)); sed 's/^/       | /' "$WORK/out" 2>/dev/null | tail -5; fi
}
says() { grep -aq "^$EVENT_TAG"$'\t'"[a-z]*"$'\t'"$1"$'\t' "$WORK/out"; }
too_old() { ! runs_dx12 "$1"; }

for version in 4.0b4 4.0b10 4.0 4.0.1 4.1b1 5.0; do check "$version runs DirectX 12" runs_dx12 "$version"; done
for version in 4.0b3 4.0b1 3.0 2.1 "" nonsense; do check "\"$version\" does not" too_old "$version"; done

# d3dmetal <folder> <version>: as it lies in a template
d3dmetal() {
  local resources="$1/external/D3DMetal.framework/Versions/A/Resources"
  mkdir -p "$resources" "$1/wine/x86_64-unix" "$1/wine/x86_64-windows"
  plutil -create xml1 "$resources/Info.plist"
  plutil -insert CFBundleShortVersionString -string "$2" "$resources/Info.plist"
  echo "$2" >"$1/external/libd3dshared.dylib"
  ln -s ../../external/libd3dshared.dylib "$1/wine/x86_64-unix/d3d12.so"
  echo "$2" >"$1/wine/x86_64-windows/d3d12.dll"
}
# template <number> <version>: an archive and its entry for TEMPLATE_SOURCES
template() {
  local contents="$WORK/make/Template-1.0.$1.app/Contents" archive="$WORK/Template-1.0.$1.tar.xz"
  d3dmetal "$contents/SharedSupport/renderer/d3dmetal" "$2"
  mkdir -p "$contents/Frameworks"
  echo "other build" >"$contents/Frameworks/libSDL2.dylib"
  tar cJf "$archive" -C "$WORK/make" "Template-1.0.$1.app"
  ENTRY="1.0.$1 $(shasum -a 256 "$archive" | cut -d' ' -f1) file://$archive"
}
# home <version>: an installation with this D3DMetal, or without one
home() {
  rm -rf "$BEAMMAC_HOME"
  mkdir -p "$ENGINES/BeamNG.app/Contents/MacOS" "$ENGINES/BeamNG.app/Contents/lib/wine/"{x86_64-unix,x86_64-windows} "$ENGINES/frameworks" "$DATA/logs"
  printf '#!/bin/sh\nexit 0\n' | tee "$ENGINES/BeamNG.app/Contents/MacOS/wine" >"$ENGINES/BeamNG.app/Contents/MacOS/wineserver"
  chmod +x "$ENGINES/BeamNG.app/Contents/MacOS/"*
  echo dxmt >"$ENGINES/BeamNG.app/Contents/lib/wine/x86_64-windows/d3d11.dll"
  echo "tested build" >"$ENGINES/frameworks/libSDL2.dylib"
  [[ -n "${1:-}" ]] || return 0
  d3dmetal "$ENGINES/d3dmetal" "$1"
  (build_d3dmetal_engine) >/dev/null
}
install() { (install_dx12) >"$WORK/out" 2>&1; }
version_is() { [[ "$(d3dmetal_version)" == "$1" ]] || { echo "       version is $(d3dmetal_version)"; return 1; }; }

template 30 4.0b3; old="$ENTRY"
template 31 4.0b4; new="$ENTRY"
TEMPLATE_SOURCES=("$old" "$new")

home 4.0b3
check "starts with the old one" version_is 4.0b3
check "installs" install
check "takes the template that is new enough" version_is 4.0b4
check "says what it does" says dx12
engine="$(engine_dir d3dmetal)"
check "D3DMetal's parts stay links to one library" test -L "$engine/lib/wine/x86_64-unix/d3d12.so"
check "  and the link works" grep -q 4.0b4 "$engine/lib/wine/x86_64-unix/d3d12.so"
check "leaves the libraries alone" grep -q "tested build" "$ENGINES/frameworks/libSDL2.dylib"
check "leaves DXMT alone" grep -q dxmt "$ENGINES/BeamNG.app/Contents/lib/wine/x86_64-windows/d3d11.dll"
check "keeps no archive" test ! -e "$DOWNLOADS/template/Template-1.0.31.tar.xz"

home ""
check "works without any D3DMetal before" install
check "  same version" version_is 4.0b4

home 4.0b3
TEMPLATE_SOURCES=("$old" "1.0.31 0000 file://$WORK/gone.tar.xz")
failed() { ! install; }
check "a missing template is an error" failed
check "  and the old engine is still there" version_is 4.0b3
check "  with a runnable wine" test -x "$(wine_bin d3dmetal)"

TEMPLATE_SOURCES=("$new")
steam_state() { STEAM_STATE=running; }
check "a game that came up in the meantime goes first" failed
check "  nothing is swapped under it" version_is 4.0b3
check "  and it is no error" test -z "$(grep -a "$EVENT_TAG"$'\t'error "$WORK/out")"

echo
if (( failures > 0 )); then echo "$failures failed"; exit 1; fi
echo "all passed"
