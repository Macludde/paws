import Darwin
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

extension DeviceActivityName {
    static let daily = Self("daily")
    static let quiet = Self("quiet")
    static let focus = Self("focus")
    static let emergency = Self("emergency")
    /// Ends when the next queued plan change is due, waking the monitor to apply it.
    static let changes = Self("changes")
}

struct PawsState: Codable {
    var plan = Plan()
    var pet: Pet?
    var pasture = Pasture()
    var generation = UUID()
    // Replace any older schedule, including one that monitored linked devices.
    private var localResetHour: Int?
    /// The app that requested extra time on the shield.
    var requestToken: ApplicationToken?
    /// The group whose category or website requested extra time on the shield.
    var requestGroupID: UUID?

    private static func directory() throws -> URL {
        guard let identifier = Bundle.main.object(forInfoDictionaryKey: "PawsAppGroup") as? String,
              let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return group
    }

    private static func load(_ url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    /// Current state for display, settled in memory only; never writes or changes shields.
    static func snapshot() throws -> Self {
        let data = try load(directory().appendingPathComponent("state.json"))
        var state = try data.map { try JSONDecoder().decode(Self.self, from: $0) } ?? Self()
        let now = Date()
        state.pasture.settle(at: now)
        _ = state.plan.settle(at: now)
        return state
    }

    // DeviceActivity can synchronously wake Monitor, which takes this same lock.
    // Publish the event generation before registration and never hold the lock over it.
    static func change(_ edit: (inout PawsState, Date) throws -> Void = { _, _ in }) throws -> Self {
        var oldPlan: Plan?
        var previousDay: Day?
        let state = try commit { state, now in
            let before = state.plan
            let generation = state.generation
            let day = state.pasture.today(at: now)
            if state.plan.settle(at: now) { state.generation = UUID() }
            try edit(&state, now)
            if state.plan.isConfigured && state.localResetHour != AllowanceDay.resetHour {
                state.localResetHour = AllowanceDay.resetHour
                state.generation = UUID()
            }
            // A purchase moves the thresholds of every affected scope.
            if state.pasture.today(at: now).extra != day.extra {
                previousDay = day
                state.generation = UUID()
            }
            if state.generation != generation { oldPlan = before }
        }
        guard let oldPlan else { return state }
        do {
            try state.monitor()
        } catch {
            let restored = try commit { current, _ in
                guard current.generation == state.generation else { return }
                current.plan = oldPlan
                current.localResetHour = nil
                if let previousDay { current.pasture.refundPurchase(since: previousDay) }
                current.generation = UUID()
            }
            try restored.monitor()
            throw error
        }
        return try snapshot()
    }

    enum EmergencyError: LocalizedError {
        case unavailable, alreadyActive, restricted

        var errorDescription: String? {
            switch self {
            case .unavailable: "Paws couldn’t start a break. Check Screen Time and try again."
            case .alreadyActive: "Daily limits are already paused."
            case .restricted: "Wait until Focus and quiet hours have ended."
            }
        }
    }

    static func startEmergency() throws -> Self {
        let current = try snapshot()
        guard current.pasture.emergency == nil else { throw EmergencyError.alreadyActive }
        guard current.plan.isConfigured else { throw EmergencyError.unavailable }
        guard current.pasture.session == nil, !current.plan.scheduled(at: Date()) else { throw EmergencyError.restricted }
        let emergency = EmergencyBreak(start: Date())
        try monitor(.emergency, until: emergency.end)
        return try commit { state, now in
            guard state.plan.isConfigured, emergency.active(at: now) else { throw EmergencyError.unavailable }
            guard state.pasture.session == nil, !state.plan.scheduled(at: now) else { throw EmergencyError.restricted }
            guard state.pasture.emergency == nil else { throw EmergencyError.alreadyActive }
            state.pasture.emergency = emergency
            state.requestToken = nil
            state.requestGroupID = nil
        }
    }

    private static func commit(_ edit: (inout PawsState, Date) throws -> Void) throws -> Self {
        let group = try directory()
        let lock = open(group.appendingPathComponent("state.lock").path, O_RDWR | O_CREAT, 0o600)
        guard lock >= 0 else { throw POSIXError(.EACCES) }
        defer { close(lock) }
        guard flock(lock, LOCK_EX) == 0 else { throw POSIXError(.EAGAIN) }
        let url = group.appendingPathComponent("state.json")
        let previous = try load(url)
        var state = try previous.map { try JSONDecoder().decode(Self.self, from: $0) } ?? Self()
        let now = Date()
        state.pasture.settle(at: now)
        try edit(&state, now)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(state)
        if data != previous {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        state.apply(at: now)
        return state
    }

    /// Registers usage events for the current generation, the quiet window and the next queued change.
    /// Event names are "<generation>:<cumulative minutes>:<a|g>:<app rule or group id>".
    func monitor(_ center: DeviceActivityCenter = DeviceActivityCenter()) throws {
        guard plan.isConfigured else {
            center.stopMonitoring([.daily, .quiet, .changes])
            return
        }
        let day = pasture.today(at: Date())
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        func add(_ kind: String, _ id: UUID, minutes: Int, extra: Int, _ event: (DateComponents) -> DeviceActivityEvent) {
            for threshold in Self.thresholds(minutes, extra) {
                events[.init("\(generation.uuidString):\(threshold):\(kind):\(id.uuidString)")] = event(DateComponents(minute: threshold))
            }
        }
        for group in plan.groups {
            let members = plan.members(of: group)
            let apps = Set(members.map(\.token))
            let categories = Set(group.category.map { [$0] } ?? [])
            let sites = group.sites
            guard !apps.isEmpty || !categories.isEmpty || !sites.isEmpty else { continue }
            let extra = day.extra[group.id, default: 0]
            add("g", group.id, minutes: group.minutes, extra: extra) {
                DeviceActivityEvent(applications: apps, categories: categories, webDomains: sites, threshold: $0, includesPastActivity: true)
            }
            for rule in members {
                // Apps limited only by their group report against the group's allowance, for display.
                let cap = plan.cap(of: rule)
                add("a", rule.id, minutes: cap ?? group.minutes, extra: cap != nil ? day.extra[rule.id, default: 0] : extra) {
                    DeviceActivityEvent(applications: [rule.token], threshold: $0, includesPastActivity: true)
                }
            }
        }
        let daily = DeviceActivitySchedule(intervalStart: DateComponents(hour: AllowanceDay.resetHour, minute: 0),
                                           intervalEnd: DateComponents(hour: AllowanceDay.resetHour - 1, minute: 59, second: 59),
                                           repeats: true)
        try center.startMonitoring(.daily, during: daily, events: events)
        if plan.schedule {
            let quiet = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: plan.start / 60, minute: plan.start % 60),
                intervalEnd: DateComponents(hour: plan.end / 60, minute: plan.end % 60), repeats: true)
            try center.startMonitoring(.quiet, during: quiet)
        } else { center.stopMonitoring([.quiet]) }
        if let next = plan.nextChange {
            try Self.monitor(.changes, until: next, center)
        } else { center.stopMonitoring([.changes]) }
    }

