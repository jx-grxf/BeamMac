# shellcheck shell=bash
# Downloads with a pinned checksum, a list of sources and resume.
# Needs lib/messages.sh.

DOWNLOAD_ATTEMPTS=3
DOWNLOAD_RETRY_DELAY=2

# Why the last try_fetch failed, for fetch_failed.
FETCH_REASON=""
FETCH_FILE=""
FETCH_HOST=""
FETCH_STATUS=""

url_host() { local rest="${1#*://}"; echo "${rest%%/*}"; }

# file_matches <file> <sha256|exe>
# "exe" is for Valve's installer, which changes without notice and comes
# without a published checksum: it only has to be a Windows program.
file_matches() {
  [[ -f "$1" ]] || return 1
  case "$2" in
    exe) [[ "$(head -c 2 "$1")" == MZ ]] ;;
    *) [[ "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$2" ]] ;;
  esac
}

# download_once <url> <part>; continues a partial file. Sets FETCH_REASON.
download_once() {
  local code status=0
  code="$(curl -fL# -C - --connect-timeout 20 --speed-limit 1000 --speed-time 60 \
    -o "$2" -w '%{http_code}' "$1")" || status=$?
  FETCH_STATUS="$code"
  [[ "$status" == 0 ]] && return 0
  # The status code comes first: over HTTP/2 curl reports a 404 as error 56.
  case "$code" in
    404|410) FETCH_REASON=not-found; return 1 ;;
    416) FETCH_REASON=resume; return 1 ;;
    4??|5??) FETCH_REASON=http; return 1 ;;
  esac
  case "$status" in
    33) FETCH_REASON=resume ;;
    23) FETCH_REASON="write" ;;
    5|6|7|35|60) FETCH_REASON=connection ;;
    28) if [[ "$code" == 000 ]]; then FETCH_REASON=connection; else FETCH_REASON=interrupted; fi ;;
    *) FETCH_REASON=interrupted ;;
  esac
  return 1
}

# download_from <url> <sha256|exe> <dest>
download_from() {
  local url="$1" check="$2" part="$3.part" attempt resumed
  # Without a checksum there is no telling whether two halves belong together.
  [[ "$check" == exe ]] && rm -f "$part"
  for (( attempt = 1; attempt <= DOWNLOAD_ATTEMPTS; attempt++ )); do
    if [[ -s "$part" ]]; then
      # A run that was stopped right after the last byte left a complete file.
      file_matches "$part" "$check" && { mv "$part" "$3"; return; }
      resumed=1
      log download.resume "Resuming $FETCH_FILE" "Setze $FETCH_FILE fort" "file=$FETCH_FILE" "host=$FETCH_HOST"
    else
      resumed=""
      log download.start "Downloading $FETCH_FILE" "Lade $FETCH_FILE" "file=$FETCH_FILE" "host=$FETCH_HOST"
    fi
    if download_once "$url" "$part"; then
      file_matches "$part" "$check" && { mv "$part" "$3"; return; }
      rm -f "$part"
      FETCH_REASON=checksum
      # The old half may be to blame; a complete download with the wrong
      # checksum stays wrong.
      [[ -n "$resumed" ]] && continue
      return 1
    fi
    case "$FETCH_REASON" in
      resume) rm -f "$part" ;;
      interrupted|http) (( attempt < DOWNLOAD_ATTEMPTS )) && sleep "$DOWNLOAD_RETRY_DELAY" ;;
      *) return 1 ;;
    esac
  done
  return 1
}

# try_fetch <sha256|exe> <dest> <url>...
# Tries the sources in order. On failure FETCH_REASON says why.
try_fetch() {
  local check="$1" dest="$2" url reason="" host="" status=""
  shift 2
  file_matches "$dest" "$check" && return 0
  FETCH_FILE="$(basename "$1")"
  FETCH_HOST="$(url_host "$1")"
  FETCH_STATUS=""
  if ! mkdir -p "$(dirname "$dest")"; then
    FETCH_REASON="write"
    return 1
  fi
  for url in "$@"; do
    FETCH_FILE="$(basename "$url")"
    FETCH_HOST="$(url_host "$url")"
    download_from "$url" "$check" "$dest" && return 0
    # A missing file says less than a lost connection, which a retry can fix.
    if [[ -z "$reason" || "$FETCH_REASON" != not-found ]]; then
      reason="$FETCH_REASON" host="$FETCH_HOST" status="$FETCH_STATUS"
    fi
  done
  FETCH_REASON="$reason" FETCH_HOST="$host" FETCH_STATUS="$status"
  return 1
}

# True if the source itself is the problem, so another version is worth a try.
# A lost connection or a full disk would only fail again, and the half that is
# already there is worth more than a different file.
source_gone() {
  case "$FETCH_REASON" in
    not-found|http|checksum) return 0 ;;
    *) return 1 ;;
  esac
}

# Ends the script with the reason of the last try_fetch.
fetch_failed() {
  local file="$FETCH_FILE" host="$FETCH_HOST" status="$FETCH_STATUS"
  local fields=("file=$file" "host=$host" "status=$status")
  case "$FETCH_REASON" in
    not-found)
      die download.not-found \
        "$file is no longer available on $host. Check for a newer BeamMac version." \
        "$file gibt es auf $host nicht mehr. Schau nach einer neueren BeamMac-Version." "${fields[@]}" ;;
    http)
      die download.http \
        "$host answered with error $status for $file. Try again in a few minutes." \
        "$host hat für $file den Fehler $status gemeldet. Versuch es in ein paar Minuten noch einmal." "${fields[@]}" ;;
    connection)
      die download.connection \
        "No connection to $host. Check your internet connection, VPN or firewall, then try again." \
        "Keine Verbindung zu $host. Prüf Internet, VPN und Firewall und versuch es noch einmal." "${fields[@]}" ;;
    checksum)
      die download.checksum \
        "$file arrived damaged or was changed: the checksum does not match. The file was deleted, try again." \
        "$file kam beschädigt oder verändert an, die Prüfsumme passt nicht. Die Datei ist gelöscht, versuch es noch einmal." "${fields[@]}" ;;
    write)
      die download.write \
        "$file could not be saved. Check free space and write access for $BEAMMAC_HOME." \
        "$file konnte nicht gespeichert werden. Prüf freien Platz und Schreibrechte für $BEAMMAC_HOME." \
        "${fields[@]}" "path=$BEAMMAC_HOME" ;;
    *)
      die download.interrupted \
        "The download of $file was interrupted. Try again, it continues where it stopped." \
        "Der Download von $file ist abgebrochen. Versuch es noch einmal, er geht dort weiter." "${fields[@]}" ;;
  esac
}

# fetch <sha256|exe> <dest> <url>...
fetch() { try_fetch "$@" || fetch_failed; }
