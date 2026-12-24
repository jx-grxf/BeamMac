#!/usr/bin/env bash
# Usage: script/pack_dxmt.sh <DXMT build> <DXMT checkout> <version>
# Packs a DXMT build for a release: <DXMT build> holds x86_64-windows,
# i386-windows and x86_64-unix. The LGPL text has to travel with it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# == 3 ]] || { sed -n '2,4p' "$0"; exit 1; }
build="$1" checkout="$2" version="$3"
for file in "$checkout/LICENSE" "$checkout/COPYING.LIB" "$build/x86_64-unix/winemetal.so" "$build/x86_64-windows/d3d11.dll"; do
  [[ -f "$file" ]] || { echo "missing: $file" >&2; exit 1; }
done
commit="$(git -C "$checkout" rev-parse HEAD)"
out="$ROOT/dist/dxmt"
rm -rf "$out"
mkdir -p "$out/wine"
cp -R "$build/x86_64-windows" "$build/i386-windows" "$build/x86_64-unix" "$out/wine/"
cp "$checkout/LICENSE" "$checkout/COPYING.LIB" "$out/"
echo "$version" >"$out/version"
echo "Source: https://github.com/jx-grxf/dxmt/tree/$commit" >"$out/SOURCE"
archive="$ROOT/dist/dxmt-${commit:0:7}.tar.xz"
tar -C "$ROOT/dist" -cJf "$archive" dxmt
echo "$archive"
shasum -a 256 "$archive" | cut -d' ' -f1
