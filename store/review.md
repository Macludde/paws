# App Store forms

## App privacy

- Data collected: yes, only if the person turns on usage analytics
- Identifiers → Device ID: Analytics, linked to the user, not used for tracking
- Usage Data → Product Interaction: Analytics, linked to the user, not used for tracking
- Nothing else

## Review notes

Also the reply to App Review (Guideline 2.1, 29 December 2026). Attach the device recording to both.

1. SCREEN RECORDING
Attached, captured on a physical iPhone. Waiting time and a personal home screen are trimmed, and the location is blurred for privacy. Paws has no accounts, user-generated content shared with others, or paid features, so those flows do not exist.

2. PURPOSE AND AUDIENCE
Paws helps people spend less time in distracting apps. It is for a general audience of iPhone users who want to limit their own scrolling. People choose a virtual dog or cat, select apps, and set daily limits. When a limit runs out, Paws blocks the selected apps. Adding more minutes uses the pet's energy and makes it sleepy, so people pause and decide whether they really want to keep scrolling. Energy refills overnight.

3. SETUP
No login or sample files are needed. Please use a physical iPhone.
- Open Paws, create a pet and allow Screen Time access. Paws uses Family Controls with individual authorization, so people limit only their own device.
- Choose an app and set a short daily limit.
- Use that app until the limit runs out. Paws blocks it. Screen Time can report usage with a short delay.
- In Paws, tap + next to the app and add 1 minute. The app unlocks and the pet loses energy.

4. EXTERNAL SERVICES
Core features use only Apple's Screen Time frameworks (FamilyControls, ManagedSettings and DeviceActivity) and run on the device. The only external service is PostHog, hosted in the EU, for optional usage analytics. It is off unless the person agrees after setup, and can be turned off in Settings > Privacy. Screen Time data is never sent. Paws uses no AI, authentication, payment or data provider services.

5. REGIONS
Paws has the same features and content in all regions. The app is in English.

6. REGULATED INDUSTRY AND THIRD-PARTY MATERIAL
Paws does not operate in a regulated industry, is not a medical device, and contains no protected third-party material that needs authorization.

7. IN-APP PURCHASE
None. Paws is free, with no purchases, subscriptions or ads. Pet energy cannot be bought.

## TestFlight

**Beta description:** Paws helps you scroll less, with a pet. Pick a dog or cat, choose the apps that eat your time and set a daily limit. When time is up, the apps are blocked. Extra minutes make your pet sleepy.

**What to test:** Set up your pet and a short limit on one app. Check that the app gets blocked when time is up, and that adding 1 minute unlocks it. Try a focus session too. Tell us about anything confusing, or if Paws asks you to reconnect Screen Time.
