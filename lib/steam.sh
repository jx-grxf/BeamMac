# shellcheck shell=bash
# Steam as one state, read from its processes and its own logs, and the few
# steps that move it from one state to the next. Needs lib/common.sh.
#
#   off         no Steam
#   updating    the client updates itself     phase, done, total (KB)
#   starting    up, but not logged in yet     phase
#   login       the login window is waiting for the user
#   ready       logged in, takes a launch
#   launching   Steam prepares the game       task
#   question    Steam waits for an answer     question
#   launcher    BeamNG's own launcher window is open
#   running     the game runs
#   stopping    bin/stop is at work
#   stuck       one of the above without progress for too long   was, phase, age

# Seconds without a new sign in the logs before a phase counts as stuck. Steam
# itself runs into 60 s network timeouts under Wine and recovers, so nothing
# that waits for the network may be shorter than that.
STEAM_LIMIT_CHECK="${STEAM_LIMIT_CHECK:-150}"
STEAM_LIMIT_UPDATE="${STEAM_LIMIT_UPDATE:-180}"
STEAM_LIMIT_START="${STEAM_LIMIT_START:-150}"
STEAM_LIMIT_LAUNCH="${STEAM_LIMIT_LAUNCH:-90}"
STEAM_LIMIT_SCRIPT="${STEAM_LIMIT_SCRIPT:-300}"
STEAM_LIMIT_RESTART="${STEAM_LIMIT_RESTART:-20}"
STEAM_LIMIT_HANDOFF="${STEAM_LIMIT_HANDOFF:-30}"
STEAM_LIMIT_SHUTDOWN="${STEAM_LIMIT_SHUTDOWN:-60}"
STEAM_LIMIT_CLOUD="${STEAM_LIMIT_CLOUD:-180}"
STEAM_LIMIT_GAME_EXIT="${STEAM_LIMIT_GAME_EXIT:-20}"
# How long a script waits for the user in the login window or a dialog.
STEAM_LIMIT_USER="${STEAM_LIMIT_USER:-900}"
STEAM_POLL="${STEAM_POLL:-1}"

STEAM_STARTED="$DATA/steam-started"
STEAM_SESSION="$DATA/steam-session"

stamp() { date '+%Y-%m-%d %H:%M:%S'; }

# Seconds since a "2026-12-24 19:53:22" stamp; 0 for an empty one.
stamp_age() {
  local at
  at="$(date -j -f '%Y-%m-%d %H:%M:%S' "$1" +%s 2>/dev/null)" || { echo 0; return 0; }
  echo $(( $(date +%s) - at ))
}