    /// Quarters of the free allowance, then quarters of today's extra minutes above it. Usage counts past
    /// activity, so the shield lands exactly on the allowance, and yesterday's purchases still leave an
    /// event at the free allowance when the daily schedule repeats.
    private static func thresholds(_ minutes: Int, _ extra: Int) -> Set<Int> {
        func quarters(_ total: Int) -> [Int] { total > 0 ? (1...4).map { (total * $0 + 3) / 4 } : [] }
        return Set(quarters(minutes) + quarters(extra).map { minutes + $0 })
    }

    /// Wakes the monitor just after `end`, so expiry happens even when the app is closed.
    static func monitor(_ activity: DeviceActivityName, until end: Date,
                        _ center: DeviceActivityCenter = DeviceActivityCenter()) throws {
        let components: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        // Only the end callback matters. A fixed window avoids exceeding the
        // system's 24-hour maximum when scheduling a removal a day ahead.
        let start = end.addingTimeInterval(-900)
        let schedule = DeviceActivitySchedule(
            intervalStart: Calendar.current.dateComponents(components, from: start),
            intervalEnd: Calendar.current.dateComponents(components, from: end.addingTimeInterval(1)),
            repeats: false)
        try center.startMonitoring(activity, during: schedule)
    }

    private func apply(at now: Date) {
        let store = ManagedSettingsStore()
        let everything = plan.scheduled(at: now) || pasture.session != nil
        // Never clear the whole store: the adult filter, focus and quiet hours still apply.
        let bypass = !everything && pasture.emergency?.active(at: now) == true
        let day = pasture.today(at: now)
        var categories = Set<ActivityCategoryToken>(), sites = Set<WebDomainToken>()
        for group in plan.groups where !bypass && (everything || plan.exhausted(group.id, on: day)) {
            if let category = group.category { categories.insert(category) }
            sites.formUnion(group.sites)
        }
        let shielded = Set(plan.rules.filter { !bypass && (everything || plan.blocked($0, on: day)) }.map(\.token))
        // Chosen apps follow their own group, even inside a shielded category.
        let own = Set(plan.rules.map(\.token)).subtracting(shielded)
        store.shield.applications = shielded.isEmpty ? nil : shielded
        store.shield.webDomains = sites.isEmpty ? nil : sites
        store.shield.applicationCategories = categories.isEmpty ? nil : .specific(categories, except: own)
        store.shield.webDomainCategories = categories.isEmpty ? nil : .specific(categories)
        store.webContent.blockedByFilter = plan.adultFilter ? .auto() : nil
    }
}
