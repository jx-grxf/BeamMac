#!/usr/bin/env bash
# Usage: Tests/Scripts/download.sh   checks lib/download.sh against a local server
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
BEAMMAC_HOME="$WORK/home"
export BEAMMAC_LANG=en BEAMMAC_EVENTS=1
source "$HERE/../../lib/messages.sh"
source "$HERE/../../lib/download.sh"
DOWNLOAD_RETRY_DELAY=0

{ printf MZ; head -c 300000 /dev/urandom; } >"$WORK/payload.exe"
SHA="$(shasum -a 256 "$WORK/payload.exe" | cut -d' ' -f1)"
python3 -I "$HERE/server.py" "$WORK/payload.exe" >"$WORK/port" &
SERVER=$!
trap 'kill "$SERVER" 2>/dev/null; rm -rf "$WORK"' EXIT
for _ in $(seq 50); do [[ -s "$WORK/port" ]] && break; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$WORK/port")"

failures=0
number=0
# check <name> <condition...>
check() {
  local name="$1"
  shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; failures=$((failures + 1)); fi
}
fresh() { number=$((number + 1)); DEST="$WORK/$number/file.exe"; mkdir -p "$WORK/$number"; }
hits() { curl -s "$URL/hits/$1"; }
# run <sha> <url>...: like the scripts do, output kept in $WORK/out
run() { (fetch "$1" "$DEST" "${@:2}") >"$WORK/out" 2>&1; }
says() { grep -q "^$EVENT_TAG"$'\t'"error"$'\t'"$1"$'\t' "$WORK/out"; }
intact() { cmp -s "$DEST" "$WORK/payload.exe" && [[ ! -e "$DEST.part" ]]; }
fails_with() { local id="$1"; shift; ! run "$@" && says "$id" && [[ ! -e "$DEST" ]]; }

fresh
check "downloads and verifies" run "$SHA" "$URL/file"
check "  file is complete" intact
before="$(hits file)"
check "a verified file is not loaded again" run "$SHA" "$URL/file"
check "  no request" test "$(hits file)" == "$before"

echo damaged >"$DEST"
check "a damaged file is replaced" run "$SHA" "$URL/file"
check "  file is complete" intact

fresh
check "404 names the missing file" fails_with download.not-found "$SHA" "$URL/gone/Template.tar.xz"
check "  with file, host and status" grep -q $'file=Template.tar.xz\thost=127.0.0.1:[0-9]*\tstatus=404' "$WORK/out"
check "404 is not retried" test "$(hits gone)" == 1
check "falls back to the next source" run "$SHA" "$URL/gone" "$URL/wrong" "$URL/file"
check "  file is complete" intact

fresh
check "503 is an HTTP error" fails_with download.http "$SHA" "$URL/broken"
check "  after three attempts" test "$(hits broken)" == 3

fresh
check "wrong checksum is refused" fails_with download.checksum "$SHA" "$URL/wrong"
check "  and deleted" test ! -e "$DEST.part"

fresh
check "a cut connection is resumed" run "$SHA" "$URL/cut"
check "  file is complete" intact
check "  says so" grep -q $'\tdownload.resume\t' "$WORK/out"

fresh
check "a dead line is reported" fails_with download.interrupted "$SHA" "$URL/cutalways"
check "  the half stays for the next run" test -s "$DEST.part"
check "  and the next run finishes it" run "$SHA" "$URL/file"
check "  file is complete" intact

fresh
head -c 1000 "$WORK/payload.exe" >"$DEST.part"
check "a server without resume starts over" run "$SHA" "$URL/norange"
check "  file is complete" intact

fresh
head -c 1000 /dev/zero >"$DEST.part"
check "a half that does not fit is dropped" run "$SHA" "$URL/file"
check "  file is complete" intact

fresh
cp "$WORK/payload.exe" "$DEST.part"
check "a complete .part is used without a request" run "$SHA" "$URL/gone"
check "  file is complete" intact

fresh
{ cat "$WORK/payload.exe"; echo more; } >"$DEST.part"
check "a .part that is too long starts over" run "$SHA" "$URL/file"
check "  file is complete" intact

fresh
check "an unreachable server is replaced by the next one" run "$SHA" "http://127.0.0.1:1/file" "$URL/file"
check "  file is complete" intact

fresh
check "the next server finishes the half of the first" run "$SHA" "$URL/cutalways" "$URL/file"
check "  file is complete" intact

fresh
check "no server is a connection error" fails_with download.connection "$SHA" "http://127.0.0.1:1/file"
check "a lost connection outweighs a 404" fails_with download.connection "$SHA" "http://127.0.0.1:1/file" "$URL/gone"

fresh
check "an installer without checksum has to be a program" fails_with download.checksum exe "$URL/page"
check "  and is accepted if it is one" run exe "$URL/file"

fresh
chmod 500 "$WORK/$number"
check "a folder without write access is named" fails_with download.write "$SHA" "$URL/file"
chmod 700 "$WORK/$number"

BEAMMAC_LANG=de
check "German system" test "$(message_language)" == de
BEAMMAC_LANG="fr-FR en-US de-DE"
check "first supported language wins" test "$(message_language)" == en
BEAMMAC_LANG="fr-FR it-IT"
check "English otherwise" test "$(message_language)" == en

echo
if (( failures > 0 )); then echo "$failures failed"; exit 1; fi
echo "all passed"
