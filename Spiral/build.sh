#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-Spiral.app}"
mac="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$mac" "$res"
cp -f Info.plist "$app/Contents/"
cp -f TerribleCrow.svg Jewel.json DiscArt.json Dreamcast.txt COPYING CDDL.Schily.txt cdrtools.rb "$res/"
# GitHub ZIPs and browser uploads may omit executable permission bits.
install -m 755 bin/cdrecord bin/readcd "$mac/"
swiftc -module-cache-path "$PWD/cache" -O -target arm64-apple-macos27.0 -import-objc-header Archive.h -larchive bin/libedc_ecc.a Language.swift Archive.swift Convert.swift Image.swift Engine.swift Swirl.swift Tray.swift Mount.swift DiscPage.swift Jewel.swift Covers.swift Classic.swift Spiral.swift -o "$mac/Spiral"
cat Swirl.swift Icon.swift | swift -module-cache-path "$PWD/cache" -
cp -f Spiral.icns "$res/"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
