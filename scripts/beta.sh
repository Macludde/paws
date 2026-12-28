#!/bin/bash
# Signed Release archive with local checks. `upload` also sends it to App Store Connect.
# Never invites testers or submits for review.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "error: $*" >&2; exit 1; }
mode=${1:-}
[[ $mode == archive || $mode == upload ]] || fail 'Usage: scripts/beta.sh archive|upload'
# Uploads need a new, higher number each time, so default to the UTC time.
[[ $mode == upload ]] && export BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
[[ ${TEAM_ID:-} =~ ^[A-Z0-9]{10}$ ]] || fail 'Set TEAM_ID to your Apple Developer team.'
[[ ${BUNDLE_ID:-} =~ ^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+$ && $BUNDLE_ID != org.example.paws ]] ||
    fail 'Set BUNDLE_ID to your registered App ID.'
[[ ${BUILD_NUMBER:-} =~ ^[1-9][0-9]*$ ]] || fail 'Set BUILD_NUMBER to a new positive build number.'

xcodegen generate
mkdir -p .validation
archive="$PWD/.validation/Paws.xcarchive"
rm -rf "$archive"
derived=$(mktemp -d)
trap 'rm -rf "$derived"' EXIT
xcodebuild -quiet -project Paws.xcodeproj -scheme Paws -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$derived" -archivePath "$archive" \
    -allowProvisioningUpdates PAWS_BUNDLE_ID="$BUNDLE_ID" DEVELOPMENT_TEAM="$TEAM_ID" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive

/usr/bin/python3 - "$archive/Products/Applications/Paws.app" <<'PY'
import os, pathlib, plistlib, subprocess, sys
app = pathlib.Path(sys.argv[1])
base, team, number = (os.environ[k] for k in ('BUNDLE_ID', 'TEAM_ID', 'BUILD_NUMBER'))

def check(ok, message):
    if not ok:
        sys.exit('error: ' + message)

subprocess.run(['codesign', '--verify', '--deep', '--strict', app], check=True)
seen = set()
for bundle in [app, *app.glob('PlugIns/*.appex'), *app.glob('Extensions/*.appex')]:
    info = plistlib.loads((bundle / 'Info.plist').read_bytes())
    name = info['CFBundleIdentifier']
    seen.add(name)
    check(info['CFBundleVersion'] == number, name + ' has the wrong build number')
    check(info.get('CFBundleDisplayName'), name + ' lacks a display name')
    check(info.get('UIDeviceFamily') == [1], name + ' is not iPhone only')
    rights = plistlib.loads(subprocess.check_output(
        ['codesign', '-d', '--entitlements', '-', '--xml', bundle], stderr=subprocess.DEVNULL))
    check(rights.get('com.apple.developer.team-identifier') == team, name + ' has the wrong team')
    check(rights.get('com.apple.developer.family-controls') is True, name + ' lacks Family Controls')
    groups = [] if name.endswith('.suggestions') else ['group.' + base]
    check(rights.get('com.apple.security.application-groups', []) == groups, name + ' has the wrong App Group')
    print('ok', name)
check(seen == {base + s for s in ('', '.monitor', '.shield', '.action', '.suggestions')},
      'unexpected bundles: ' + ', '.join(sorted(seen)))
check((app / 'PrivacyInfo.xcprivacy').exists(), 'privacy manifest missing')
if base == 'com.nonac.paws':
    token = plistlib.loads((app / 'Info.plist').read_bytes()).get('PostHogProjectToken', '')
    check(token.startswith('phc_'), 'analytics token missing')
PY
echo "Archive: $archive"
[[ $mode == upload ]] || exit 0

options="$PWD/.validation/ExportOptions.plist"
cat > "$options" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM_ID</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" \
    -exportPath "$PWD/.validation/export" -allowProvisioningUpdates
echo "Uploaded build $BUILD_NUMBER"
