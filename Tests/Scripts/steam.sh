#!/usr/bin/env bash
# Usage: Tests/Scripts/steam.sh [name]   runs the start, stop and repair of
# Steam against a fake one (fake_wine.sh), with seconds instead of minutes
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WORK="$(mktemp -d)/Prüf Ordner"
mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd -P)"
export BEAMMAC_LANG=en BEAMMAC_EVENTS=1 STEAM_POLL=0.2 STEAM_LIMIT_CHECK=4 STEAM_LIMIT_UPDATE=4
export STEAM_LIMIT_START=4 STEAM_LIMIT_LAUNCH=4 STEAM_LIMIT_SCRIPT=4 STEAM_LIMIT_RESTART=2
export STEAM_LIMIT_HANDOFF=4 STEAM_LIMIT_SHUTDOWN=4 STEAM_LIMIT_CLOUD=120 STEAM_LIMIT_USER=4 STEAM_LIMIT_GAME_EXIT=3

failures=0
only="${1:-}"
name=""
clean() { [[ -n "${BEAMMAC_HOME:-}" ]] && "$BEAMMAC_HOME/engines/BeamNG.app/Contents/MacOS/wineserver" -k 2>/dev/null; pkill -9 -f "$HERE/fake_wine|$WORK" 2>/dev/null; return 0; }
trap 'clean; rm -rf "$(dirname "$WORK")"' EXIT

# scenario <name> <starts> <launches>: a fresh, set-up home. False if skipped.
scenario() {
  name="$1"
  [[ -n "$only" && "$name" != *"$only"* ]] && return 1
  clean >/dev/null 2>&1
  export BEAMMAC_HOME="$WORK/$RANDOM"
  FAKE="$BEAMMAC_HOME/fake"
  local bin="$BEAMMAC_HOME/engines/BeamNG.app/Contents/MacOS"
  STEAM="$BEAMMAC_HOME/data/prefix/drive_c/Program Files (x86)/Steam"
  mkdir -p "$bin" "$FAKE" "$STEAM/userdata/1/config" "$STEAM/logs"
  cp "$HERE/fake_wine.sh" "$bin/wine"
  cp "$HERE/fake_wine.sh" "$bin/wineserver"
  chmod +x "$bin/wine" "$bin/wineserver"
  mkfifo "$FAKE/idle"
  : >"$STEAM/steam.exe"
  echo "$2" >"$FAKE/starts"
  echo "$3" >"$FAKE/launches"
  : >"$FAKE/events"
  # A complete update check, so steam.cfg turns the next one off.
  echo "[$(date '+%Y-%m-%d') 00:00:00] Nothing to do" >"$STEAM/logs/bootstrap_log.txt"
  echo
  echo "$name"
}
check() {
  if "${@:2}"; then echo "  ok   $1"; else
    echo "  FAIL $1"; failures=$((failures + 1))
    sed 's/^/       | /' "$WORK/out" | grep -a "$(printf '@beammac')" | tail -12; sed 's/^/       > /' "$FAKE/events"
  fi
}
drive() { /bin/bash "$ROOT/bin/beamng" "$@" >"$WORK/out" 2>&1; }
stop() { /bin/bash "$ROOT/bin/stop" >"$WORK/out" 2>&1; }
state() { /bin/bash "$ROOT/bin/steam" status | sed -n 's/^@beammac	state	\([a-z]*\)	.*/\1/p'; }
state_is() { local now; now="$(state)"; [[ "$now" == "$1" ]] || { echo "       state is $now"; return 1; }; }
reaches() { for _ in $(seq 60); do [[ "$(state)" == "$1" ]] && return 0; sleep 0.2; done; echo "       state is $(state)"; return 1; }
said() { grep -aq "^@beammac	[a-z]*	$1	.*${2:-}" "$WORK/out"; }
never_said() { ! said "$@"; }
happened() { [[ "$(grep -c "^$1" "$FAKE/events")" == "$2" ]]; }
fails_with() { ! drive "${@:2}" && said "$1"; }
no_steam() { [[ "$(ps -axww -o command= | grep -c "^$STEAM/steam.exe")" == 0 ]]; }
# What macOS leaves behind after BeamMac was force-quit.
lose_server() { pkill -9 -f "^$BEAMMAC_HOME/engines/.*wineserver$"; sleep 0.3; }
one_steam() { [[ "$(ps -axo command= | grep -c "^$STEAM/steam.exe")" == 1 ]]; }

