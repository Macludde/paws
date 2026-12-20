import SwiftUI

struct PrivacyView: View {
    var body: some View {
        List {
            Section("On this iPhone") {
                Text("Paws works without an account. There are no ads or purchases. Paws doesn’t send your pet, limits or activity to a server.")
            }
            if UsageAnalytics.shared.configured {
                Section {
                    Toggle("Share usage analytics", isOn: Binding(
                        get: { UsageAnalytics.shared.enabled },
                        set: { enabled in
                            UsageAnalytics.shared.setEnabled(enabled)
                            if enabled { UsageAnalytics.shared.capture(.enabled) }
                        }
                    ))
                } footer: {
                    Text("Paws sends app and pet editor opens, app version and a random app ID to PostHog in the EU. Never your pet, Screen Time data or PIN. Turn off to reset the ID.")
                }
            }
            Section("Screen Time") {
                Text("You choose what to limit in Apple’s picker. Paws uses Screen Time to block your selections, count minutes and show recent activity. Paws and its extensions share your settings and activity on this iPhone.")
                Text("To stop enforcement, turn off access for Paws in Settings → Screen Time. Your limits won’t work without it.")
            }
            Section("Quiet Pass") {
                Text("If you set a PIN, Paws keeps a verifier in this iPhone’s Keychain. It doesn’t store the PIN itself. Keychain items can survive deleting the app.")
            }
            Section("Removing your data") {
                Text("Deleting Paws removes its local settings, pet and activity history. Apple manages Screen Time records and device backups separately.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.cream.ignoresSafeArea())
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
