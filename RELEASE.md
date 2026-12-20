# iPhone release checklist

## Signing and capabilities

1. Pick a unique base bundle ID and an Apple Developer team. Generate the project with `xcodegen generate`. In the project build settings, override `PAWS_BUNDLE_ID` and `DEVELOPMENT_TEAM` for both configurations, or pass them on the `xcodebuild` command line. Do not ship the example identifier. Regeneration replaces edits to the generated project.
2. Register the base identifier and the four extension suffixes `.monitor`, `.shield`, `.action`, `.suggestions`. Enable Family Controls on all five. Create `group.<base identifier>` for the app, monitor, shield and action. The report extension does not use this group. Keep existing identifiers and signing team for in-place upgrades; changing them can lose access to settings and the PIN.
3. Request [Family Controls distribution approval](https://developer.apple.com/contact/request/family-controls-distribution) for the application and each Screen Time extension, not just development provisioning. Check each release profile. Do not enable push, iCloud, contacts or raw usage data access.

```sh
xcodegen generate
xcodebuild -project Paws.xcodeproj -scheme Paws -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$PWD/build/Paws.xcarchive" \
  PAWS_BUNDLE_ID="$BUNDLE_ID" DEVELOPMENT_TEAM="$TEAM_ID" archive
```

## Verify before release

- Run both scripts from the README and inspect the simulator screenshots. Check large text and a small screen on a device.
- On a signed iPhone, test initial permission, denial and reauthorization; app, group and website shielding; one-minute extensions; exhausted energy; overnight reset; Focus; quiet hours; PIN cooldown and expiry. Check behavior offline and after a reboot. A simulator cannot establish enforcement.
- Test an upgrade as well as a fresh install. Retire any previously installed desktop companion before switching that device to this phone-only app; it will no longer receive updated policy.
- Inspect the archive and privacy report. Confirm the icon, version and build number, five signed bundles and only the intended capabilities. Validate in Organizer before TestFlight.
- Set the App Store price to free. Prepare screenshots and reviewer instructions for granting Screen Time access. Publish the privacy policy and a real support contact at public URLs before submission. Verify privacy answers against the shipping binary.
- Before making this repository public, review the source license, contributor grant and artwork rights, and scan the complete Git history for secrets. Do not publish signing profiles, generated projects or device logs.