if scenario "A cold start reaches the game" "ok" "ok"; then
  check "off before" state_is off
  check "starts" drive
  check "says it is running" said launch.running
  check "running" state_is running
  check "one start, no restart" happened start 1
  check "skips BeamNG's launcher" grep -q -- '-gfx dx11' "$FAKE/events"
  check "a second start changes nothing" drive
  check "  and says so" said launch.already-running
  check "stops" stop
  check "off after" state_is off
  check "Steam uploaded before it ended" test "$(tr '\n' ' ' <"$FAKE/events" | grep -c 'uploaded shutdown')" == 1
fi

if scenario "The very first start" "ok" "ok"; then
  rm -r "$STEAM/logs"
  check "a state without any log" state_is off
  # Steam takes a moment until it writes its first line.
  touch "$FAKE/slow"
  check "starts" drive
  check "Steam looks for updates" test ! -e "$STEAM/steam.cfg"
fi

if scenario "A running Steam takes the next launch without a restart" "ok" "ok"; then
  check "background start" drive --background
  check "ready" reaches ready
  check "drives" drive
  check "still the first Steam" happened start 1
fi

if scenario "A data folder behind a link" "ok ok" "ok"; then
  home="$BEAMMAC_HOME"
  ln -s "$home" "$home-link"
  export BEAMMAC_HOME="$home-link"
  check "background start" drive --background
  check "ready" reaches ready
  check "a second one finds it" drive --background
  check "still the first Steam" happened start 1
  check "stops" stop
  check "off after" state_is off
  export BEAMMAC_HOME="$home"
fi

if scenario "A BeamNG in another Wine app is not ours" "ok" "ok"; then
  drive --background; reaches ready
  (cd / && exec -a 'C:\Games\BeamNG.drive\Bin64\BeamNG.drive.x64.exe' cat <>"$FAKE/idle" >/dev/null 2>&1) & other=$!
  check "still ready" state_is ready
  kill "$other"; wait "$other" 2>/dev/null
fi

if scenario "Changed settings restart Steam once and cleanly" "ok ok" "ok"; then
  drive --background; reaches ready
  check "drives with the HUD" drive --hud
  check "says why" said steam.restart-settings
  check "shut down, not killed off" happened shutdown 1
  check "two starts" happened start 2
fi

if scenario "Another display does not restart Steam" "ok ok" "ok"; then
  drive --background --scale 2; reaches ready
  check "sharp Steam windows on a Retina display" grep -q '"RetinaMode"="y"' "$BEAMMAC_HOME/data/steam-retina.reg"
  check "drives at the other scale" drive --scale 1
  check "keeps the running Steam" happened start 1
  stop
  drive --background --scale 1; reaches ready
  check "the next Steam takes the new scale" grep -q '"RetinaMode"="n"' "$BEAMMAC_HOME/data/steam-retina.reg"
fi

if scenario "Steam updates itself and does not come back" "update ok" "ok"; then
  (drive) & runner=$!
  check "shows the update" reaches updating
  wait "$runner"
  check "starts it again" said steam.relaunch
  check "without calling it a repair" never_said steam.repair
  check "running" state_is running
fi

if scenario "Steam hangs after its update" "update-hang ok" "ok"; then
  check "drives" drive
  check "starts it again" said steam.relaunch
  check "one Steam" one_steam
fi

for how in boot network; do
  if scenario "Steam hangs while starting ($how)" "$how ok" "ok"; then
    drive --background
    check "the state says stuck" reaches stuck
    check "drives after one repair" drive
    check "repaired" said steam.repair
    check "two starts" happened start 2
    check "one Steam" one_steam
  fi
done

