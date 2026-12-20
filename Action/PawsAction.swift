import ManagedSettings

final class PawsAction: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        request(action, completionHandler) { state in
            state.requestToken = application
        }
    }

    private func request(_ action: ShieldAction, _ completionHandler: @escaping (ShieldActionResponse) -> Void,
                         select: (inout PawsState) -> Void) {
        guard action == .secondaryButtonPressed else { return completionHandler(.close) }
        do {
            let result = try PawsState.change { state, now in
                state.requestToken = nil
                state.requestGroupID = nil
                guard !state.plan.scheduled(at: now),
                      state.pasture.session == nil else { return }
                select(&state)
            }
            guard result.requestToken != nil || result.requestGroupID != nil else {
                return completionHandler(.close)
            }
        } catch { return completionHandler(.close) }

        // The app confirms the cost; tapping a shield never spends energy.
        #if canImport(ManagedSettings, _version: 267.122.1)
        if #available(iOS 26.5, *) { return completionHandler(.openParentalControlsApp) }
        #endif
        completionHandler(.close)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        request(action, completionHandler) { state in
            state.requestGroupID = state.plan.groups.first { $0.category == category }?.id
        }
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        request(action, completionHandler) { state in
            state.requestGroupID = state.plan.group(for: webDomain)?.id
        }
    }
}
