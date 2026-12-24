# shellcheck shell=bash
# Everything the scripts say has an id. The terminal shows the English or
# German text; with BEAMMAC_EVENTS=1 a tab-separated line follows it, so the
# app can phrase the message itself:
#
#   @beammac  <step|status|error>  <id>  text=…  key=value …
#
# Ids and keys are listed in Sources/BeamMac/Model/ScriptMessage.swift. Renaming
# one breaks the app; ScriptRunnerTests compares both sides.

EVENT_TAG="@beammac"

# The first language the user prefers that the scripts speak, else English.
# The app passes its own language in BEAMMAC_LANG.
message_language() {
  local language
  for language in ${BEAMMAC_LANG:-$(defaults read -g AppleLanguages 2>/dev/null | tr -d '(),"')}; do
    case "$language" in
      de*) echo de; return 0 ;;
      en*) echo en; return 0 ;;
    esac
  done
  echo en
}
MESSAGE_LANGUAGE="$(message_language)"

# localized <english> <german>
localized() {
  if [[ "$MESSAGE_LANGUAGE" == de ]]; then printf '%s' "$2"; else printf '%s' "$1"; fi
}

# emit <kind> <id> <text> [key=value ...]
emit() {
  [[ "${BEAMMAC_EVENTS:-0}" == 1 ]] || return 0
  local line="$EVENT_TAG"$'\t'"$1"$'\t'"$2" field
  local text="$3"
  shift 3
  for field in "text=$text" "$@"; do
    line+=$'\t'"${field//[$'\t\r\n']/ }"
  done
  printf '%s\n' "$line"
}

# log <id> <english> <german> [key=value ...]
log() {
  local id="$1" text
  text="$(localized "$2" "$3")"
  shift 3
  printf '\033[1;36m==>\033[0m %s\n' "$text"
  emit status "$id" "$text" "$@"
}

# step <id> <index> <total> <english> <german>
step() {
  local text
  CURRENT_STEP="$1"
  text="$(localized "$4" "$5")"
  printf '\033[1;36m==>\033[0m [%s/%s] %s\n' "$2" "$3" "$text"
  emit step "$1" "$text" "index=$2" "total=$3"
}

# die <id> <english> <german> [key=value ...]
die() {
  local id="$1" text
  text="$(localized "$2" "$3")"
  shift 3
  printf '\033[1;31m%s\033[0m %s\n' "$(localized Error: Fehler:)" "$text" >&2
  emit error "$id" "$text" "$@" >&2
  exit 1
}
