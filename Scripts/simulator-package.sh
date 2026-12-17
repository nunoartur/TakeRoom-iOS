#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
work=$(mktemp -d "$PWD/build/simulator.XXXXXX")
app="$work/TakeRoom.app"
mkdir -p "$app"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
# The interactive app uses the normal launch path with no screenshot fixtures.
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target arm64-apple-ios17.0-simulator \
  -swift-version 5 -parse-as-library -module-name TakeRoom -whole-module-optimization -Osize \
  App/*.swift -o "$app/TakeRoom"
xcrun swift Scripts/Icon.swift "$app"
cp App/Info.plist "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleSupportedPlatforms:0 iPhoneSimulator' "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :DTPlatformName string iphonesimulator' "$app/Info.plist"
codesign --force --sign - "$app"
xcrun vtool -show-build "$app/TakeRoom" | grep IOSSIMULATOR
(cd "$work" && zip -qr TakeRoom-Simulator.zip TakeRoom.app)
cp "$work/TakeRoom-Simulator.zip" build/
shasum -a 256 build/TakeRoom-Simulator.zip
