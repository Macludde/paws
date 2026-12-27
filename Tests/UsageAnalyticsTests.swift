import Foundation

@main
struct UsageAnalyticsTests {
    @MainActor static func main() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let token = "phc_test"
        let analytics = UsageAnalytics(token: token, defaults: defaults)
        for invalid in [nil, "", "$(POSTHOG_PROJECT_TOKEN)", "phx_personal", "phc_invalid key"] {
            let missing = UsageAnalytics(token: invalid, defaults: defaults)
            missing.setEnabled(true)
            precondition(!missing.configured && missing.request(for: .enabled) == nil)
        }
        precondition(!analytics.enabled && analytics.request(for: .opened) == nil)
        analytics.setEnabled(true)
        let request = analytics.request(for: .petEditorOpened)!
        precondition(request.url?.absoluteString == "https://eu.i.posthog.com/i/v0/e/")
        precondition(request.httpMethod == "POST")
        let payload = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
        precondition(Set(payload.keys) == ["api_key", "distinct_id", "event", "properties"])
        precondition(payload["api_key"] as? String == token)
        precondition(payload["event"] as? String == "pet_editor_opened")
        let properties = payload["properties"] as! [String: Any]
        precondition(Set(properties.keys) == ["app", "app_version", "$geoip_disable", "$ip", "$process_person_profile"])
        precondition(properties["app"] as? String == "paws")
        precondition(properties["$process_person_profile"] as? Bool == false)
        precondition(properties["$geoip_disable"] as? Bool == true)
        precondition(properties["$ip"] as? String == "0.0.0.0")
        let first = payload["distinct_id"] as! String
        precondition(UUID(uuidString: first) != nil)
        let restored = UsageAnalytics(token: token, defaults: defaults)
        let otherProject = UsageAnalytics(token: "phc_other", defaults: defaults)
        precondition(restored.enabled && !otherProject.enabled)
        restored.setEnabled(false)
        precondition(restored.request(for: .petEditorOpened) == nil)
        precondition(!UsageAnalytics(token: token, defaults: defaults).enabled)
        restored.setEnabled(true)
        let next = try JSONSerialization.jsonObject(with: restored.request(for: .opened)!.httpBody!) as! [String: Any]
        precondition(next["distinct_id"] as? String != first)
        let fresh = UsageAnalytics(token: "phc_fresh", defaults: defaults)
        precondition(fresh.shouldAsk && !fresh.enabled)
        fresh.answer(false)
        precondition(!fresh.shouldAsk && !fresh.enabled && fresh.request(for: .focusStarted) == nil)
        precondition(!UsageAnalytics(token: "phc_fresh", defaults: defaults).shouldAsk)
        precondition(!UsageAnalytics(token: nil, defaults: defaults).shouldAsk)
        print("Analytics consent, reset and event allowlist passed.")
    }
}
