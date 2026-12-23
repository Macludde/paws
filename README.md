# Paws

Paws is a free iPhone app for setting Screen Time limits without an account. Pick from 50 dogs and 50 cats, choose apps, categories or websites, and set a daily allowance. If you choose extra minutes, your pet uses energy and gets sleepy. There are no in-app purchases, ads, analytics or servers in this version.

## A look inside

These previews are from an earlier build. The current Today screen no longer shows a score.

<p>
  <img src="docs/screenshots/today.png" width="30%" alt="Today with Mochi the corgi and a focus timer">
  <img src="docs/screenshots/dog-or-cat.png" width="30%" alt="Choosing between 50 dogs and 50 cats">
  <img src="docs/screenshots/cat-editor.png" width="30%" alt="Customizing an Abyssinian’s coat">
</p>

[Watch the walkthrough](docs/paws.mp4) · [See the screenshot gallery](docs/screenshots/README.md)

## Using Paws

- **Setup** suggests a name from 50 options. Pick a breed or use “Randomize for me” in either list. After granting Screen Time access, choose apps or categories in Apple’s picker. Each category starts at 30 minutes per day. For a smaller allowance inside Social, tap **Add an app limit**, expand Social and select Facebook. Its first five minutes count toward both limits, leaving 25 minutes for other social apps. Tap either time to adjust it.
- **Today** shows your pet, energy and focus timer. Energy returns to 100 overnight, at 03:00 local time. Completed Focus sessions count toward your weekly Activity summary.
- **Limits** lets you group apps and set a stricter allowance for a single app. Adding five minutes to an app raises both its own cap (if any) and the group cap by five minutes for one energy charge. Some changes that loosen limits take 24 hours.
- **Activity** shows the last week. Screen Time reports usage in steps rather than continuously.
- **Settings** lets you change your pet, adjust the energy cost, schedule quiet hours and optionally filter adult websites. A trusted person can set a Quiet Pass PIN for a 10-minute break from daily limits, even with no energy. Focus and quiet hours still apply.

## Building

Use a Mac with Xcode 26 or newer, the iOS simulator runtime, and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The deployment target is iOS 17.4. No backend, API keys or third-party Swift dependencies are required.

```sh
brew install xcodegen
scripts/check.sh       # allowance, pet and PIN checks with an in-memory PIN store
scripts/simulator.sh   # generate the project, build and exercise the UI on an iPhone 17
open Paws.xcodeproj
```

The simulator script runs locally. It writes screenshots to `build/screens/`, video to `build/preview.mp4` and test results to `build/Preview.xcresult`. The optional GitHub Actions workflow runs only when manually requested and may incur macOS runner charges.

The simulator is for UI checks, not real Screen Time enforcement. The test-only `-preview-today` launch argument opens the dashboard in Debug simulator builds. For device testing, see the [release checklist](RELEASE.md).

## Privacy and licensing

Read [how data is handled](PRIVACY.md) or [get help](SUPPORT.md). Paws is **source-available**, not open source. The [license](LICENSE) permits personal, noncommercial use and private modifications. Redistribution and commercial use require permission. Please read the [contribution terms](CONTRIBUTING.md) before sending changes.
