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

# <library> <licence text> ...: every library needs a line here.
TEXTS="
libMoltenVK.dylib MoltenVK SPIRV-Cross SPIRV-Tools glslang cereal
libSDL2-2.0.0.dylib sdl2-compat
libSDL3.0.dylib SDL
libbrotlicommon.1.dylib brotli
libbrotlidec.1.dylib brotli
libbrotlienc.1.dylib brotli
libbz2.1.0.dylib bzip2
libffi.8.dylib libffi
libfreetype.6.dylib FreeType
libgmp.10.dylib LGPL-3.0 GPL-3.0
libgnutls.30.dylib LGPL-2.1
libhogweed.6.dylib LGPL-3.0 GPL-3.0
libiconv.2.dylib LGPL-2.1
libidn2.0.dylib LGPL-3.0 GPL-3.0
libinotify.0.dylib libinotify
libintl.8.dylib LGPL-2.1
libnettle.8.dylib LGPL-3.0 GPL-3.0
libp11-kit.0.dylib p11-kit
libpng16.16.dylib libpng
libtasn1.6.dylib LGPL-2.1
libunistring.5.dylib LGPL-3.0 GPL-3.0
libvulkan.1.dylib Vulkan-Loader
libz.1.dylib zlib
libzstd.1.dylib zstd
"
GITHUB=https://raw.githubusercontent.com
SPDX=$GITHUB/spdx/license-list-data/main/text
while read -r text url; do
  curl -fsSL --retry 3 -o "$OUT/licenses/$text.txt" "$url"
done <<URLS
FreeType $GITHUB/freetype/freetype/master/docs/FTL.TXT
GPL-3.0 $SPDX/GPL-3.0-or-later.txt
LGPL-2.1 $SPDX/LGPL-2.1-or-later.txt
LGPL-3.0 $SPDX/LGPL-3.0-or-later.txt
MoltenVK $GITHUB/KhronosGroup/MoltenVK/main/LICENSE
SDL $GITHUB/libsdl-org/SDL/main/LICENSE.txt
SPIRV-Cross $GITHUB/KhronosGroup/SPIRV-Cross/main/LICENSE
SPIRV-Tools $GITHUB/KhronosGroup/SPIRV-Tools/main/LICENSE
Vulkan-Loader $GITHUB/KhronosGroup/Vulkan-Loader/main/LICENSE.txt
brotli $GITHUB/google/brotli/master/LICENSE
bzip2 $SPDX/bzip2-1.0.6.txt
cereal $GITHUB/USCiLab/cereal/master/LICENSE
glslang $GITHUB/KhronosGroup/glslang/main/LICENSE.txt
libffi $GITHUB/libffi/libffi/master/LICENSE
libinotify $GITHUB/libinotify-kqueue/libinotify-kqueue/master/LICENSE
libpng $GITHUB/pnggroup/libpng/libpng16/LICENSE
p11-kit $GITHUB/p11-glue/p11-kit/master/COPYING
sdl2-compat $GITHUB/libsdl-org/sdl2-compat/main/LICENSE.txt
zlib $GITHUB/madler/zlib/master/LICENSE
zstd $GITHUB/facebook/zstd/dev/LICENSE
URLS

for file in "$OUT"/*.dylib; do
  name="$(basename "$file")"
  texts="$(sed -n "s/^$name //p" <<<"$TEXTS")"
  [[ -n "$texts" ]] || { echo "no licence known for $name" >&2; exit 1; }
  for text in $texts; do
    [[ -s "$OUT/licenses/$text.txt" ]] || { echo "no licence text $text for $name" >&2; exit 1; }
  done
  # Library names alone do not show what was linked into them.
  if otool -L "$file" | tail -n +2 | grep -iE 'gstreamer|/libgst|d3dmetal|steam|sikarugir' >&2; then
    echo "$name needs something that may not be passed on" >&2; exit 1
  fi
done

{
  cat <<'NOTICE'
Libraries for the Wine engine of BeamMac (https://github.com/jx-grxf/BeamMac),
unmodified as shipped by Sikarugir (https://github.com/Sikarugir-App/Wrapper),
mostly built with MacPorts. Each file and its licence texts in this folder:

NOTICE
  sed '/^$/d; s/ /: /' <<<"$TEXTS"
  cat <<'NOTICE'

Source code of the libraries under the LGPL:

GMP 6.3.0           https://ftpmirror.gnu.org/gnu/gmp/gmp-6.3.0.tar.xz
GnuTLS 3.8.13       https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.13.tar.xz
libiconv 1.18       https://ftpmirror.gnu.org/gnu/libiconv/libiconv-1.18.tar.gz
libidn2 2.3.8       https://ftpmirror.gnu.org/gnu/libidn/libidn2-2.3.8.tar.gz
libintl 1.0         https://ftpmirror.gnu.org/gnu/gettext/gettext-1.0.tar.xz
libtasn1 4.21.0     https://ftpmirror.gnu.org/gnu/libtasn1/libtasn1-4.21.0.tar.gz
libunistring 1.4.2  https://ftpmirror.gnu.org/gnu/libunistring/libunistring-1.4.2.tar.xz
Nettle 3.10.2       https://ftpmirror.gnu.org/gnu/nettle/nettle-3.10.2.tar.gz

Build instructions and patches: https://github.com/macports/macports-ports
The libraries are separate files and can be replaced with builds of your own.
NOTICE
} >"$OUT/licenses/NOTICE.txt"

# Count up for new contents: the CDN and old installs keep the old file.
VERSION=1
archive="$ROOT/dist/wine-libraries-$VERSION.tar.xz"
tar -C "$ROOT/dist" -cJf "$archive" wine-libraries
sha="$(shasum -a 256 "$archive" | cut -d' ' -f1)"
echo "$archive ($(du -h "$archive" | cut -f1 | tr -d ' '))"
echo
echo "After uploading it, this is its line for LIBRARY_SOURCES in lib/common.sh:"
echo "  \"libraries-$VERSION $sha \$MIRROR/wine-libraries-$VERSION.tar.xz\""
