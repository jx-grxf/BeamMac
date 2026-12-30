#!/usr/bin/env bash
set -euo pipefail

# ROOT holds the scripts and the default config; inside BeamMac.app that is
# read-only. Engines, the prefix and the game live in BEAMMAC_HOME. A checkout
# that already has a prefix keeps using itself.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "${BEAMMAC_HOME:-}" ]]; then
  if [[ -d "$ROOT/data/prefix" ]]; then
    BEAMMAC_HOME="$ROOT"
  else
    BEAMMAC_HOME="$HOME/Library/Application Support/BeamMac"
  fi
fi
# The wineserver shows up in ps under its real path. With a link in here
# steam_scan would miss it and take a healthy Steam for a crashed one.
if [[ -d "$BEAMMAC_HOME" ]]; then BEAMMAC_HOME="$(cd "$BEAMMAC_HOME" && pwd -P)"; fi
DOWNLOADS="$BEAMMAC_HOME/downloads"
ENGINES="$BEAMMAC_HOME/engines"
DATA="$BEAMMAC_HOME/data"
CONFIG="$ROOT/config"
PREFIX="$DATA/prefix"

source "$ROOT/lib/messages.sh"
source "$ROOT/lib/download.sh"

BEAMNG_APPID=284160

# Every download is pinned to a checksum. Sikarugir deletes old wrapper
# templates within weeks, so each part names further versions or sources that
# are tried in order. Entries are "<version> <sha256> <url> [url ...]"; every
# address has the same file. MIRROR holds unchanged copies of what may be passed
# on. The template and Steam are missing there on purpose: nobody may
# redistribute Apple's D3DMetal or Valve's client.
SIKARUGIR="https://github.com/Sikarugir-App"
MIRROR="https://cdn.johannesgrof.me/beammac"
# Only this Wine: with 10.0_6 the current Steam never gets to its login window.
# Sikarugir has kept its old engines so far, unlike the templates.
WINE_SOURCES=(
  "10.0_8 2a6bcf2a3bf13cddf825599b6bc1e3659cbf71e1282c6d77141a92f6ac8d4c68 $SIKARUGIR/Engines/releases/download/v1.0/WS12WineSikarugir10.0_8.tar.xz $MIRROR/WS12WineSikarugir10.0_8.tar.xz"
)
# The wrapper template carries the dylibs the engine links against and Apple's
# D3DMetal. 1.0.30 has the same D3DMetal (4.0b3) as 1.0.24, which BeamMac 0.1
# used. 1.0.31 comes with 4.0b4, which DirectX 12 needs, but also with other
# builds of SDL, GnuTLS and FreeType, so it stays second for the setup.
TEMPLATE_SOURCES=(
  "1.0.30 addfb59e7eebf19a8a5cd119f968c73c6ab81ef0b3f6b47d4ebc74383e920eca $SIKARUGIR/Wrapper/releases/download/v1.0/Template-1.0.30.tar.xz"
  "1.0.31 39f8d3ee1bfbb6f106cddef7a6106159b49d4ac5427e7f138f1284e7091a81f5 $SIKARUGIR/Wrapper/releases/download/v1.0/Template-1.0.31.tar.xz"
)
# First template (1.0.x) whose D3DMetal runs BeamNG with Direct3D 12.
DX12_TEMPLATE=31
# Without a template the libraries come from our own package of the free ones
# (script/pack_libraries.sh), or out of a WineHQ build for macOS. Neither has
# D3DMetal or, in our package, GStreamer, which Wine uses to play videos; DXMT
# needs neither. Checked up to Steam's login window, not in the game.
LIBRARY_SOURCES=(
  "libraries-1 8b7a8091dffa53ae4959078f4794eabef82399302007bdc1e8b635241989a127 $MIRROR/wine-libraries-1.tar.xz"
  "11.0_1 b50dc50ec7f41d58b115a6b685d4d1315ba3c797bd3aa0f49213f2703cb82388 https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.0_1/wine-stable-11.0_1-macos-x64.tar.xz"
)
# DXMT from its main branch: the build inside the template crashes BeamNG 0.40
# while a level loads (a command helper used its device before it was set).
# On top of it the fork's dxgi.maxFrameLatency, which overrides how many frames
# the game lets the CPU queue ahead of the GPU.
DXMT_VERSION="v0.80-267-ga945c2b"
DXMT_URLS=(
  "https://github.com/jx-grxf/BeamMac/releases/download/dxmt-a945c2b/dxmt-a945c2b.tar.xz"
  "$MIRROR/dxmt-a945c2b.tar.xz"
)
DXMT_SHA="5fa213a805298ee3a2f3e5c531602106d68563043c09009e13659233673388c8"
# The same installer on Valve's three CDNs.
STEAM_SETUP_URLS=(
  "https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe"
  "https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"
  "https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe"
)

