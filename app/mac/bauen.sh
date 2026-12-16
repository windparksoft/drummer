#!/bin/bash
set -euo pipefail
HIER="$(cd "$(dirname "$0")" && pwd)"
KONF="${1:-Release}"
cd "$HIER"

SIGNIEREN=()
if [ -n "${DRUMMER_SIGNIEREN:-}" ]; then
    TEAM="$(printf '%s' "$DRUMMER_SIGNIEREN" | sed -n 's/^Developer ID Application: .*(\([A-Z0-9]\{10\}\))$/\1/p')"
    if [ -z "$TEAM" ]; then
        echo "bauen.sh: DRUMMER_SIGNIEREN muss so aussehen: Developer ID Application: Name (TEAMID)" >&2
        exit 1
    fi
    SIGNIEREN=(CODE_SIGN_IDENTITY="$DRUMMER_SIGNIEREN" DEVELOPMENT_TEAM="$TEAM"
               OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)
fi

BAUNUMMER=()

MUPDF="$HIER/../../extern/mupdf-1.28.7-source/build/drummer"
if [ ! -f "$MUPDF/libmupdf.a" ] || [ ! -f "$MUPDF/libmupdf-third.a" ]; then
    "$HIER/../../tools/mupdf-holen.sh"
fi

xcodegen generate --quiet --spec project.yml
xcodebuild -project drummer.xcodeproj -scheme drummer -configuration "$KONF" \
    -derivedDataPath "$HIER/build/DerivedData" \
    -destination 'platform=macOS,arch=arm64' \
    build -quiet ${SIGNIEREN[@]+"${SIGNIEREN[@]}"} ${BAUNUMMER[@]+"${BAUNUMMER[@]}"}
rm -rf "$HIER/build/drummer.app"
cp -R "$HIER/build/DerivedData/Build/Products/$KONF/drummer.app" "$HIER/build/"
echo "gebaut: $HIER/build/drummer.app"
