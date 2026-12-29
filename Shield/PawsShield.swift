import ManagedSettings
import ManagedSettingsUI
import UIKit

final class PawsShield: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        let title = (application.localizedDisplayName ?? "This app") + " is blocked"
        guard let token = application.token, let state = try? PawsState.snapshot(),
              state.plan.rules.contains(where: { $0.token == token }) else {
            return screen(title, "Take a break with your pet.")
        }
        return options(title, state: state)
    }

    private func options(_ title: String, state: PawsState) -> ShieldConfiguration {
        if state.pasture.session != nil || state.plan.scheduled(at: Date()) {
            return screen(title, "Extra minutes aren’t available during focus or quiet hours.")
        }
        let cost = state.plan.costPerMinute
        let canBuy = cost > 0 && state.pasture.today(at: Date()).energy >= cost * Pasture.purchaseOptions[0]
        let price = canBuy
            ? "Extra time costs \(state.pet?.name ?? "your pet") \(cost) energy per minute. Choose which limit to extend in Paws."
            : "A trusted person can enter the Quiet Pass PIN in Paws for a 10-minute break."
        #if canImport(ManagedSettings, _version: 267.122.1)
        if #available(iOS 26.5, *) {
            return screen(title, price, action: canBuy ? "Choose minutes in Paws" : "Open Quiet Pass")
        }
        #endif
        return screen(title, price + " Open Paws after closing this app.", action: "Request time and close")
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        guard let state = try? PawsState.snapshot() else { return screen("Time for a break", "This category is blocked.") }
        return options("Group limit reached", state: state)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        guard let state = try? PawsState.snapshot(), let token = webDomain.token,
              state.plan.group(for: token) != nil else {
            return screen("Time for a break", "This site is blocked by Paws.")
        }
        return options("Website limit reached", state: state)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        guard let state = try? PawsState.snapshot() else { return configuration(shielding: webDomain) }
        return options("Group limit reached", state: state)
    }

    private func screen(_ title: String, _ detail: String, action: String? = nil) -> ShieldConfiguration {
        let ink = UIColor(red: 0.1, green: 0.25, blue: 0.19, alpha: 1)
        let cream = UIColor(red: 0.98, green: 0.95, blue: 0.88, alpha: 1)
        // iOS 26 can draw the primary label dark whatever color we ask for, so keep its background light.
        let mint = UIColor(red: 0.72, green: 0.89, blue: 0.79, alpha: 1)
        return ShieldConfiguration(
            backgroundColor: cream,
            icon: UIImage(systemName: "pawprint.fill")?.withTintColor(ink, renderingMode: .alwaysOriginal),
            title: .init(text: title, color: ink), subtitle: .init(text: detail, color: ink),
            primaryButtonLabel: .init(text: "Put it down", color: ink), primaryButtonBackgroundColor: mint,
            secondaryButtonLabel: action.map { .init(text: $0, color: ink) })
    }
}
