import Combine
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

@MainActor
final class PawsModel: ObservableObject {
    enum Startup { case pending, loading, ready, failed }
    @Published private(set) var startup = Startup.pending
    @Published private(set) var authorized = false
    @Published private(set) var plan = Plan()
    @Published private var pasture = Pasture()
    @Published private(set) var pet = UserDefaults.standard.data(forKey: "pet")
        .flatMap { try? JSONDecoder().decode(Pet.self, from: $0) } ?? Pet(name: Pet.starterNames.randomElement() ?? "Mochi")

    func save(pet: Pet) {
        self.pet = pet
        UserDefaults.standard.set(try? JSONEncoder().encode(pet), forKey: "pet")
        update { state, _ in state.pet = pet }
    }

    /// The rule a shield asked to unlock, until it is unlocked or dismissed.
    @Published private(set) var request: AppRule?
    /// The group whose category or website a shield asked to unlock, until it is unlocked or dismissed.
    @Published private(set) var requestGroup: LimitGroup?
    @Published var error: String?
    private let worker = DispatchQueue(label: "Paws.state", qos: .userInitiated)
    @Published private(set) var saving = false
    private var authorizing = false
    private var confirming: Task<Void, Never>?
    private var permissionChanges: AnyCancellable?

    var history: [Day] { pasture.week(at: Date()) }
    /// Minutes tracked today across every group.
    var total: Int { today.total }
    var energy: Int { today.energy }
    var focusEnd: Date? { pasture.session?.end }
    var emergency: EmergencyBreak? { pasture.emergency }
    var scheduledNow: Bool { plan.scheduled(at: Date()) }
    var rules: [AppRule] { plan.rules }
    private var today: Day { pasture.today(at: Date()) }

    func used(for rule: AppRule) -> Int { plan.used(rule.id, on: today) }
    func used(for group: LimitGroup) -> Int { plan.used(group.id, on: today) }
    /// Extra minutes bought today for an app rule or group id.
    func extra(for id: UUID) -> Int { today.extra[id, default: 0] }
    /// Today's allowance for an app rule or group id including extra time; nil for apps limited only by their group.
    func limit(for id: UUID) -> Int? { plan.limit(for: id, on: today) }
    /// Whether that app's own allowance or that group's allowance is spent.
    func exhausted(_ id: UUID) -> Bool { plan.exhausted(id, on: today) }
    /// Whether the app is shielded by its own allowance or its group's.
    func blocked(_ rule: AppRule) -> Bool { plan.blocked(rule, on: today) }
    func group(for rule: AppRule) -> LimitGroup? { plan.group(rule.groupID) }
    func members(of group: LimitGroup) -> [AppRule] { plan.members(of: group) }

    /// An app purchase includes its group at no additional cost.
    func canBuy(for id: UUID) -> Bool {
        let cost = plan.costPerMinute
        return !saving && !scheduledNow && focusEnd == nil && emergency?.active(at: Date()) != true
            && cost > 0 && plan.purchaseTarget(id, on: today) != nil
            && energy >= Pasture.purchaseOptions[0] * cost
    }