if scenario "Steam hangs every time" "boot boot boot" "ok"; then
  check "gives up with a reason" fails_with steam.stuck
  check "after one repair" happened start 2
fi

if scenario "Steam closes itself" "closes ok" "ok"; then
  check "drives after one repair" drive
  check "repaired" said steam.repair "phase=closed"
fi

if scenario "Nobody is logged in" "login" "ok"; then
  (drive) & runner=$!
  check "waits for the login" reaches login
  touch "$FAKE/password"
  wait "$runner"
  check "goes on by itself" said launch.running
  check "Steam was left alone" happened start 1
fi

if scenario "Nobody logs in" "login" "ok"; then
  check "ends with a reason" fails_with steam.login-timeout
  check "the login window stays" state_is login
  check "no restart" happened start 1
fi

if scenario "A cloud conflict is the user's to solve" "ok" "conflict"; then
  (drive) & runner=$!
  check "shows the question" reaches question
  heard() { for _ in $(seq 50); do said "$@" && return 0; sleep 0.1; done; return 1; }
  check "named it" heard steam.question "question=cloud-conflict"
  touch "$FAKE/answer"
  wait "$runner"
  check "goes on by itself" said launch.running
  check "one launch, one Steam" happened launch 1
fi

if scenario "An open question is not asked twice" "ok" "conflict"; then
  check "ends with a reason" fails_with launch.unanswered
  (drive) & runner=$!
  sleep 1
  touch "$FAKE/answer"
  wait "$runner"
  check "the next start waits for the same question" happened launch 1
  check "running" state_is running
fi

if scenario "The dialog is closed" "ok" "cancel"; then
  check "says so" fails_with launch.cancelled
  check "ready again" state_is ready
fi

if scenario "Steam does not hear the launch" "ok ok" "deaf ok"; then
  check "drives after one repair" drive
  check "repaired" said steam.repair "phase=handoff"
fi

if scenario "The launch hangs in Steam" "ok ok" "hang ok"; then
  check "drives after one repair" drive
  check "repaired" said steam.repair "phase=SynchronizingCloud"
fi

if scenario "The game closes right away" "ok" "crash"; then
  check "says so" fails_with launch.game-exited
fi

if scenario "BeamNG needs an update first" "ok" "update"; then
  check "leaves it to Steam" drive
  check "says so" said launch.updating-game
  check "no hang" state_is launching
fi

# Holds the upload until bin/stop says that it waits for it, and then longer
# than Steam gets without an upload.
upload_outlasts_the_limit() {
  touch "$FAKE/hold-upload"
  (until said stop.cloud; do sleep 0.1; done; sleep $((STEAM_LIMIT_SHUTDOWN + 1)); rm "$FAKE/hold-upload") & holder=$!
}
check_upload() {
  check "stops" stop
  check "says what it waits for" said stop.cloud
  check "not forced" never_said stop.forced
  check "uploaded" happened uploaded 1
  kill "$holder" 2>/dev/null
  wait "$holder" 2>/dev/null
}

if scenario "Stopping waits for the cloud" "ok" "ok"; then
  drive
  upload_outlasts_the_limit
  check_upload
fi

if scenario "A game that was closed just before is uploaded as well" "ok" "ok"; then
  drive
  upload_outlasts_the_limit
  echo taskkill >>"$FAKE/inbox"
  reaches ready
  # Steam's log counts in seconds, and the upload has to be older than the stop.
  sleep 1.1
  check_upload
fi

if scenario "Stopping a Steam that does not answer" "ok" "ok"; then
  drive --background; reaches ready
  touch "$FAKE/ignore-shutdown"
  # Steam restarted itself, the old process is still there, and both outlive
  # the wineserver.
  left=()
  for name in "$STEAM/steam.exe" 'C:\Program Files (x86)\Steam\steam.exe'; do
    (cd "$STEAM" && exec -a "$name" cat <>"$FAKE/idle" >/dev/null 2>&1) & left+=($!)
  done
  check "stops" stop
  check "by force" said stop.forced
  check "off" state_is off
  survivors() { kill -0 "${left[0]}" 2>/dev/null || kill -0 "${left[1]}" 2>/dev/null; }
  gone() { ! survivors; }
  check "nothing is left" gone
  kill -9 "${left[@]}" 2>/dev/null
  wait "${left[@]}" 2>/dev/null
