#!/bin/bash
# Stands in for wine and wineserver in steam.sh: a Steam that writes the log
# lines of the real one and gets stuck in the same places. Reads what to do
# from $FAKE/starts (one word per start) and $FAKE/launches (one per launch).
FAKE="$BEAMMAC_HOME/fake"
PREFIX="$BEAMMAC_HOME/data/prefix"
STEAM="$PREFIX/drive_c/Program Files (x86)/Steam"
LOGS="$STEAM/logs"
GAME='C:\Program Files (x86)\Steam\steamapps\common\BeamNG.drive\Bin64\BeamNG.drive.x64.exe'

say() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $2" >>"$LOGS/$1.txt"; }
action() { say console_log "GameAction [AppID 284160, ActionID 1] : LaunchApp $1"; }
cloud() { say cloud_log "[AppID 284160] $1"; }
# next <list>: takes the first word off, "ok" when none is left.
next() {
  local first rest
  read -r first rest <"$FAKE/$1" || true
  echo "$rest" >"$FAKE/$1"
  echo "${first:-ok}"
}
# A process that shows up in ps under this name, without arguments.
idle_as() { (cd "$STEAM" && exec -a "$1" cat <>"$FAKE/idle" >/dev/null 2>&1) & echo $! >>"$FAKE/pids"; }

# Lasts until $FAKE/hold-upload is gone.
upload() {
  cloud "Starting sync (up,AC Exit,)"
  while [[ -e "$FAKE/hold-upload" ]]; do sleep 0.1; done
  cloud "Upload complete, result OK"
  echo uploaded >>"$FAKE/events"
  rm "$FAKE/uploading"
}

launch() {
  local how
  how="$(next launches)"
  echo "launch $how $*" >>"$FAKE/events"
  [[ "$how" == deaf ]] && return
  action 'changed task to RunningInstallScript with ""'
  action 'changed task to SynchronizingCloud with ""'
  case "$how" in
    conflict|cancel)
      action 'waiting for user response to SynchronizingCloud "cloudconflict"'
      if [[ "$how" == cancel ]]; then sleep 1.5; cloud "Starting sync (up,AC Exit,)"; return; fi
      while [[ ! -e "$FAKE/answer" ]]; do sleep 0.1; done
      action 'continues with user response "KeepRemote"' ;;
    hang) return ;;
    update) action 'changed task to DownloadingDepots with ""'; return ;;
  esac
  action 'waiting for user response to CreatingProcess ""'
  action 'continues with user response "CreatingProcess"'
  action 'changed task to Completed with ""'
  if [[ "$how" == crash ]]; then sleep 1; cloud "Starting sync (up,AC Exit,)"; return; fi
  idle_as "$GAME"
}

client() {
  local how
  how="$(next starts)"
  echo "start $how" >>"$FAKE/events"
  [[ -e "$FAKE/slow" ]] && sleep 1.5
  mkdir -p "$LOGS"
  say bootstrap_log 'Startup - Steam Client launched with: "C:\Program Files (x86)\Steam\steam.exe" -silent'
  case "$how" in
    closes) exit 0 ;;
    boot) while true; do sleep 1; done ;;
    update|update-hang)
      say bootstrap_log "Checking for available updates..."
      say bootstrap_log "Downloading update (50 of 200 KB)..."
      sleep 1.5
      say bootstrap_log "Extracting package..."
      say bootstrap_log "Update complete, launching Steam..."
      say bootstrap_log "Shutdown"
      [[ "$how" == update ]] && exit 0
      while true; do sleep 1; done ;;
  esac
  say bootstrap_log "Suppressing Steam update"
  say steamui_login "[ None ] SetLoginState: WaitingForNetwork - OK"
  [[ "$how" == network ]] && while true; do sleep 1; done
  if [[ "$how" == login ]]; then
    say steamui_login "[ WaitingForNetwork ] SetLoginState: WaitingForCredentials - OK"
    while [[ ! -e "$FAKE/password" ]]; do sleep 0.1; done
  fi
  sleep 0.5
  say steamui_login "[ WaitingForLibraryReady ] SetLoginState: Success - OK"
  local line
  while true; do
    if [[ -s "$FAKE/inbox" ]]; then
      line="$(cat "$FAKE/inbox")"
      : >"$FAKE/inbox"
      case "$line" in
        *-applaunch*) launch "$line" ;;
        *-shutdown*)
          [[ -e "$FAKE/ignore-shutdown" ]] && continue
          # Like the real one: first the saves, then the end.
          while [[ -e "$FAKE/uploading" ]]; do sleep 0.1; done
          say bootstrap_log "Shutdown"
          echo shutdown >>"$FAKE/events"
          exit 0 ;;
        *steam://*) echo "url $line" >>"$FAKE/events" ;;
        *taskkill*)
          pkill -f 'BeamNG\.drive\.x64\.exe$'
          touch "$FAKE/uploading"
          upload & ;;
      esac
    fi
    sleep 0.1
  done
}

case "$(basename "$0")" in
  wineserver)
    if [[ "${1:-}" == -k ]]; then
      echo killed >>"$FAKE/events"
      [[ -f "$FAKE/pids" ]] && xargs kill -9 <"$FAKE/pids" 2>/dev/null
      : >"$FAKE/pids"
    fi
    exit 0 ;;
esac

case "${1:-} ${*:2}" in
  *team.exe*-applaunch*|*team.exe*-shutdown*|*team.exe*steam://*|taskkill*) echo "$*" >>"$FAKE/inbox" ;;
  *team.exe*)
    # Under its real path, like the one Wine starts.
    idle_as "$(cd "$BEAMMAC_HOME/engines" && pwd -P)/BeamNG.app/Contents/lib/wine/../../bin/wineserver"
    echo $$ >>"$FAKE/pids"
    : >"$FAKE/inbox"
    exec -a "$1" /bin/bash "$0" --client ;;
  "--client "*) client ;;
esac
