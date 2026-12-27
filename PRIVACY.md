# Paws privacy policy

This policy covers the iPhone app in this repository. Paws does not sell data or serve ads. Usage analytics are optional and off by default. There is no account or contact upload.

## What the app uses

With your permission, Paws uses Apple's Screen Time frameworks to monitor and restrict the apps, categories and websites you choose. Apple supplies identifiers for those selections. The activity report extension can show frequently used apps from the last seven days. Paws does not send this information to the developer.

Paws stores your pet, limits, schedule, activity totals, focus sessions and energy locally. The app and its Screen Time extensions use a shared container on your iPhone. The optional Quiet Pass PIN is checked against a salted verifier in the device-only Keychain, not stored as plain text.

## Optional usage analytics

In builds that offer **Settings → Privacy → Share usage analytics**, sharing starts off and Paws asks once after setup. If you say yes, the app sends PostHog in the EU an event when you opt in, open the app, open the pet editor, start a focus session or use Quiet Pass. These events include the app name and version and a random ID for this app installation so we can count returning users. They do not include your pet, Screen Time selections or activity, limits, PIN or any other entered content. There is no session replay or advertising profile.

Like any web service, PostHog receives a network address when connecting. The app asks it to skip geolocation and supplies a zero IP for the event. Turning sharing off cancels pending requests and removes the local ID. It cannot retract events already received. Turning it back on creates a new ID.

## Your controls

Change selections and settings in Paws. Turn off Paws access under iPhone Settings → Screen Time to stop enforcement. Deleting the app removes its local app data. Keychain items may survive deletion. Apple's Screen Time records and any backups managed by iOS are separate from Paws.

For questions, see [Paws support](SUPPORT.md). Do not send PINs or private Screen Time details.
