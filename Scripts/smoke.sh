#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dest=$(mktemp -d "$PWD/build/qa.XXXXXX")
app="$dest/TakeRoom.app"
mkdir -p "$app" build/screens
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
devices=json.load(sys.stdin)["devices"]
phones=[d for key,ds in devices.items() if ".iOS-" in key and int(key.split(".iOS-")[1].split("-")[0])>=26 for d in ds if d["name"].startswith("iPhone")]
print(next((d for d in phones if d["name"] in ["iPhone 17","iPhone 16"]),phones[0])["udid"])')
echo "Testing on $device"
echo "Compiling simulator binary"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$(uname -m)-apple-ios17.0-simulator" \
  -swift-version 5 -whole-module-optimization -parse-as-library -module-name TakeRoom -D SCREEN_CHECK \
  App/*.swift Tests/Preview.swift -o "$app/TakeRoom"
echo "Preparing test bundle"
xcrun swift Scripts/Icon.swift "$app"
cp App/Info.plist "$app/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleSupportedPlatforms:0 iPhoneSimulator" "$app/Info.plist"
codesign --force --sign - "$app"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
id=studio.takeroom.personal.t8c437
# Capture the real launch rather than checking just the settled library.
xcrun simctl status_bar "$device" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
python3 Scripts/launch_check.py "$device" "$id"
for screen in mini board photo player tasks theme voice project palette checklist; do
  SIMCTL_CHILD_TAKEROOM_SCREEN="$screen" xcrun simctl launch "$device" "$id"
  sleep 3
  xcrun simctl io "$device" screenshot "$PWD/build/screens/$screen.png"
  sips -Z 900 "$PWD/build/screens/$screen.png" >/dev/null
  xcrun simctl terminate "$device" "$id"
done
