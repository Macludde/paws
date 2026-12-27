#!/bin/bash
# Build and test a clean simulator. No Apple account or signing credentials required.
set -euo pipefail
cd "$(dirname "$0")/.."
# Keep an idle Mac awake until this script ends.
caffeinate -i -w $$ &
xcodegen generate
work=$(mktemp -d)
mkdir -p build
out="$PWD/build"
rm -rf "$out/Preview.xcresult" "$out/screens"
phone=$(xcrun simctl create 'Paws test' com.apple.CoreSimulator.SimDeviceType.iPhone-17)
cleanup() {
    if [[ -n ${recorder:-} ]]; then
        kill -INT "$recorder" 2>/dev/null || true
        wait "$recorder" || true
    fi
    xcrun simctl delete "$phone" || true
    [[ -z ${large:-} ]] || xcrun simctl delete "$large" || true
    rm -rf "$work"
}
trap cleanup EXIT
xcrun simctl boot "$phone"
args=(-quiet -project Paws.xcodeproj -scheme Paws -configuration Debug -destination "platform=iOS Simulator,id=$phone" -derivedDataPath "$work" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO POSTHOG_PROJECT_TOKEN=phc_simulator)
xcodebuild "${args[@]}" build-for-testing
xcrun simctl bootstatus "$phone" -b
xcrun simctl io "$phone" recordVideo --codec=h264 --force "$out/preview.mp4" &
recorder=$!
result=0
xcodebuild "${args[@]}" -resultBundlePath "$out/Preview.xcresult" -skip-testing:PawsUITests/StoreShots test-without-building || result=$?
xcrun xcresulttool export attachments --path "$out/Preview.xcresult" --output-path "$out/screens"
kill -INT "$recorder" 2>/dev/null || true
wait "$recorder" || true
recorder=
xcrun simctl shutdown "$phone"

# App Store source screens at 1320 x 2868, saved as screens/store-NAME.png.
large=$(xcrun simctl create 'Paws store' com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max)
xcrun simctl boot "$large"
xcrun simctl bootstatus "$large" -b
xcrun simctl status_bar "$large" override --time 9:41 --batteryState discharging --batteryLevel 100 --wifiBars 3 --cellularMode active --cellularBars 4
xcodebuild "${args[@]/id=$phone/id=$large}" -resultBundlePath "$work/Store.xcresult" -only-testing:PawsUITests/StoreShots test-without-building || result=$?
xcrun xcresulttool export attachments --path "$work/Store.xcresult" --output-path "$work/store"
/usr/bin/python3 - "$work/store" "$out/screens" <<'PY'
import json, pathlib, shutil, sys
source, target = map(pathlib.Path, sys.argv[1:])
for test in json.loads((source / 'manifest.json').read_text()):
    for item in test['attachments']:
        name = item['suggestedHumanReadableName'].split('_')[0]
        if name.startswith('store-'):
            shutil.copy(source / item['exportedFileName'], target / (name + '.png'))
PY
exit "$result"
