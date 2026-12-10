#!/bin/bash
set -euo pipefail
HIER="$(cd "$(dirname "$0")" && pwd)"
KONF="${1:-Release}"
cd "$HIER"

xcodegen generate --quiet --spec project.yml
xcodebuild -project drummer.xcodeproj -scheme drummer -configuration "$KONF" \
    -derivedDataPath "$HIER/build/DerivedData" \
    -destination 'platform=macOS,arch=arm64' \
    build -quiet
rm -rf "$HIER/build/drummer.app"
cp -R "$HIER/build/DerivedData/Build/Products/$KONF/drummer.app" "$HIER/build/"
echo "gebaut: $HIER/build/drummer.app"
