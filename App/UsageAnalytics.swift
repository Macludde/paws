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
        case focusStarted = "focus_started"
        case quietPassUsed = "quiet_pass_used"
    }

    static let explanation = "Sends PostHog in the EU a note when you open Paws or your pet editor, start a focus or use Quiet Pass, with the app version and a random ID. Never your pet, apps, minutes or PIN. Turning it off removes the ID."

    static let shared = UsageAnalytics(
        token: Bundle.main.object(forInfoDictionaryKey: "PostHogProjectToken") as? String,
        defaults: .standard
    )

    private let token: String
    private let defaults: UserDefaults
    private var identifier: UUID?
    private var answered = false
    private var session: URLSession?
    private var awaitingOpen = true
    private var consentKey: String { "analytics.consent.\(token)" }
    private var answeredKey: String { "analytics.answered.\(token)" }
    /// Ask everyone once, after setup. Nothing is sent before they say yes.
    var shouldAsk: Bool {
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.arguments.contains("-ask-analytics") else { return false }
        #endif
        return configured && !answered && !enabled
    }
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
        answered = configured && defaults.bool(forKey: answeredKey)
    }

    func answer(_ share: Bool) {
        guard configured else { return }
        defaults.set(true, forKey: answeredKey)
        answered = true
        guard share != enabled else { return }
        setEnabled(share)
        if share { capture(.enabled) }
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
