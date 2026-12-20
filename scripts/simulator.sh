#!/bin/bash
# Build and test a clean simulator. No Apple account or signing credentials required.
set -euo pipefail
cd "$(dirname "$0")/.."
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
xcodebuild "${args[@]}" -resultBundlePath "$out/Preview.xcresult" test-without-building || result=$?
xcrun xcresulttool export attachments --path "$out/Preview.xcresult" --output-path "$out/screens"
exit "$result"