# dxmt: DXMT for BeamNG, Steam on wined3d
# d3dmetal: Apple's D3DMetal from the Game Porting Toolkit
# wined3d: plain Wine OpenGL path, only for comparison
BACKEND="${BEAMNG_BACKEND:-dxmt}"
# BeamNG's -gfx argument: dx11, or d3d12, which only D3DMetal translates.
GFX="${BEAMNG_GFX:-dx11}"
UPSCALER="${BEAMNG_UPSCALER:-metalfx}"
# The BeamMac Game Pack: MSync, AVX for Rosetta and no Steam overlay here,
# MetalFX, frame pacing and low latency through the DXMT config the app writes.
# 0 starts the game the way Wine alone would, to compare against.
PACK="${BEAMNG_PACK:-1}"
# Backing scale of the display the game opens on; the app passes the real one.
SCALE="${BEAMNG_SCALE:-2}"

# Each engine is an app bundle: macOS only enables Game Mode (CPU and GPU
# priority, faster Bluetooth polling for controllers) for a process it can tie
# to an app in the games category. DXMT replaces the builtin d3d11/dxgi of the
# main engine, so the other two backends run from APFS clones with their own DLLs.

engine_dir() {
  case "$1" in
    d3dmetal) echo "$ENGINES/BeamNG D3DMetal.app/Contents" ;;
    wined3d) echo "$ENGINES/BeamNG WineD3D.app/Contents" ;;
    *) echo "$ENGINES/BeamNG.app/Contents" ;;
  esac
}

# Version of the installed D3DMetal, such as 4.0b4; empty without one.
d3dmetal_version() {
  local info; info="$(engine_dir d3dmetal)/lib/external/D3DMetal.framework/Versions/A/Resources/Info.plist"
  [[ -f "$info" ]] || return 0
  plutil -extract CFBundleShortVersionString raw -o - "$info" 2>/dev/null || true
}

# runs_dx12 <version>: 4.0b3 refuses the indirect draws of BeamNG 0.40 with
# 0x80070057, and objects are missing. 4.0b4 draws them (tools/dx12 in the
# spike/dx12 branch). A version without b is a final one.
runs_dx12() {
  [[ "$1" =~ ^([0-9]+)\.([0-9]+)(\.[0-9]+)*(b([0-9]+))?$ ]] || return 1
  local release=$(( BASH_REMATCH[1] * 1000 + BASH_REMATCH[2] )) beta="${BASH_REMATCH[5]:-999}"
  (( release > 4000 || (release == 4000 && beta >= 4) ))
}

wine_bin() { echo "$(engine_dir "$1")/MacOS/wine"; }
wineserver_bin() { echo "$(engine_dir "$1")/MacOS/wineserver"; }
# Which Wine the engine is; installs from before 0.2 have no such file.
WINE_VERSION_FILE="$ENGINES/wine.version"

# True if the installed Wine is one of the versions this BeamMac works with.
wine_current() {
  local entry installed
  installed="$(cat "$WINE_VERSION_FILE" 2>/dev/null || echo 10.0_8)"
  for entry in "${WINE_SOURCES[@]}"; do [[ "${entry%% *}" == "$installed" ]] && return 0; done
  return 1
}

# True if an app update brought a newer engine; bin/setup fetches what changed.
engine_outdated() {
  [[ -x "$(wine_bin dxmt)" && -f "$ENGINES/dxmt/version" ]] || return 1
  [[ "$(cat "$ENGINES/dxmt/version")" != "$DXMT_VERSION" ]] || ! wine_current
}

steam_dir() { echo "$PREFIX/drive_c/Program Files (x86)/Steam"; }
# The installer writes Steam.exe, the client's own update steam.exe. That only
# matters on a disk that tells the two apart.
steam_exe() {
  local dir; dir="$(steam_dir)"
  if [[ ! -f "$dir/steam.exe" && -f "$dir/Steam.exe" ]]; then echo "$dir/Steam.exe"; else echo "$dir/steam.exe"; fi
}

# One file per kind of work ("setup", "launch", "stop") holds the pid of the
# script doing it, so two of them never touch the same files or start two Steams.
lock_file() { echo "$BEAMMAC_HOME/$1.pid"; }

