#!/usr/bin/env bash
# Usage: Tests/Scripts/measure.sh   checks the numbers of bin/measure report
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BEAMMAC_HOME="$(mktemp -d)"
export BEAMMAC_HOME BEAMMAC_LANG=en
trap 'rm -rf "$BEAMMAC_HOME"' EXIT
mkdir -p "$BEAMMAC_HOME/data/measurements"

# 198 frames of 10 ms and two of 60 ms, GPU 4 ms, 2100 ms in all.
awk 'BEGIN {
  print "start_seconds=31"
  for (l = 0; l < 2; l++) {
    line = "metal-HUD: " l * 100 ",3.00,148.31"
    for (i = 0; i < 100; i++) line = line "," (i == 50 ? "60.00" : "10.00") ",4.00"
    print "2026-12-24 20:23:48.231090+0100 game[1:2] " line
    print "2026-12-24 20:23:48.231586+0100 game[1:2] [Logging] " line
  }
}' >"$BEAMMAC_HOME/data/measurements/a-20261224.log"

got="$(/bin/bash "$ROOT/bin/measure" report a | tail -1 | tr -s ' ')"
want="a-20261224 95.2 16.7 16.7 10.0 4.0 2 31 s"
if [[ "$got" == "$want" ]]; then echo "all passed"; else echo "want: $want"; echo "got:  $got"; exit 1; fi
