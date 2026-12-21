#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/build}"
mkdir -p "$build"
# Assemble outside synced folders so Finder metadata does not invalidate signing.
build="$(cd "$build" && pwd)"
staging="$(mktemp -d "${TMPDIR:-/tmp}/Frostlet.XXXXXXXX")"
app="$staging/Frostlet.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Info.plist "$contents/"
cp Frostlet.icns ghost.png sign.png winter.jpg "$contents/Resources/"
export COPYFILE_DISABLE=1
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$build/cache" \
      -target "$arch-apple-macosx13.0" main.swift Desktop.swift Weather.swift -o "$build/Frostlet-$arch"
done
xcrun lipo -create "$build/Frostlet-arm64" "$build/Frostlet-x86_64" -output "$contents/MacOS/Frostlet"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict --verbose=2 "$app"
cd "$staging"
/usr/bin/zip -q -X -r Frostlet.zip Frostlet.app -x '*/.DS_Store'
cp Frostlet.zip "$build/"
/usr/bin/ditto --noextattr "$app" "$build/Frostlet.app"
echo "$build/Frostlet.app"
