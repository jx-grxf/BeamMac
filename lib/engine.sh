# shellcheck shell=bash
# Unpacks and assembles the engines, for bin/setup and for the first start with
# DirectX 12. Needs lib/common.sh.

# unpack <archive> <directory> [tar arguments]: extracts into a fresh directory.
unpack() {
  local archive="$1" into="$2"
  shift 2
  rm -rf "$into"
  mkdir -p "$into"
  tar xJf "$archive" -C "$into" "$@" || die setup.unpack-failed \
    "$(basename "$archive") could not be unpacked. Check the free space and try again." \
    "$(basename "$archive") ließ sich nicht entpacken. Prüf den freien Platz und versuch es noch einmal." \
    "file=$(basename "$archive")"
}

write_engine_plist() {
  local app="$1" id="$2"
  cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>at.johannesgrof.BeamMac.$id</string>
  <key>CFBundleName</key><string>BeamNG.drive</string>
  <key>CFBundleExecutable</key><string>wine</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.racing-games</string>
  <key>LSSupportsGameMode</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
  finish_engine_bundle "$app"
}

# clone_engine <source app> <target app>: an APFS clone under a temporary name.
clone_engine() {
  rm -rf "$2.partial"
  cp -cR "$1" "$2.partial"
}

# D3DMetal replaces Wine's builtin d3d11/dxgi, so it lives in an APFS clone of
# the engine. Both engines share one prefix and one Steam install. The .so files
# are links to one library that keeps shared state; cp -R keeps them links.
build_d3dmetal_engine() {
  local target app new
  target="$(engine_dir d3dmetal)"
  app="$(dirname "$target")"
  if [[ -x "$target/MacOS/wine" || ! -d "$ENGINES/d3dmetal" ]]; then return 0; fi
  log setup.build-variant "Building the D3DMetal engine" "Baue D3DMetal-Variante der Engine" "backend=d3dmetal"
  clone_engine "$(dirname "$(engine_dir dxmt)")" "$app"
  new="$app.partial/Contents/lib"
  mkdir -p "$new/external"
  cp -R "$ENGINES/d3dmetal/external/." "$new/external/"
  cp -R "$ENGINES/d3dmetal/wine/x86_64-windows/." "$new/wine/x86_64-windows/"
  cp -R "$ENGINES/d3dmetal/wine/x86_64-unix/." "$new/wine/x86_64-unix/"
  mv "$app.partial" "$app"
}

# Apple asks for macOS 15 in the Read Me of D3DMetal 4.
DX12_MACOS=15

# install_dx12: gets a D3DMetal that runs BeamNG with Direct3D 12 and rebuilds
# its engine. Only D3DMetal comes out of the template; the libraries the DXMT
# engine uses stay the ones it was tested with. Ends Steam before the swap;
# returns 1 if a game came up in the meantime, which nothing may end.
# shellcheck disable=SC2086
install_dx12() {
  local entry version sha archive urls contents tmp="$ENGINES/dx12.partial" other
  if other="$(lock_owner setup)"; then
    die setup.already-running "Another setup is still running. Wait until it is done." \
      "Es läuft schon eine Einrichtung. Warte, bis sie fertig ist." "pid=$other"
  fi
  step dx12 1 1 "Downloading DirectX 12 support (D3DMetal, about 100 MB)" "DirectX-12-Unterstützung laden (D3DMetal, rund 100 MB)"
  for entry in "${TEMPLATE_SOURCES[@]}"; do
    read -r version sha urls <<<"$entry"
    (( ${version##*.} >= DX12_TEMPLATE )) || continue
    archive="$DOWNLOADS/template/$(basename "${urls%% *}")"
    if ! try_fetch "$sha" "$archive" $urls; then
      if source_gone; then continue; else fetch_failed; fi
    fi
    log setup.unpack "Unpacking D3DMetal" "Entpacke D3DMetal" "part=d3dmetal" "version=$version"
    contents="Template-$version.app/Contents"
    unpack "$archive" "$tmp" "$contents/SharedSupport/renderer/d3dmetal"
    wait_for_login
    case "$STEAM_STATE" in running|launcher|launching|question) rm -rf "$tmp"; return 1 ;; esac
    if [[ -n "$SERVER_PID$STEAM_PID$ORPHAN_PID" ]]; then "$ROOT/bin/stop"; fi
    rm -rf "$ENGINES/d3dmetal" "$(dirname "$(engine_dir d3dmetal)")"
    mv "$tmp/$contents/SharedSupport/renderer/d3dmetal" "$ENGINES/d3dmetal"
    build_d3dmetal_engine
    write_engine_plist "$(dirname "$(engine_dir d3dmetal)")" engine.d3dmetal
    # Unpacked it is all there, and the archive takes 100 MB.
    rm -rf "$tmp" "$archive"
    return 0
  done
  fetch_failed
}

# Someone typing a password must not lose the window.
wait_for_login() {
  local start=$SECONDS
  steam_state
  [[ "$STEAM_STATE" == login ]] || return 0
  log steam.login "Log in to Steam in its window" "Melde dich im Steam-Fenster an"
  while [[ "$STEAM_STATE" == login ]] && (( SECONDS - start < STEAM_LIMIT_USER )); do
    sleep "$STEAM_POLL"
    steam_state
  done
}