# True if the process runs in our Wine and not in CrossOver's, say. The game may
# sit in a Steam library on another disk; its Wine libraries are still ours.
is_ours() {
  [[ "$(LC_ALL=en_US.UTF-8 ps -ww -o command= -p "$1" 2>/dev/null)" == "$PREFIX"/* ]] || in_prefix "$1" || LC_ALL=en_US.UTF-8 lsof -a -p "$1" -d txt -Fn 2>/dev/null | grep -F "n$ENGINES/" >/dev/null
}

in_prefix() {
  [[ "$(LC_ALL=en_US.UTF-8 lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')" == "$PREFIX"* ]]
}

# Sets STEAM_PID, GAME_PID, LAUNCHER_PID, BEAMMP_PID, SERVER_PID and
# STEAM_WINDOW_PIDS (every process that may own one of Steam's windows).
# ORPHAN_PID is a Steam whose wineserver is gone: it never answers again, but
# its logs still say that it is logged in.
# ps escapes everything beyond ASCII without a UTF-8 locale.
steam_scan() {
  local pid command dir
  dir="$(steam_dir)"
  STEAM_PID="" GAME_PID="" LAUNCHER_PID="" BEAMMP_PID="" SERVER_PID="" STEAM_WINDOW_PIDS="" ORPHAN_PID=""
  while read -r pid command; do
    case "$command" in
      # A second steam.exe that only hands something to the first one.
      *[Ss]"team.exe "*"steam://"*|*[Ss]"team.exe "*-applaunch*|*[Ss]"team.exe "*-shutdown*) ;;
      "$ENGINES"/*wineserver) SERVER_PID="$pid" ;;
      "$dir"/[Ss]team.exe*) STEAM_PID="$pid" ;;
      # After an update Steam starts itself again, and Wine then shows the
      # Windows path. Another Wine app may run a Steam of its own.
      [A-Z]:\\*\\[Ss]team.exe*) if in_prefix "$pid"; then STEAM_PID="$pid"; fi ;;
      *steamwebhelper.exe*--type=*) ;;
      *steamwebhelper.exe*) if in_prefix "$pid"; then STEAM_WINDOW_PIDS+=" $pid"; fi ;;
      *BeamMP-Launcher.exe*) BEAMMP_PID="$pid" ;;
      *BeamNG.*.x64.exe*--type=*) ;;
      *[A-Z]:\\*BeamNG.*.x64.exe*) if is_ours "$pid"; then GAME_PID="$pid"; fi ;;
      *[A-Z]:\\*BeamNG.drive.exe*) if is_ours "$pid"; then LAUNCHER_PID="$pid"; fi ;;
    esac
  # The filter is there for speed: the app asks every few seconds.
  done < <(LC_ALL=en_US.UTF-8 ps -axww -o pid=,command= | LC_ALL=C grep -aE '[Ss]team|BeamNG|BeamMP')
  if [[ -z "$SERVER_PID" ]]; then
    ORPHAN_PID="$STEAM_PID"
    STEAM_PID="" GAME_PID="" LAUNCHER_PID="" BEAMMP_PID="" STEAM_WINDOW_PIDS=""
  fi
  STEAM_WINDOW_PIDS="${STEAM_PID}${STEAM_WINDOW_PIDS}"
}

# A Wine process whose server died keeps spinning on a full core, and neither
# wineserver -k nor SIGTERM reaches it. Steam can be there twice, once under its Mac path and once
# under the Windows one, and a survivor writes gigabytes of errors into the log.
kill_orphans() {
  local pid found=""
  for pid in $(pgrep -f '^[A-Z]:\\|/drive_c/.*[Ss]team\.exe' || true); do
    is_ours "$pid" || continue
    kill -9 "$pid" 2>/dev/null && found=1
  done
  [[ -n "$found" ]] && log stop.orphans "Ended stuck Wine processes" "Hängende Wine-Prozesse beendet"
  return 0
}

# What a crash or a forced quit left behind: processes without a wineserver, and
# the log they filled. BeamMac 0.2.0 could write gigabytes that way.
STEAM_LOG_LIMIT="${STEAM_LOG_LIMIT:-50000000}"

tidy_steam() {
  local file="$DATA/logs/steam.log"
  if lock_held setup || lock_held launch || lock_held stop; then return 0; fi
  steam_scan
  [[ -z "$SERVER_PID" ]] || return 0
  kill_orphans
  if [[ -f "$file" ]] && (( $(stat -f %z "$file") > STEAM_LOG_LIMIT )); then
    : >"$file"
    log steam.log-emptied "Emptied an oversized log" "Zu großes Protokoll geleert"
  fi
}

# The end of one of Steam's logs, from <since> on. Nothing before the first
# start, when there is no log yet.
steam_log() {
  { tail -c 300000 "$(steam_dir)/logs/$1" 2>/dev/null || true; } | tr -d '\r' \
    | awk -v since="$2" 'substr($0, 1, 1) == "[" && substr($0, 2, 19) >= since'
}

# Prints "<phase>|<stamp>|<done>|<total>" of the bootstrapper.
steam_boot_phase() {
  steam_log bootstrap_log.txt "$1" | awk '
    { at = substr($0, 2, 19) }
    /Startup - Steam Client launched/ { phase = "boot"; n = m = "" }
    /Checking for available updates|Downloading update\.\.\./ { if (phase != "download") phase = "check" }
    /Downloading update \(/ {
      phase = "download"
      match($0, /\([0-9,]+ of [0-9,]+/)
      split(substr($0, RSTART + 1, RLENGTH - 1), size, " of ")
      gsub(",", "", size[1]); gsub(",", "", size[2]); n = size[1]; m = size[2]
    }
    /Extracting package|Installing update/ { phase = "install"; n = m = "" }
    /Update complete, launching/ { phase = "restart" }
    /Suppressing Steam update|Verification complete|Nothing to do/ { phase = "booted" }
    /\] Shutdown$/ && phase != "restart" { phase = "shutdown" }
    phase && !/Background update loop/ { last = at }
    END { print phase "|" last "|" n "|" m }'
}

# When the client last started itself, no earlier than <since>.
steam_boot_stamp() {
  steam_log bootstrap_log.txt "$1" | awk '
    /Startup - Steam Client launched/ { at = substr($0, 2, 19) } END { print at }'
}

# Prints "<login state>|<stamp>".
steam_login_state() {
  steam_log steamui_login.txt "$1" | awk '
    /SetLoginState: / { split($0, part, "SetLoginState: "); split(part[2], word, " "); state = word[1]; at = substr($0, 2, 19) }
    END { print state "|" at }'
}

# Prints "<task>|<stamp>|<question>" of the last launch. A question is a dialog
# Steam shows before it goes on; the steps it answers itself have no name.
steam_launch_task() {
  steam_log console_log.txt "$1" | awk -v app="AppID $BEAMNG_APPID," '
    index($0, app) == 0 || !/LaunchApp/ { next }
    { at = substr($0, 2, 19) }
    /changed task to / { split($0, part, "changed task to "); split(part[2], word, " "); task = word[1]; question = "" }
    /waiting for user response to / { split($0, part, "\""); question = part[2] }
    /continues with user response/ { question = "" }
    END { print task "|" at "|" question }'
}

# True if Steam gave up the launch after <since>: it then syncs the cloud as if
# the game had ended. Closing the dialog leaves no other trace.
steam_launch_cancelled() {
  [[ -n "$(steam_log cloud_log.txt "$1" | grep -F "[AppID $BEAMNG_APPID]" | grep -F 'AC Exit')" ]]
}

steam_uploading() {
  [[ "$(steam_log cloud_log.txt "$1" | awk -v app="[AppID $BEAMNG_APPID]" '
    index($0, app) == 0 { next }
    /Starting sync \(up/ { busy = 1 }
    /Upload complete|Upload failed|Successfully synced|AutoCloud failed/ { busy = 0 }
    END { print busy + 0 }')" == 1 ]]
}

# Steam's names for its dialogs change; the app gets ours.
question_id() {
  case "$1" in
    cloudconflict) echo cloud-conflict ;;
    syncfailed) echo cloud-failed ;;
    *) echo other ;;
  esac
}

# Sets STEAM_STATE and its details. LAUNCH_SINCE narrows a launch down to the
# one a script has just asked for.
steam_state() {
  local since boot login task at age limit
  STEAM_PHASE="" STEAM_DONE="" STEAM_TOTAL="" STEAM_TASK="" STEAM_QUESTION="" STEAM_AGE=0 STEAM_WAS=""
  steam_scan
  if [[ -n "$GAME_PID" ]]; then STEAM_STATE=running; return 0; fi
  if lock_held stop; then STEAM_STATE=stopping; return 0; fi

  since="$(cat "$STEAM_STARTED" 2>/dev/null || true)"
  IFS='|' read -r boot at STEAM_DONE STEAM_TOTAL < <(steam_boot_phase "${since:-0}")
  STEAM_PHASE="$boot"
  if [[ -z "$STEAM_PID" ]]; then
    # Between "Update complete" and the next start there is no process.
    if [[ "$boot" == restart ]] && (( $(stamp_age "$at") < STEAM_LIMIT_RESTART )); then
      STEAM_STATE=updating
    else
      STEAM_STATE=off
    fi
    return 0
  fi
  if [[ -n "$LAUNCHER_PID" ]]; then STEAM_STATE=launcher; return 0; fi

  [[ -n "$at" ]] || at="$since"
  since="$(steam_boot_stamp "${since:-0}")"
  login=""
  if [[ -n "$since" ]]; then
    local login_at
    IFS='|' read -r login login_at < <(steam_login_state "$since")
    [[ -n "$login" ]] && at="$login_at"
  fi
  case "$login" in
    "")
      case "$boot" in
        check|download|install|restart) STEAM_STATE=updating ;;
        *) STEAM_STATE=starting ;;
      esac
      case "$boot" in
        download|install) limit="$STEAM_LIMIT_UPDATE" ;;
        # Under Wine the old process sometimes crashes here instead of making
        # way for the updated one.
        restart) limit="$STEAM_LIMIT_RESTART" ;;
        check) limit="$STEAM_LIMIT_CHECK" ;;
        *) limit="$STEAM_LIMIT_START" ;;
      esac
      ;;
    WaitingForCredentials) STEAM_STATE=login; return 0 ;;
    Success)
      STEAM_STATE=ready
      # A launch from before the last start of Steam ended with it.
      if [[ "${LAUNCH_SINCE:-}" > "$since" ]]; then since="$LAUNCH_SINCE"; fi
      IFS='|' read -r task at STEAM_QUESTION < <(steam_launch_task "$since")
      if [[ -z "$task" ]]; then return 0; fi
      STEAM_TASK="$task"
      if [[ -n "$STEAM_QUESTION" ]]; then
        if steam_launch_cancelled "$at"; then STEAM_QUESTION=""; else STEAM_STATE=question; fi
        return 0
      fi
      age="$(stamp_age "$at")"
      case "$task" in
        # Completed means the process is there; the game's own window follows.
        Completed) if (( age < STEAM_LIMIT_LAUNCH )); then STEAM_STATE=launching; fi; return 0 ;;
        Failed*) return 0 ;;
        # A game update takes as long as it takes.
        DownloadingDepots|DownloadingWorkshop) STEAM_STATE=launching; return 0 ;;
        RunningInstallScript|SynchronizingCloud) limit="$STEAM_LIMIT_SCRIPT" ;;
        *) limit="$STEAM_LIMIT_LAUNCH" ;;
      esac
      STEAM_STATE=launching
      ;;
    *) STEAM_STATE=starting; STEAM_PHASE="$login"; limit="$STEAM_LIMIT_START" ;;
  esac
  age="$(stamp_age "$at")"
  if (( age > limit )); then
    STEAM_WAS="$STEAM_STATE" STEAM_AGE="$age" STEAM_STATE=stuck
  fi
}

# Prints the state for people and for the app.
report_state() {
  local text
  case "$STEAM_STATE" in
    off) text="$(localized "Steam is not running" "Steam läuft nicht")" ;;
    updating) text="$(localized "Steam is updating itself" "Steam aktualisiert sich")" ;;
    starting) text="$(localized "Steam is starting" "Steam startet")" ;;
    login) text="$(localized "Steam is waiting for your login" "Steam wartet auf deine Anmeldung")" ;;
    ready) text="$(localized "Steam is ready" "Steam ist bereit")" ;;
    launching) text="$(localized "Steam is preparing BeamNG" "Steam bereitet BeamNG vor")" ;;
    question) text="$(localized "Steam has a question" "Steam hat eine Frage")" ;;
    launcher) text="$(localized "BeamNG's launcher is open" "Der BeamNG-Launcher ist offen")" ;;
    running) text="$(localized "BeamNG is running" "BeamNG läuft")" ;;
    stopping) text="$(localized "Steam is shutting down" "Steam beendet sich")" ;;
    stuck) text="$(localized "Steam is stuck" "Steam hängt")" ;;
  esac
  printf '%s\n' "$text"
  local fields=("phase=$STEAM_PHASE" "windows=$STEAM_WINDOW_PIDS")
  [[ -n "$STEAM_TOTAL" ]] && fields+=("done=$STEAM_DONE" "total=$STEAM_TOTAL")
  [[ -n "$STEAM_TASK" ]] && fields+=("task=$STEAM_TASK")
  [[ -n "$STEAM_QUESTION" ]] && fields+=("question=$(question_id "$STEAM_QUESTION")")
  [[ -n "$STEAM_WAS" ]] && fields+=("was=$STEAM_WAS" "age=$STEAM_AGE")
  engine_outdated && fields+=("engine=outdated")
  [[ -n "$LAUNCHER_PID" ]] && fields+=("launcher=$LAUNCHER_PID")
  [[ -n "$BEAMMP_PID" ]] && fields+=("beammp=$BEAMMP_PID")
  [[ -n "$GAME_PID" ]] && fields+=("game=$GAME_PID")
  emit state "$STEAM_STATE" "$text" "${fields[@]}"
}

# The bootstrapper looks for client updates on every start, and under Wine that
# request can hang for 60 s. steam.cfg turns the check off while the last
# complete one is younger than a week. A fresh install updates itself several
# times in a row, so only a check that found nothing left to do counts.
STEAM_UPDATE_DAYS=7

steam_update_due() {
  local last
  last="$(tr -d '\r' <"$(steam_dir)/logs/bootstrap_log.txt" 2>/dev/null \
    | awk '/\] Nothing to do$/ { last = substr($0, 2, 10) } END { print last }')"
  [[ "$last" < "$(date -v-"$STEAM_UPDATE_DAYS"d '+%Y-%m-%d')" ]]
}

prepare_steam_bootstrap() {
  local cfg; cfg="$(steam_dir)/steam.cfg"
  if [[ "${1:-}" == force ]] || steam_update_due; then
    rm -f "$cfg"
    log steam.checking-updates "Steam checks for updates this time" "Steam sucht diesmal nach Updates"
  else
    printf 'BootStrapperInhibitAll=enable\nBootStrapperForceSelfUpdate=disable\n' >"$cfg"
  fi
}

# Two settings in Steam's localconfig.vdf, written while Steam is not running
# because it rewrites the file when it quits:
# Steam Input off, because it takes PlayStation controllers for itself and hands
# them over through the overlay, which under Wine never reaches the game.
# Launch options "-gfx dx11" or "-gfx d3d12", because BeamNG started without arguments, e.g.
# with Steam's own Play button, opens its launcher and asks for a renderer.
# <launcher> set to 1 takes the option away again so that launcher appears.
configure_steam_app() {
  local launcher="${1:-0}" f
  for f in "$(steam_dir)"/userdata/*/config/localconfig.vdf; do
    [[ -f "$f" ]] || continue
    awk -v app="$BEAMNG_APPID" -v launcher="$launcher" -v gfx="$GFX" '
      function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
      function options(old) {
        gsub(/-gfx +[a-z0-9]+/, "", old); gsub(/  +/, " ", old); old = trim(old)
        return launcher == 1 ? old : trim(old " -gfx " gfx)
      }
      function finish(  value) {
        print t6 "\"UseSteamControllerConfig\"\t\t\"0\""
        value = options(saved)
        if (value != "") print t6 "\"LaunchOptions\"\t\t\"" value "\""
        done = 1
      }
      BEGIN { t4 = "\t\t\t\t"; t5 = t4 "\t"; t6 = t5 "\t" }
      { line = $0; sub(/\r$/, "", line); low = tolower(line) }
      !apps && low == t4 "\"apps\"" { apps = 1; print; next }
      apps == 1 && line == t4 "{" { apps = 2; print; next }
      apps == 2 && !inside && line == t5 "\"" app "\"" { header = 1; print; next }
      header && line == t5 "{" { header = 0; inside = 1; print; next }
      inside && index(line, t6 "\"UseSteamControllerConfig\"") == 1 { next }
      inside && index(line, t6 "\"LaunchOptions\"") == 1 {
        saved = substr(line, length(t6 "\"LaunchOptions\"") + 1)
        sub(/^[ \t]*"/, "", saved); sub(/"$/, "", saved); next
      }
      inside && line == t5 "}" { finish(); inside = 0 }
      # Never played yet: Steam has no block for the game.
      apps == 2 && line == t4 "}" {
        if (!done) { print t5 "\"" app "\""; print t5 "{"; finish(); print t5 "}" }
        apps = 3
      }
      { print }
    ' "$f" >"$f.beammac" && mv "$f.beammac" "$f"
  done
}

# hand_to_steam <arguments>: a second steam.exe gives them to the running client
# and exits within seconds. It hangs for good while that client is starting.
hand_to_steam() {
  local pid
  ( wine_env "$BACKEND"; start_wine "$BACKEND" "$(steam_exe)" "$@" ) >>"$DATA/logs/steam.log" 2>&1 &
  pid=$!
  local start=$SECONDS
  while (( SECONDS - start < ${HANDOFF_LIMIT:-$STEAM_LIMIT_HANDOFF} )); do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.5
  done
  kill -9 "$pid" 2>/dev/null
  # Collects it here, so bash does not print "Killed" into the log.
  wait "$pid" 2>/dev/null
  return 1
}

# start_steam <session>: only when none is running.
start_steam() {
  configure_steam_app "$LAUNCHER"
  prepare_steam_bootstrap "$UPDATE_STEAM"
  UPDATE_STEAM=""
  mkdir -p "$DATA/logs"
  echo "$1" >"$STEAM_SESSION"
  stamp >"$STEAM_STARTED"
  local details="Backend: $BACKEND, Graphics: $GFX, HUD: ${BEAMNG_HUD:-0}, Upscaler: $UPSCALER, Game Pack: $PACK"
  log steam.starting "Starting Steam ($details)" "Starte Steam ($details)" "backend=$BACKEND"
  # Steam runs in Retina mode and would draw at half size without the scale.
  # The extra subshell detaches it, so ending this script leaves it alone.
  ( run_wine "$BACKEND" "$(steam_exe)" -forcedesktopscaling "$SCALE" -silent >"$DATA/logs/steam.log" 2>&1 & )
  local start=$SECONDS
  while (( SECONDS - start < 10 )); do
    steam_scan
    [[ -n "$STEAM_PID" ]] && return 0
    sleep 0.2
  done
  return 0
}