lock_owner() {
  local pid
  pid="$(cat "$(lock_file "$1")" 2>/dev/null || true)"
  [[ "$pid" =~ ^[0-9]+$ && "$pid" != "$$" ]] || return 1
  # The pid may belong to something else after a crash or a reboot.
  [[ "$(ps -o command= -p "$pid" 2>/dev/null || true)" == *bash*bin/* ]] || return 1
  echo "$pid"
}

lock_held() { lock_owner "$1" >/dev/null; }

take_lock() {
  mkdir -p "$BEAMMAC_HOME"
  echo $$ >"$(lock_file "$1")"
  HELD_LOCKS+=" $1"
  trap 'release_locks' EXIT
}

# end_script <lock>: ends the script holding a lock and what it is waiting for.
# The script goes first, or it would report its child's end as a failure.
end_script() {
  local pid children child
  pid="$(lock_owner "$1")" || return 1
  children="$(ps -axo ppid=,pid= | awk -v root="$pid" '
    { parent[$2] = $1 }
    END { for (p in parent) for (q = parent[p]; q > 1; q = parent[q]) if (q == root) { print p; break } }')"
  kill -TERM "$pid" 2>/dev/null || true
  for child in $children; do kill -TERM "$child" 2>/dev/null || true; done
  rm -f "$(lock_file "$1")"
}

HELD_LOCKS=""
release_locks() {
  local name
  for name in $HELD_LOCKS; do rm -f "$(lock_file "$name")"; done
}

# steam.exe runs straight from the engine bundle and would sit in the Dock as
# a second, blank icon next to Steam's window. As a UI element it stays out;
# Wine still brings a process into the Dock once it shows a window, and then
# the bundle icon is what it gets.
# Every other Wine process, the game included, is started as
# Contents/lib/wine/../../bin/wine, which macOS does not see as part of the
# bundle: no name, no icon and no Game Mode. A copy of Info.plist next to the
# binary makes bin/ a flat bundle of its own with the same identity.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

engine_icon() {
  local icon
  for icon in "$ROOT/../AppIcon.icns" "$ROOT/Assets/AppIcon.icns"; do
    [[ -f "$icon" ]] && { echo "$icon"; return 0; }
  done
  return 1
}

finish_engine_bundle() {
  local app="$1" icon
  plutil -replace LSUIElement -bool true "$app/Contents/Info.plist"
  if icon="$(engine_icon)"; then
    mkdir -p "$app/Contents/Resources"
    cp "$icon" "$app/Contents/Resources/AppIcon.icns"
    plutil -replace CFBundleIconFile -string AppIcon "$app/Contents/Info.plist"
    cp "$icon" "$app/Contents/MacOS/AppIcon.icns"
  fi
  cp "$app/Contents/Info.plist" "$app/Contents/MacOS/Info.plist"
  # Launch Services caches bundle info and would keep the old Dock behavior.
  touch "$app"
  "$LSREGISTER" -f "$app" 2>/dev/null || true
}

# Engines set up before finish_engine_bundle existed, or rewritten by bin/setup.
update_engine_bundles() {
  local app
  for app in "$ENGINES"/*.app; do
    [[ -f "$app/Contents/Info.plist" ]] || continue
    cmp -s "$app/Contents/Info.plist" "$app/Contents/MacOS/Info.plist" && continue
    finish_engine_bundle "$app"
  done
}

wine_env() {
  local backend="$1"
  export WINEPREFIX="$PREFIX"
  # Errors stay on: they are rare, and without them a crash leaves no trace.
  # Not MSync's: a process that lost its wineserver repeats them without end,
  # about 30 MB of log per second.
  export WINEDEBUG="${WINEDEBUG:-fixme-all,err-msync}"
  # The engine binaries have no rpath; Sikarugir's launcher resolves its
  # dylibs the same way. Calling wine through /usr/bin/arch would strip this.
  export DYLD_FALLBACK_LIBRARY_PATH="$ENGINES/frameworks:$ENGINES/frameworks/GStreamer.framework/Libraries:/usr/lib"
  # The app writes its graphics settings to data/; the tracked file is the default.
  local conf="$CONFIG/dxmt.conf"
  [[ -f "$DATA/dxmt.conf" ]] && conf="$DATA/dxmt.conf"
  export DXMT_CONFIG_FILE="Z:${conf//\//\\}"
  export DXMT_SHADER_CACHE_PATH="$DATA/shader-cache/"
  # metalfx: the game renders at the screen size in points and DXMT's MetalFX
  #   scales the whole frame, UI included, to the panel.
  # game: the game renders at the panel's pixels and its own temporal upscaler
  #   (DLSS through DXMT's NV extension, else FSR) scales only the 3D world, so
  #   text stays sharp.
  # off: native pixels, no upscaling.
  case "$UPSCALER" in
    metalfx) export DXMT_METALFX_SPATIAL_SWAPCHAIN=1 ;;
    game) export DXMT_METALFX_SPATIAL_SWAPCHAIN=0 DXMT_ENABLE_NVEXT=1 ;;
    *) export DXMT_METALFX_SPATIAL_SWAPCHAIN=0 ;;
  esac
  # Wine would put a Steam.desktop file nobody can open on the Mac's desktop.
  export WINEDLLOVERRIDES="winemenubuilder.exe=d;${WINEDLLOVERRIDES:-}"
  export MTL_HUD_ENABLED="${BEAMNG_HUD:-0}"
  if [[ "$PACK" == 1 ]]; then
    export WINEMSYNC=1
    export ROSETTA_ADVERTISE_AVX=1
    # Steam injects its overlay into the game and hooks every Present, which
    # costs frame time; Steam ignores its own per-game switch for it.
    export WINEDLLOVERRIDES="gameoverlayrenderer,gameoverlayrenderer64=d;${WINEDLLOVERRIDES:-}"
  fi
  case "$backend" in
    d3dmetal|wined3d) export WINEDLLOVERRIDES="d3d11,dxgi,d3d10core=b;${WINEDLLOVERRIDES:-}" ;;
  esac
  # The game brings its own D3D12Core.dll, which D3DMetal has to stand in for.
  if [[ "$GFX" == d3d12 ]]; then export WINEDLLOVERRIDES="d3d12,d3d12core=b;${WINEDLLOVERRIDES:-}"; fi
  mkdir -p "$DATA/shader-cache"
}

# Retina mode decides whether the game sees the screen in points or pixels.
# It is set for the game executable only, so Steam keeps its normal size.
set_game_retina() {
  local want="$1" state="$DATA/game-retina"
  [[ "$(cat "$state" 2>/dev/null)" == "$want" ]] && return 0
  local reg="$DATA/game-retina.reg"
  {
    echo 'Windows Registry Editor Version 5.00'
    for exe in BeamNG.drive.x64.exe BeamNG.tech.x64.exe; do
      echo
      printf '[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\%s\\Mac Driver]\n' "$exe"
      printf '"RetinaMode"="%s"\n' "$want"
    done
  } >"$reg"
  run_wine "$BACKEND" regedit /S "$reg"
  echo "$want" >"$state"
}

# Without Retina mode macOS stretches Steam's 1x window over the panel, which
# blurs every line of text. In Retina mode Steam draws in pixels and scales its
# UI back up with -forcedesktopscaling.
set_steam_retina() {
  local want=y state="$DATA/steam-retina"
  [[ "$SCALE" == 1 ]] && want=n
  [[ "$(cat "$state" 2>/dev/null)" == "$want" ]] && return 0
  local reg="$DATA/steam-retina.reg"
  {
    echo 'Windows Registry Editor Version 5.00'
    for exe in steam.exe steamwebhelper.exe; do
      echo
      printf '[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\%s\\Mac Driver]\n' "$exe"
      printf '"RetinaMode"="%s"\n' "$want"
    done
  } >"$reg"
  run_wine "$BACKEND" regedit /S "$reg"
  echo "$want" >"$state"
}

# The add-on built from lib/fullscreen.m, or nothing in a checkout without one.
# It runs from a copy: macOS can refuse to load a library that still carries the
# download's quarantine flag, and Wine would not start at all then.
wine_addon() {
  local source="$ROOT/lib/fullscreen.dylib" copy="$ENGINES/fullscreen.dylib"
  if [[ -f "$source" ]] && ! cmp -s "$source" "$copy"; then
    # A running Wine still has the old file mapped, so it is replaced as a whole.
    { cat "$source" >"$copy.$$" && mv -f "$copy.$$" "$copy"; } 2>/dev/null || rm -f "$copy.$$"
  fi
  [[ ! -f "$copy" ]] || echo "$copy"
}

# Replaces the shell it runs in. The variable must not reach other programs, an
# arm64 one could not load the Intel library and would end right away.
start_wine() {
  local backend="$1" addon; shift
  addon="$(wine_addon)"
  [[ -z "$addon" ]] || export DYLD_INSERT_LIBRARIES="$addon"
  exec "$(wine_bin "$backend")" "$@"
}

run_wine() {
  local backend="$1"; shift
  wine_env "$backend"
  ( start_wine "$backend" "$@" )
}
