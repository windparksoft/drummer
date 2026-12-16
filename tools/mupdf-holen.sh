#!/bin/bash
set -euo pipefail

VERSION=1.28.7
SHA256=4052527c5064dc15033f8c2d842665afd409be520c9f52945ef703e5dec9d3ea
URL="https://casper.mupdf.com/downloads/archive/mupdf-$VERSION-source.tar.gz"

HIER="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$HIER")"
EXTERN="$ROOT/extern"
QUELLE="$EXTERN/mupdf-$VERSION-source"
TAR="$EXTERN/mupdf-$VERSION-source.tar.gz"

mkdir -p "$EXTERN"

if [ ! -f "$TAR" ]; then
    echo "hole MuPDF $VERSION"
    curl -fsSL -o "$TAR.teil" "$URL"
    mv "$TAR.teil" "$TAR"
fi
IST="$(shasum -a 256 "$TAR" | cut -d' ' -f1)"
if [ "$IST" != "$SHA256" ]; then
    echo "MuPDF-Archiv passt nicht zur Prüfsumme:" >&2
    echo "  erwartet $SHA256" >&2
    echo "  bekommen $IST" >&2
    exit 1
fi

if [ ! -d "$QUELLE" ]; then
    tar xzf "$TAR" -C "$EXTERN"
fi

SCHALTER=(
    build=release
    OUT=build/drummer
    mujs=no html=no xps=no svg=no extract=no brotli=no
    tofu=yes tofu_cjk=yes
    HAVE_X11=no HAVE_GLUT=no HAVE_CURL=no HAVE_LIBCRYPTO=no
    XCFLAGS="-mmacosx-version-min=14.0 -arch arm64 -DFZ_ENABLE_CBZ=0 \
        -DFZ_ENABLE_IMG=0 -DFZ_ENABLE_OCR_OUTPUT=0 -DFZ_ENABLE_ODT_OUTPUT=0"
    XLDFLAGS="-mmacosx-version-min=14.0 -arch arm64"
)

cd "$QUELLE"
make "${SCHALTER[@]}" -j"$(sysctl -n hw.ncpu 2>/dev/null || echo 8)" libs tools \
     > "$EXTERN/mupdf-make.log" 2>&1 \
    || { tail -30 "$EXTERN/mupdf-make.log" >&2; exit 1; }

AUS="$QUELLE/build/drummer"
echo "gebaut: $AUS/libmupdf.a ($(lipo -archs "$AUS/libmupdf.a")), $(du -sh "$AUS/libmupdf.a" "$AUS/libmupdf-third.a" | awk '{print $1}' | paste -sd+ -)"
echo "mutool: $AUS/mutool"
