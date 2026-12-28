# App Store forms

## App privacy

- Data collected: yes, only if the person turns on usage analytics
- Identifiers → Device ID: Analytics, linked to the user, not used for tracking
- Usage Data → Product Interaction: Analytics, linked to the user, not used for tracking
- Nothing else

## Review notes

Paws needs no account. It uses Family Controls with individual authorization so people can limit their own app use.

To test on an iPhone:
1. Create a pet and allow Screen Time access.
2. Choose an app and set a short daily limit.
3. Use that app until the limit runs out. Paws blocks it.
4. In Paws, tap + next to the app and add 1 minute. The app unlocks and the pet loses energy.

Usage analytics is off unless the person agrees when asked after setup. It can be turned off in Settings → Privacy. Screen Time data is never sent.

## TestFlight

**Beta description:** Paws helps you scroll less, with a pet. Pick a dog or cat, choose the apps that eat your time and set a daily limit. When time is up, the apps are blocked. Extra minutes make your pet sleepy.

**What to test:** Set up your pet and a short limit on one app. Check that the app gets blocked when time is up, and that adding 1 minute unlocks it. Try a focus session too. Tell us about anything confusing, or if Paws asks you to reconnect Screen Time.