fi

if scenario "Stopping during a start" "login" "ok"; then
  (drive; echo $? >"$WORK/code") & runner=$!
  reaches login
  /bin/bash "$ROOT/bin/stop" >/dev/null 2>&1
  wait "$runner" 2>/dev/null
  check "ends the start" test "$(cat "$WORK/code")" != 0
  check "off" state_is off
  check "and it stays off" happened start 1
fi

if scenario "Cancelling a start leaves Steam running" "login" "ok"; then
  (drive) & runner=$!
  reaches login
  /bin/bash "$ROOT/bin/cancel" >/dev/null 2>&1
  wait "$runner"
  check "Steam still waits for the login" state_is login
fi

if scenario "Two starts at once" "login" "ok"; then
  (/bin/bash "$ROOT/bin/beamng" >/dev/null 2>&1) & runner=$!
  reaches login
  check "the second is refused" fails_with launch.already-starting
  check "one Steam" one_steam
  /bin/bash "$ROOT/bin/cancel" >/dev/null 2>&1; wait "$runner"
fi

if scenario "BeamNG's launcher on request" "ok" "ok"; then
  config="$STEAM/userdata/1/config/localconfig.vdf"
  t=$'\t'
  printf '%s\n' '"UserLocalConfigStore"' '{' "$t\"Software\"" "$t{" "$t$t\"Valve\"" "$t$t{" "$t$t$t\"Steam\"" "$t$t$t{" \
    "$t$t$t$t\"apps\"" "$t$t$t$t{" "$t$t$t$t$t\"1\"" "$t$t$t$t$t{" "$t$t$t$t$t}" "$t$t$t$t}" "$t$t$t}" "$t$t}" "$t}" '}' >"$config"
  check "drives" drive
  check "a block for a game never played" grep -q '"LaunchOptions".*"-gfx dx11"' "$config"
  check "not twice" test "$(grep '^launch' "$FAKE/events" | grep -c -- '-gfx')" == 0
  stop
  sed -i '' 's/"-gfx dx11"/"-gfx vk -nosteam"/' "$config"
  drive; stop
  check "own options stay" grep -q '"LaunchOptions".*"-nosteam -gfx dx11"' "$config"
  drive --launcher
  check "without the renderer on request" grep -q '"LaunchOptions".*"-nosteam"' "$config"
  check "braces still match" test "$(grep -c '{' "$config")" == "$(grep -c '}' "$config")"
fi

if scenario "Uninstalling" "ok" "ok"; then
  drive --background; reaches ready
  touch "$BEAMMAC_HOME/mine.txt"
  uninstall() { /bin/bash "$ROOT/bin/uninstall" "$@" >"$WORK/out" 2>&1; }
  check "removes the engine" uninstall --engine
  check "after closing Steam" happened shutdown 1
  check "keeps Steam and the game" test -f "$STEAM/steam.exe"
  check "engine is gone" test ! -e "$BEAMMAC_HOME/engines"
  mkdir -p "$BEAMMAC_HOME/engines/BeamNG.app"
  check "removes the rest" uninstall --all
  check "Steam is gone" test ! -e "$BEAMMAC_HOME/data"
  check "someone else's file stays" test -f "$BEAMMAC_HOME/mine.txt"
  foreign() { ! uninstall --all && said uninstall.not-ours; }
  mkdir -p "$BEAMMAC_HOME/data"
  check "a folder that is not ours is left alone" foreign
  check "  completely" test -d "$BEAMMAC_HOME/data"
fi

