import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Observation

/// App target only. No autocapture, free-form properties, session replay or offline queue.
@MainActor @Observable
final class UsageAnalytics {
    enum Event: String {
        case enabled = "analytics_enabled"
        case opened = "app_opened"
        case petEditorOpened = "pet_editor_opened"
    }

    static let shared = UsageAnalytics(
        token: Bundle.main.object(forInfoDictionaryKey: "PostHogProjectToken") as? String,
        defaults: .standard
    )

    private let token: String
    private let defaults: UserDefaults
    private var identifier: UUID?
    private var session: URLSession?
    private var awaitingOpen = true
    private var consentKey: String { "analytics.consent.\(token)" }
    var configured: Bool { !token.isEmpty }
    var enabled: Bool { identifier != nil }

    init(token: String?, defaults: UserDefaults) {
        // Never send to a different project on the strength of an earlier opt-in.
        let candidate = token ?? ""
        self.token = candidate.range(of: #"^phc_[a-zA-Z0-9_-]+\z"#, options: .regularExpression) == nil ? "" : candidate
        self.defaults = defaults
        if configured, let value = defaults.string(forKey: consentKey) {
            identifier = UUID(uuidString: value)
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard configured, enabled != self.enabled else { return }
        if enabled {
            let id = UUID()
            defaults.set(id.uuidString, forKey: consentKey)
            identifier = id
        } else {
            identifier = nil
            defaults.removeObject(forKey: consentKey)
            session?.invalidateAndCancel()
            session = nil
        }
    }

    // Don't count permission sheets, Control Center, etc. as new opens.
    func enteredBackground() { awaitingOpen = true }

    func becameActive() {
        guard awaitingOpen else { return }
        awaitingOpen = false
        capture(.opened)
    }

    func capture(_ event: Event) {
        guard let request = request(for: event) else { return }
        if session == nil { session = URLSession(configuration: .ephemeral) }
        session?.dataTask(with: request).resume()
    }

    func request(for event: Event) -> URLRequest? {
        guard let identifier else { return nil }
        let properties: [String: Any] = [
            "app": "paws",
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
            "$process_person_profile": false,
            "$geoip_disable": true,
            "$ip": "0.0.0.0"
        ]
        let payload: [String: Any] = [
            "api_key": token, "event": event.rawValue,
            "distinct_id": identifier.uuidString, "properties": properties
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
        var request = URLRequest(url: URL(string: "https://eu.i.posthog.com/i/v0/e/")!, timeoutInterval: 5)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("paws", forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        return request
    }
}
