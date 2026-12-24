#!/usr/bin/env bash
# Usage: script/pack_libraries.sh [frameworks folder]
# Packs the free libraries the Wine engine loads into dist/, for a release of
# our own: Sikarugir deletes its templates after a few weeks. Leaves out what
# may not be passed on (D3DMetal, Sikarugir's SDK) and GStreamer, whose plugins
# come under many licences and which BeamNG does not need.
# Uploading is a separate, deliberate step; the script prints what to do.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="${1:-$HOME/Library/Application Support/BeamMac/engines/frameworks}"
[[ -f "$SOURCE/libgnutls.30.dylib" ]] || { echo "no engine libraries in $SOURCE" >&2; exit 1; }

OUT="$ROOT/dist/wine-libraries"
rm -rf "$OUT"
mkdir -p "$OUT/licenses"

# What the engine links or opens by name, plus everything those need in turn.
# SDL2 is a thin layer that opens SDL3 by name.
queue=(libinotify.0.dylib libintl.8.dylib libgnutls.30.dylib libfreetype.6.dylib
  libvulkan.1.dylib libMoltenVK.dylib libSDL2-2.0.0.dylib libSDL3.0.dylib)
while (( ${#queue[@]} )); do
  name="${queue[0]}"
  queue=(${queue[@]+"${queue[@]:1}"})
  [[ -e "$OUT/$name" || ! -e "$SOURCE/$name" ]] && continue
  cp -L "$SOURCE/$name" "$OUT/$name"
  while read -r need; do queue+=("$need"); done < <(otool -L "$OUT/$name" | sed -n 's/^[[:space:]]*@rpath\/\([^ ]*\.dylib\) .*/\1/p')
done

# <library> <licence as SPDX> <project>, from the projects' own licence files.
cat >"$OUT/licenses/NOTICE.txt" <<'NOTICE'
Libraries for the Wine engine of BeamMac, unmodified as built by Sikarugir
(https://github.com/Sikarugir-App/Wrapper) from MacPorts.

brotli        MIT                                https://github.com/google/brotli
bzip2         bzip2-1.0.6                        https://sourceware.org/bzip2/
FreeType      FTL                                https://freetype.org
GMP           LGPL-3.0-or-later                  https://gmplib.org
GnuTLS        LGPL-2.1-or-later                  https://gnutls.org
libffi        MIT                                https://github.com/libffi/libffi
libiconv      LGPL-2.1-or-later                  https://www.gnu.org/software/libiconv/
libidn2       LGPL-3.0-or-later                  https://gitlab.com/libidn/libidn2
libinotify    MIT                                https://github.com/libinotify-kqueue/libinotify-kqueue
libintl       LGPL-2.1-or-later                  https://www.gnu.org/software/gettext/
libpng        libpng-2.0                         http://www.libpng.org
libtasn1      LGPL-2.1-or-later                  https://www.gnu.org/software/libtasn1/
libunistring  LGPL-3.0-or-later                  https://www.gnu.org/software/libunistring/
MoltenVK      Apache-2.0                         https://github.com/KhronosGroup/MoltenVK
Nettle        LGPL-3.0-or-later                  https://www.lysator.liu.se/~nisse/nettle/
p11-kit       BSD-3-Clause                       https://p11-glue.github.io/p11-glue/p11-kit.html
SDL           Zlib                               https://libsdl.org
Vulkan-Loader Apache-2.0                         https://github.com/KhronosGroup/Vulkan-Loader
zlib          Zlib                               https://zlib.net
Zstandard     BSD-3-Clause                       https://facebook.github.io/zstd/

Source code of the LGPL libraries: https://github.com/macports/macports-ports
names the exact archives; ask at https://github.com/jx-grxf/BeamMac/issues if
one is no longer available.
NOTICE
for licence in LGPL-2.1-or-later LGPL-3.0-or-later GPL-3.0-or-later Apache-2.0 FTL MIT Zlib BSD-3-Clause libpng-2.0 bzip2-1.0.6; do
  curl -fsSL --retry 3 -o "$OUT/licenses/$licence.txt" \
    "https://raw.githubusercontent.com/spdx/license-list-data/main/text/$licence.txt"
done

archive="$ROOT/dist/wine-libraries.tar.xz"
tar -C "$ROOT/dist" -cJf "$archive" wine-libraries
sha="$(shasum -a 256 "$archive" | cut -d' ' -f1)"
echo "$archive ($(du -h "$archive" | cut -f1 | tr -d ' '))"
echo
echo "Before uploading: compare the libraries with NOTICE.txt. After uploading it to a"
echo "release, add this line at the top of LIBRARY_SOURCES in lib/common.sh:"
echo "  \"<tag> $sha https://github.com/jx-grxf/BeamMac/releases/download/<tag>/wine-libraries.tar.xz\""