# d3dmetal_engine <version>: a second engine whose D3DMetal has this version.
d3dmetal_engine() {
  local contents="$BEAMMAC_HOME/engines/BeamNG D3DMetal.app/Contents"
  local resources="$contents/lib/external/D3DMetal.framework/Versions/A/Resources"
  mkdir -p "$contents/MacOS" "$resources"
  cp "$HERE/fake_wine.sh" "$contents/MacOS/wine"
  cp "$HERE/fake_wine.sh" "$contents/MacOS/wineserver"
  plutil -create xml1 "$resources/Info.plist"
  plutil -insert CFBundleShortVersionString -string "$1" "$resources/Info.plist"
}

if scenario "A Steam without its wineserver" "ok ok ok" "ok"; then
  drive --background; reaches ready
  lose_server
  check "is not ready" state_is off
  check "stops" stop
  check "nothing is left" no_steam
  drive --background; reaches ready
  lose_server
  check "drives anyway" drive
  check "with one new Steam" one_steam
fi

if scenario "Tidying up after a crash" "ok ok" "ok"; then
  tidy() { STEAM_LOG_LIMIT=1000 /bin/bash "$ROOT/bin/steam" tidy >"$WORK/out" 2>&1; }
  fill() { head -c 5000 /dev/zero >>"$BEAMMAC_HOME/data/logs/steam.log"; }
  log_size() { stat -f %z "$BEAMMAC_HOME/data/logs/steam.log"; }
  drive --background; reaches ready
  fill
  check "leaves a running Steam alone" tidy
  check "  it is still ready" state_is ready
  check "  and so is its log" test "$(log_size)" -ge 5000
  lose_server
  check "ends one without a wineserver" tidy
  check "  nothing is left" no_steam
  check "  the log is empty" test "$(log_size)" == 0
fi

if scenario "Stopping while Steam is still starting" "network ok" "ok"; then
  drive --background; reaches starting
  began=$SECONDS
  check "stops" stop
  check "without waiting for an answer" test $((SECONDS - began)) -lt 4
  check "nothing is left" no_steam
  # The app quits seconds after it was opened.
  /bin/bash "$ROOT/bin/beamng" --background >/dev/null 2>&1 & starter=$!
  sleep 0.7
  check "stops the start itself" stop
  wait "$starter" 2>/dev/null
  sleep 1
  check "no Steam comes up later" no_steam
fi

if scenario "The stop goes on when macOS ends it with BeamMac" "ok" "ok"; then
  drive --background; reaches ready
  touch "$FAKE/ignore-shutdown"
  /bin/bash "$ROOT/bin/stop" >"$WORK/out" 2>&1 & stopper=$!
  sleep 1
  kill -TERM "$stopper"; lose_server
  wait "$stopper"
  check "says that it is done" said stop.done
  check "nothing is left" no_steam
fi

if scenario "DirectX 12 and back" "ok ok ok" "ok ok ok"; then
  d3dmetal_engine 4.0b4
  check "drives with DirectX 12" drive --dx12
  check "tells BeamNG" grep -q '^launch.*-gfx d3d12' "$FAKE/events"
  check "on D3DMetal" said steam.starting "backend=d3dmetal"
  check "without a download" never_said dx12
  stop
  check "Steam gets ready for DirectX 12 as well" drive --background --dx12
  reaches ready
  check "drives with DirectX 11 again" drive --dxmt
  check "after one restart of Steam" said steam.restart-settings
  check "tells BeamNG" grep -q '^launch.*-gfx dx11' "$FAKE/events"
  check "on DXMT" said steam.starting "backend=dxmt"
fi

if scenario "DirectX 12 with an old D3DMetal" "ok" "ok"; then
  d3dmetal_engine 4.0b3
  check "Steam in the background does not wait for a download" drive --background --dx12
  check "  and runs on DXMT" said steam.starting "backend=dxmt"
  check "  nothing is downloaded" never_said dx12
fi

if scenario "MetalFX scaling is left out with DirectX 12" "ok" "ok"; then
  d3dmetal_engine 4.0b4
  check "drives" drive --dx12 --upscaler metalfx
  check "the game scales" grep -q 'gfx=d3d12.*upscaler=game' "$BEAMMAC_HOME/data/steam-session"
fi

echo
if (( failures > 0 )); then echo "$failures failed"; exit 1; fi
echo "all passed"
