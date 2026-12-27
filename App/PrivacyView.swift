import SwiftUI

struct PrivacyView: View {
    let pet: Pet

    private var name: String { pet.named?.name ?? "Your pet" }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PipScene(mood: .happy, pet: pet)
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                VStack(spacing: 4) {
                    Text("\(name) can keep a secret")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text("Your pet, limits and app use stay on this iPhone.")
                        .font(.subheadline)
                        .opacity(0.7)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 10) {
                    fact("iphone", "Stays on your iPhone", "Your pet, limits and activity are never sent to a server.")
                    fact("person.crop.circle.badge.xmark", "No strings attached", "No account, ads or purchases.")
                    fact("hourglass", "You choose what to limit", "Paws uses Apple’s Screen Time to count minutes and block only what you pick.")
                }
                if UsageAnalytics.shared.configured { analytics }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("**Turning Paws off:** remove its access in Settings → Screen Time. Your limits won’t work without it.")
                        Text("**Quiet Pass:** the Keychain on this iPhone holds a verifier, not your PIN. It can survive deleting the app.")
                        Text("**Deleting Paws:** this removes your settings, pet and activity history. Apple manages Screen Time records and device backups separately.")
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                } label: {
                    Text("The small print").font(.headline)
                }
                .tint(Color.moss)
                .padding(18)
                .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .background(Color.cream.ignoresSafeArea())
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var analytics: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Share usage analytics", isOn: Binding(
                get: { UsageAnalytics.shared.enabled },
                set: { UsageAnalytics.shared.answer($0) }
            ))
            .font(.headline)
            Text(UsageAnalytics.explanation)
                .font(.caption)
                .opacity(0.75)
        }
        .padding(18)
        .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func fact(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3.bold())
                .foregroundStyle(Color.cream)
                .frame(width: 46, height: 46)
                .background(Color.moss, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).opacity(0.75)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.mint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