    func authorize() async {
        guard !authorizing else { return }
        authorizing = true
        defer { authorizing = false }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        switch startup {
        case .loading: return
        case .ready: refreshScreenTime()
        case .pending, .failed:
            // Restore before routing, even if permission was revoked. Returning users
            // should reconnect rather than start over, and needn't wait for monitoring.
            startup = .loading
            worker.async { [weak self] in
                let result = Result { try PawsModel.initialState() }
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    switch result {
                    case .success(let state):
                        self.display(state)
                        self.refreshScreenTime()
                        if self.confirming == nil { self.startup = .ready }
                    case .failure:
                        self.startup = .failed
                    }
                }
            }
        }
    }

    private nonisolated static func initialState() throws -> PawsState {
        #if DEBUG && targetEnvironment(simulator)
        // Unsigned UI tests have no shared container or Screen Time grant.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-slow-launch") { Thread.sleep(forTimeInterval: 3) }
        if args.contains("-preview-today") || args.contains("-preview-reconnect") {
            var state = PawsState()
            state.plan.onboarded = true
            return state
        }
        if args.contains("-preview-store") { return storeState(args) }
        if args.contains("-preview-setup") || args.contains("-preview-pick") { return PawsState() }
        #endif
        return try PawsState.snapshot()
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Sample week for App Store screenshots. The simulator has no real Screen Time activity.
    private nonisolated static func storeState(_ args: [String]) -> PawsState {
        let now = Date()
        var state = PawsState()
        state.plan.onboarded = true
        var used = [("Social", 30, [48, 41, 44, 35, 31, 27, 18]), ("Entertainment", 45, [52, 40, 38, 45, 30, 34, 25]),
                    ("Games", 20, [22, 20, 12, 18, 15, 8, 6])]
        if args.contains("-many-limits") {
            used += [("Short videos", 15, [15]), ("News", 20, [9]), ("Shopping", 10, [4]), ("Dating", 25, [12]), ("Sports", 30, [21])]
        }
        for (name, limit, week) in used {
            let group = LimitGroup(name: name, minutes: limit)
            state.plan.groups.append(group)
            for (index, minutes) in week.enumerated() {
                state.pasture.record(group: group.id, minutes: minutes, at: now.addingTimeInterval(Double(index - week.count + 1) * 86_400))
            }
        }
        for (offset, minutes) in [(-6, 15), (-5, 30), (-4, 45), (-3, 30), (-2, 60), (-1, 45)] {
            let end = now.addingTimeInterval(Double(offset) * 86_400)
            state.pasture.session = Session(end: end, minutes: minutes)
            state.pasture.settle(at: now)
        }
        // Two weaker days early in the week: asleep, then sleepy.
        for (offset, purchases) in [(-6, [20, 10]), (-4, [15])] {
            for minutes in purchases {
                _ = state.pasture.buy(minutes: minutes, rate: 3, for: state.plan.groups[0].id,
                                      at: now.addingTimeInterval(Double(offset) * 86_400))
            }
        }
        if args.contains("-asleep") {
            // Thirty extra minutes at 3 energy each leave the pet with 10.
            for minutes in [20, 10] {
                _ = state.pasture.buy(minutes: minutes, rate: 3, for: state.plan.groups[0].id, at: now)
            }
            state.pasture.record(group: state.plan.groups[0].id, minutes: 58, at: now)
        }
        if args.contains("-focusing") {
            state.pasture.session = Session(end: now.addingTimeInterval(25 * 60), minutes: 30)
        }
        return state
    }
    #endif

    private enum Permission { case approved, denied, unknown }

    private static var permission: Permission {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-late-permission"), Date().timeIntervalSince(launched) < 3 { return .unknown }
        if args.contains("-preview-today") || args.contains("-preview-store") { return .approved }
        if args.contains("-preview-reconnect") { return .unknown }
        #endif
        let status = AuthorizationCenter.shared.authorizationStatus
        // Older installations may still have the broader grant. Never request it or read raw usage.
        #if compiler(>=6.3)
        if #available(iOS 26.4, *), status == .approvedWithDataAccess { return .approved }
        #endif
        switch status {
        case .approved: return .approved
        case .denied: return .denied
        default: return .unknown
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private static let launched = Date()
    #endif

    /// iOS can briefly report no permission while it loads the real status. Give a returning
    /// user's grant time to appear before asking them to reconnect or lifting their limits.
    private func confirmPermission() {
        guard confirming == nil else { return }
        confirming = Task { [weak self] in
            // Limit by time, not attempts: each status read can itself be slow.
            let deadline = Date().addingTimeInterval(5)
            var permission = Self.permission
            while permission != .approved && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(500))
                permission = Self.permission
            }
            guard let self else { return }
            self.confirming = nil
            switch permission {
            case .approved: self.refreshScreenTime()
            case .denied:
                self.authorized = false
                self.stopEnforcing()
            case .unknown: self.authorized = false
            }
            if self.startup == .loading { self.startup = .ready }
        }
    }

    private func stopEnforcing() {
        worker.async {
            let center = DeviceActivityCenter()
            if !center.activities.isEmpty { center.stopMonitoring() }
            ManagedSettingsStore().clearAllSettings()
        }
    }

    private func refreshScreenTime() {
        if permissionChanges == nil {
            permissionChanges = AuthorizationCenter.shared.$authorizationStatus
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self, self.startup == .ready else { return }
                    self.refreshScreenTime()
                }
        }
        guard Self.permission == .approved else {
            if plan.onboarded {
                confirmPermission()
            } else {
                authorized = false
                stopEnforcing()
            }
            return
        }
        authorized = true
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-preview-store") { pet = Pet() }
        if args.contains("-preview-today") || args.contains("-preview-store") { return }
        #endif
        let avatar = pet
        perform {
            let state = try PawsState.change { state, _ in
                state.pet = avatar
            }
            guard state.plan.isConfigured else { return state }
            let center = DeviceActivityCenter()
            let active = center.activities
            if !active.contains(.daily) || (state.plan.schedule && !active.contains(.quiet))
                || (state.plan.nextChange != nil && !active.contains(.changes)) {
                try state.monitor(center)
            }
            if let session = state.pasture.session, !active.contains(.focus) {
                try PawsState.monitor(.focus, until: session.end, center)
            }
            if let emergency = state.pasture.emergency, emergency.active(at: Date()), !active.contains(.emergency) {
                try PawsState.monitor(.emergency, until: emergency.end, center)
            }
            return try PawsState.snapshot()
        }
    }

    private func display(_ state: PawsState) {
        if plan != state.plan { plan = state.plan }
        pasture = state.pasture
        request = state.requestToken.flatMap { state.plan.rule(for: $0) }
        requestGroup = state.requestGroupID.flatMap { state.plan.group($0) }
    }

    private func perform(saving: Bool = false,
                         completion: ((Result<Void, Error>) -> Void)? = nil,
                         _ work: @escaping () throws -> PawsState) {
        guard authorized else {
            completion?(.failure(PawsState.EmergencyError.unavailable))
            return
        }
        if saving { self.saving = true }
        worker.async { [weak self] in
            let result = Result { try work() }
            DispatchQueue.main.async { [weak self] in
                defer { completion?(result.map { _ in () }) }
                guard let self else { return }
                if saving { self.saving = false }
                guard self.authorized else { return }
                switch result {
                case .success(let state):
                    self.display(state)
                case .failure(let error):
                    if completion == nil { self.error = error.localizedDescription }
                }
            }
        }
    }

    private func update(saving: Bool = false, _ edit: @escaping (inout PawsState, Date) throws -> Void) {
        perform(saving: saving) { try PawsState.change(edit) }
    }

    /// The saved plan as it would be after saving `draft` now, for showing held limits before saving.
    func preview(_ draft: Plan) -> Plan {
        var preview = plan
        preview.revise(to: draft, at: Date())
        return preview
    }

    /// Saves an edited `plan.draft`; see `Plan.revise` for what waits a day. After setup the plan may be saved
    /// empty, for example after deleting the last group.
    func save(_ newPlan: Plan) {
        let revised = preview(newPlan)
        guard revised.isConfigured || plan.onboarded else {
            error = "Choose an app, category or website first."
            return
        }
        guard revised.rules.count <= 50 else {
            error = "Screen Time supports 50 blocked apps, including pending removals."
            return
        }
        guard !newPlan.schedule || (newPlan.end - newPlan.start + 1440) % 1440 >= 15 else {
            error = "Choose a quiet window of at least 15 minutes."
            return
        }
        guard focusEnd == nil || plan.selection.webDomainTokens.isSubset(of: revised.selection.webDomainTokens) else {
            error = "Websites can be removed after focus ends."
            return
        }
        guard !saving else { return }
        update(saving: true) { state, now in
            var revised = state.plan
            revised.revise(to: newPlan, at: now)
            // Focus forbids loosening now. Looser limits and removals wait a day and moves hold the stricter
            // old cap, so only deselected websites would loosen at once.
            guard state.pasture.session == nil
                || state.plan.selection.webDomainTokens.isSubset(of: revised.selection.webDomainTokens) else { return }
            state.plan = revised
            state.generation = UUID()
        }
    }

    func startEmergency(pin: String) async throws {
        try await QuietPassPIN.shared.verify(pin)
        guard !saving, plan.isConfigured else { throw PawsState.EmergencyError.unavailable }
        guard focusEnd == nil, !scheduledNow else { throw PawsState.EmergencyError.restricted }
        try await withCheckedThrowingContinuation { continuation in
            perform(saving: true, completion: { continuation.resume(with: $0) }) {
                try PawsState.startEmergency()
            }
        }
    }

    func endEmergency() {
        update(saving: true) { state, _ in state.pasture.emergency = nil }
    }

    func focus(minutes: Int) {
        perform {
            let state = try PawsState.snapshot()
            guard state.plan.isConfigured, state.pasture.session == nil, minutes >= 15 else { return state }
            let session = Session(end: Date().addingTimeInterval(Double(minutes * 60)), minutes: minutes)
            try PawsState.monitor(.focus, until: session.end)
            return try PawsState.change { state, _ in state.pasture.session = session }
        }
    }

    func cancelFocus() {
        perform {
            let state = try PawsState.change { state, _ in state.pasture.session = nil }
            DeviceActivityCenter().stopMonitoring([.focus])
            return state
        }
    }

    /// Buys extra minutes for one spent app rule or group, for today only.
    func buy(minutes: Int, for id: UUID) {
        guard canBuy(for: id), let target = plan.purchaseTarget(id, on: today) else { return }
        let price = plan.costPerMinute
        update(saving: true) { state, now in
            guard state.plan.costPerMinute == price, !state.plan.scheduled(at: now), state.pasture.session == nil,
                  state.pasture.emergency == nil,
                  let current = state.plan.purchaseTarget(id, on: state.pasture.today(at: now)), current == target,
                  state.pasture.buy(minutes: minutes, rate: price, for: current.scope, group: current.group, at: now) else { return }
            state.requestToken = nil
            state.requestGroupID = nil
        }
    }

    func dismissRequest() {
        update { state, _ in
            state.requestToken = nil
            state.requestGroupID = nil
        }
    }
}
