#!/bin/bash
# Builds build/TukTuk.app and build/TukTuk.zip for Apple silicon and Intel Macs.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build
app=build/TukTuk.app/Contents
mkdir -p "$app/MacOS" "$app/Resources" build/TukTuk.iconset

for arch in arm64 x86_64; do
    swiftc -Osize -wmo -swift-version 5 -target "$arch-apple-macos13.0" \
        main.swift Detector.swift Microphone.swift Gesture.swift Actions.swift CalibrationWindow.swift \
        -o "build/$arch"
done
lipo -create build/arm64 build/x86_64 -output "$app/MacOS/TukTuk"
strip -x "$app/MacOS/TukTuk"

swiftc icon.swift -o build/icon
build/icon build/TukTuk.iconset
iconutil -c icns build/TukTuk.iconset -o "$app/Resources/TukTuk.icns"
cp Info.plist "$app/"

xattr -cr build/TukTuk.app                       # Finder metadata breaks signing
codesign --force --sign - build/TukTuk.app      # anonymous signature
ditto -c -k --norsrc --noextattr --keepParent build/TukTuk.app build/TukTuk.zip
rm -r build/arm64 build/x86_64 build/icon build/TukTuk.iconset
du -sh build/TukTuk.app build/TukTuk.zip
