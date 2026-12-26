#!/usr/bin/env bash
# Usage: script/shots.sh <directory> [--only ready-dark,about-light] [--variant <name>] [--classic]
#   Pictures of every state in light and dark, with sample data.
#   BEAMMAC_SHOTS_LANGUAGE=de takes them in German, --classic in the look of
#   macOS 14 and 15.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
directory="${1:?usage: script/shots.sh <directory>}"
shift
[[ " $* " == *" --classic "* ]] && export BEAMMAC_SDK_VERSION=15.0
# Its own bundle id keeps the settings of an installed BeamMac untouched.
BEAMMAC_CONFIGURATION=debug BEAMMAC_BUNDLE_ID=at.johannesgrof.BeamMac.Shots \
  "$ROOT_DIR/script/build_and_run.sh" build >/dev/null
language="${BEAMMAC_SHOTS_LANGUAGE:-en}"
[[ "$language" == de ]] && locale=de_AT || locale=en_US
exec "$ROOT_DIR/dist/BeamMac.app/Contents/MacOS/BeamMac" --shots "$directory" "$@" \
  -AppleLanguages "($language)" -AppleLocale "$locale"
