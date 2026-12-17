#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
mkdir -p build
work=$(mktemp -d "$PWD/build/run.XXXXXX")
app="$work/Payload/TakeRoom.app"
mkdir -p "$app"
xcrun swiftc -swift-version 5 App/Model.swift Tests/main.swift -o "$work/tests"
"$work/tests"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target arm64-apple-ios17.0 \
  -swift-version 5 -parse-as-library -module-name TakeRoom -whole-module-optimization -Osize \
  App/*.swift -o "$app/TakeRoom"
xcrun swift Scripts/Icon.swift "$app"
plutil -convert binary1 -o "$app/Info.plist" App/Info.plist
plutil -lint "$app/Info.plist"
test -x "$app/TakeRoom"
xcrun lipo "$app/TakeRoom" -verify_arch arm64
(cd "$work" && zip -q -r TakeRoom.ipa Payload)
unzip -tq "$work/TakeRoom.ipa"
if unzip -Z1 "$work/TakeRoom.ipa" | grep -Ei '\.(mp3|wav|m4a|flac|aiff?|caf|ogg|aac|jpg|jpeg)$'; then
  echo 'Unexpected media in bundle' >&2
  exit 1
fi
cp "$work/TakeRoom.ipa" build/TakeRoom.ipa
shasum -a 256 build/TakeRoom.ipa
