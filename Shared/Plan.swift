import CryptoKit
import FamilyControls
import Foundation
import ManagedSettings

/// Tightening applies now; loosening waits a day so a weak moment cannot undo a limit.
/// Negative minutes mean "no limit of its own", the loosest setting.
private func queue(_ wanted: Int, minutes: inout Int, pending: inout Int?, at: inout Date?, due: Date) {
    func looseness(_ minutes: Int) -> Int { minutes < 0 ? .max : minutes }
    if looseness(wanted) > looseness(minutes) {
        if pending != wanted {
            pending = wanted
            at = due
        }
    } else {
        minutes = wanted
        pending = nil
        at = nil
    }
}

/// A daily allowance shared by its members: apps whose rule points here, an optional Screen Time
/// category and websites. Screen Time tokens alone don't identify an app's category.
/// Apps join a group by the user's choice or by the plan's shape (see `Plan.syncGroups`).
struct LimitGroup: Codable, Equatable, Identifiable {
    static let appsName = "My apps"
    static let websitesName = "Websites"

    let id: UUID
    /// User-defined group name. An empty name uses the system category label.
    var name: String
    /// Daily minutes; 0 always shields the group.
    var minutes: Int
    var category: ActivityCategoryToken?
    var sites: Set<WebDomainToken>
    /// A looser limit that takes effect at `pendingAt`.
    var pendingMinutes: Int? = nil
    var pendingAt: Date? = nil
    /// The group keeps applying until this date, then leaves the plan.
    var removeAt: Date? = nil

    init(id: UUID = UUID(), name: String, minutes: Int = 30, category: ActivityCategoryToken? = nil,
         sites: Set<WebDomainToken> = []) {
        self.id = id
        self.name = name
        self.minutes = minutes
        self.category = category
        self.sites = sites
    }

    mutating func limit(_ wanted: Int, due: Date) {
        queue(max(0, wanted), minutes: &minutes, pending: &pendingMinutes, at: &pendingAt, due: due)
    }
}

/// One selected app. It spends its group's allowance and, when `minutes` is not negative, its own.
/// Moving between groups applies at once; when the app's previous limit was stricter, it keeps that limit
/// as `heldMinutes` until `heldUntil`, a day after the move.
struct AppRule: Codable, Equatable, Identifiable {
    let id: UUID
    let token: ApplicationToken
    /// Daily minutes for this app alone: -1 leaves only the group limit, 0 always shields the app.
    var minutes: Int
    /// The group whose allowance this app spends.
    var groupID: UUID
    /// The rule keeps applying until this date, then the app leaves the plan.
    var removeAt: Date?
    /// A looser limit that takes effect at `pendingAt`.
    var pendingMinutes: Int? = nil
    var pendingAt: Date? = nil
    /// The stricter limit the app had before its last move, kept for this app alone until `heldUntil`.
    /// Like an own limit it counts the app's usage today and grows with extra time bought for this rule.
    var heldMinutes: Int? = nil
    var heldUntil: Date? = nil

    init(id: UUID = UUID(), token: ApplicationToken, minutes: Int = -1, groupID: UUID = UUID(), removeAt: Date? = nil) {
        self.id = id
        self.token = token
        self.minutes = minutes
        self.groupID = groupID
        self.removeAt = removeAt
    }

    mutating func limit(_ wanted: Int, due: Date) {
        queue(max(-1, wanted), minutes: &minutes, pending: &pendingMinutes, at: &pendingAt, due: due)
    }
}

extension AppRule {
    // Rules saved before groups existed join the migrated apps group.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        token = try container.decode(ApplicationToken.self, forKey: .token)
        minutes = try container.decode(Int.self, forKey: .minutes)
        groupID = try container.decodeIfPresent(UUID.self, forKey: .groupID) ?? Plan.appsGroupID
        removeAt = try container.decodeIfPresent(Date.self, forKey: .removeAt)
        pendingMinutes = try container.decodeIfPresent(Int.self, forKey: .pendingMinutes)
        pendingAt = try container.decodeIfPresent(Date.self, forKey: .pendingAt)
        heldMinutes = try container.decodeIfPresent(Int.self, forKey: .heldMinutes)
        heldUntil = try container.decodeIfPresent(Date.self, forKey: .heldUntil)
    }
}

struct Plan: Codable, Equatable {
    static let delay: TimeInterval = 24 * 60 * 60
    /// Energy per extra minute, from gentle to strict; 0 turns extra time off.
    static let costs = Pasture.purchaseRates
    /// Migrated groups get fixed ids so every process decodes the same plan before it is saved again.
    static let appsGroupID = UUID(uuidString: "4D454144-4F57-4000-8000-000000000001")!
    static let websitesGroupID = UUID(uuidString: "4D454144-4F57-4000-8000-000000000002")!

    var selection = FamilyActivitySelection()
    /// Every group, including groups whose removal is pending.
    var groups: [LimitGroup] = []
    /// One rule per app in `selection`, including apps whose removal is pending.
    var rules: [AppRule] = []
    var costPerMinute = 3
    var schedule = false
    var start = 22 * 60
    var end = 7 * 60
    var adultFilter = false
    /// Set by the first save. Afterwards the plan may be empty, for example after deleting the last group,
    /// without sending the user back through setup.
    var onboarded = false

    init() {}

    private enum LegacyKeys: String, CodingKey {
        case budget, pendingBudget, budgetAt
    }

    /// Moves used to wait a day instead of holding the old limit.
    private struct LegacyMove: Decodable {
        let token: ApplicationToken
        let pendingGroupID: UUID?
        let moveAt: Date?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selection = try container.decode(FamilyActivitySelection.self, forKey: .selection)
        schedule = try container.decode(Bool.self, forKey: .schedule)
        start = try container.decode(Int.self, forKey: .start)
        end = try container.decode(Int.self, forKey: .end)
        adultFilter = try container.decodeIfPresent(Bool.self, forKey: .adultFilter) ?? true
        // Plans saved before this flag only existed once set up, and could not be saved empty.
        onboarded = try container.decodeIfPresent(Bool.self, forKey: .onboarded) ?? isConfigured
        if let groups = try container.decodeIfPresent([LimitGroup].self, forKey: .groups) {
            self.groups = groups
            rules = try container.decode([AppRule].self, forKey: .rules)
            costPerMinute = try container.decode(Int.self, forKey: .costPerMinute)
            // A queued move happens now; the old limit is held until the move was due, so nothing loosens
            // earlier than before. Every process derives the same result from the same file.
            for move in try container.decode([LegacyMove].self, forKey: .rules) {
                guard let target = move.pendingGroupID, let at = move.moveAt,
                      let index = rules.firstIndex(where: { $0.token == move.token }), rules[index].removeAt == nil,
                      rules[index].groupID != target, let to = group(target), to.removeAt == nil else { continue }
                let from = group(rules[index].groupID)
                Self.relocate(&rules[index], from: from, to: to, until: at)
                Self.tidyHold(&rules[index], in: to)
            }
            return
        }

        // Older plans shared one budget across categories and websites and priced extra time at 1/2/3/5 energy.
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        let budget = try legacy.decodeIfPresent(Int.self, forKey: .budget) ?? 30
        let pendingBudget = try legacy.decodeIfPresent(Int.self, forKey: .pendingBudget)
        let budgetAt = try legacy.decodeIfPresent(Date.self, forKey: .budgetAt)
        let cost = try container.decodeIfPresent(Int.self, forKey: .costPerMinute) ?? 2
        costPerMinute = [1: 2, 2: 3, 3: 5, 5: 10][cost] ?? 3
        // Plans from before app rules shared that budget across apps too; keep the allowance per app.
        if let rules = try container.decodeIfPresent([AppRule].self, forKey: .rules) {
            self.rules = rules
        } else {
            rules = try selection.applicationTokens.map {
                AppRule(id: try Self.stableID("app", $0), token: $0, minutes: budget, groupID: Self.appsGroupID)
            }
        }
        if !rules.isEmpty {
            // Apps only had their own limits, so the group allowance must not bind before those do.
            let own = rules.reduce(0) { $0 + max(0, $1.pendingMinutes ?? $1.minutes) }
            groups.append(LimitGroup(id: Self.appsGroupID, name: LimitGroup.appsName, minutes: min(24 * 60, max(30, own))))
        }
        var shared: [LimitGroup] = []
        for category in selection.categoryTokens {
            shared.append(LimitGroup(id: try Self.stableID("category", category), name: "", category: category))
        }
        shared.sort { $0.id.uuidString < $1.id.uuidString }
        if !selection.webDomainTokens.isEmpty {
            shared.append(LimitGroup(id: Self.websitesGroupID, name: LimitGroup.websitesName, sites: selection.webDomainTokens))
        }
        for var group in shared {
            group.minutes = budget
            if let pendingBudget, let budgetAt {
                group.pendingMinutes = pendingBudget
                group.pendingAt = budgetAt
            }
            groups.append(group)
        }
    }

    /// A UUID derived from a token, identical in every process.
    private static func stableID<T: Encodable>(_ kind: String, _ token: T) throws -> UUID {
        let encoded = try JSONEncoder().encode(token)
        let seed = Data(kind.utf8) + encoded
        var bytes = Array(SHA256.hash(data: seed).prefix(16))
        bytes[6] = bytes[6] & 0x0F | 0x50
        bytes[8] = bytes[8] & 0x3F | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    var isConfigured: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    func scheduled(at now: Date) -> Bool {
        schedule && withinSchedule(now, start: start, end: end)
    }

    /// The earliest queued removal, loosening or end of a held limit.
    var nextChange: Date? {
        (rules.flatMap { [$0.removeAt, $0.pendingAt, $0.heldUntil] } + groups.flatMap { [$0.removeAt, $0.pendingAt] })
            .compactMap { $0 }.min()
    }

    // MARK: Lookup

    func group(_ id: UUID) -> LimitGroup? { groups.first { $0.id == id } }
    func rule(for token: ApplicationToken) -> AppRule? { rules.first { $0.token == token } }
    func group(for category: ActivityCategoryToken) -> LimitGroup? { groups.first { $0.category == category } }
    func group(for site: WebDomainToken) -> LimitGroup? { groups.first { $0.sites.contains(site) } }
    /// Apps spending `group`'s allowance now.
    func members(of group: LimitGroup) -> [AppRule] { rules.filter { $0.groupID == group.id } }

    // MARK: Allowances

    /// The app's own daily cap before extra time: the stricter of its own limit and a held limit.
    /// Nil when only its group limits it.
    func cap(of rule: AppRule) -> Int? {
        [rule.minutes >= 0 ? rule.minutes : nil, rule.heldMinutes].compactMap { $0 }.min()
    }

    /// Today's allowance for an app rule or group id, including purchases. Nil when the app has neither a
    /// limit of its own nor a held one, or the id is unknown.
    func limit(for id: UUID, on day: Day) -> Int? {
        if let rule = rules.first(where: { $0.id == id }) {
            return cap(of: rule).map { $0 + day.extra[id, default: 0] }
        }
        return group(id).map { $0.minutes + day.extra[id, default: 0] }
    }

    /// Minutes spent today against an app rule or group id.
    func used(_ id: UUID, on day: Day) -> Int { day.minutes(for: id) }

    /// One purchase covers every applicable cap when either is exhausted.
    func purchaseTarget(_ id: UUID, on day: Day) -> (scope: UUID, group: UUID?)? {
        if let rule = rules.first(where: { $0.id == id }) {
            guard blocked(rule, on: day), group(rule.groupID) != nil else { return nil }
            return cap(of: rule) == nil ? (rule.groupID, nil) : (id, rule.groupID)
        }
        return exhausted(id, on: day) ? (id, nil) : nil
    }

    /// Whether this app's own allowance or this group's allowance is spent. Extra time is bought per such scope.
    func exhausted(_ id: UUID, on day: Day) -> Bool {
        limit(for: id, on: day).map { used(id, on: day) >= $0 } ?? false
    }

    /// An app needs time left in both its own allowance and its group's.
    func blocked(_ rule: AppRule, on day: Day) -> Bool {
        exhausted(rule.id, on: day) || exhausted(rule.groupID, on: day)
    }

    // MARK: Editing

    /// What the user edits: queued limits become the values to keep and pending removals are left out, so
    /// saving an untouched draft keeps every queue while choosing an item again cancels its removal. Held
    /// limits stay for display; `revise` ignores them and works from the saved plan.
    var draft: Plan {
        var plan = self
        plan.selection.applicationTokens.subtract(rules.filter { $0.removeAt != nil }.map(\.token))
        plan.selection.categoryTokens.subtract(groups.filter { $0.removeAt != nil }.compactMap(\.category))
        plan.rules = rules.filter { $0.removeAt == nil }.map { rule in
            var rule = rule
            rule.minutes = rule.pendingMinutes ?? rule.minutes
            rule.pendingMinutes = nil
            rule.pendingAt = nil
            return rule
        }
        plan.groups = groups.filter { $0.removeAt == nil }.map { group in
            var group = group
            group.minutes = group.pendingMinutes ?? group.minutes
            group.pendingMinutes = nil
            group.pendingAt = nil
            return group
        }
        plan.syncGroups()
        return plan
    }

    /// Fits groups and rules to `selection`. Chosen apps keep their rule and group. Each chosen category gets its
    /// own group, and websites without a group join "Websites". New apps and apps whose group is gone are
    /// placed by `home(forNew:)`; apps picked together land together. Empty custom groups stay so apps can be moved in.
    mutating func syncGroups() {
        let apps = selection.applicationTokens, categories = selection.categoryTokens, sites = selection.webDomainTokens
        rules.removeAll { !apps.contains($0.token) }

        var covered = Set<ActivityCategoryToken>()
        groups = groups.filter { group in
            guard let category = group.category else { return true }
            return categories.contains(category) && covered.insert(category).inserted
        }
        for category in categories where !covered.contains(category) {
            groups.append(LimitGroup(name: "", category: category))
        }

        let hadSites = Set(groups.filter { !$0.sites.isEmpty }.map(\.id))
        var placed = Set<WebDomainToken>()
        for index in groups.indices {
            groups[index].sites = groups[index].sites.intersection(sites).subtracting(placed)
            placed.formUnion(groups[index].sites)
        }
        let unplaced = sites.subtracting(placed)
        if !unplaced.isEmpty {
            let index = websitesGroupIndex()
            groups[index].sites.formUnion(unplaced)
        }
        // A websites group whose last site was deselected served no one else. Dropping it before placing
        // apps keeps it from looking like an empty group waiting for apps.
        let members = rules
        groups.removeAll { group in
            hadSites.contains(group.id) && group.sites.isEmpty && group.category == nil
                && !members.contains { $0.groupID == group.id }
        }

        let ids = Set(groups.map(\.id))
        var orphanHome: UUID?
        for index in rules.indices where !ids.contains(rules[index].groupID) {
            if orphanHome == nil { orphanHome = home(forNew: false) }
            rules[index].groupID = orphanHome!
        }
        var newHome: UUID?
        for token in apps where !rules.contains(where: { $0.token == token }) {
            if newHome == nil { newHome = home(forNew: true) }
            rules.append(AppRule(token: token, minutes: -1, groupID: newHome!))
        }
    }

    /// Groups for hand-picked apps, as opposed to an Apple category or websites.
    private func customGroups(excluding id: UUID? = nil) -> [LimitGroup] {
        groups.filter { $0.id != id && $0.removeAt == nil && $0.category == nil && $0.sites.isEmpty }
    }

    /// Where a deleted group's apps would go: the only other group for hand-picked apps, else "My apps".
    /// Nil when "My apps" would be created for them.
    func fallbackGroup(excluding id: UUID) -> LimitGroup? {
        let custom = customGroups(excluding: id)
        return custom.count == 1 ? custom[0] : custom.first { $0.name == LimitGroup.appsName }
    }

    /// The group for apps without one. Tokens never say which app they are, so this only reads the plan's
    /// shape: the only group for hand-picked apps; for new picks, the newest such group the user has not filled
    /// yet; otherwise "My apps", created when missing.
    private mutating func home(forNew: Bool) -> UUID {
        let custom = customGroups()
        if custom.count == 1 { return custom[0].id }
        if forNew, let empty = custom.last(where: { group in
            group.name != LimitGroup.appsName && !rules.contains { $0.groupID == group.id }
        }) {
            return empty.id
        }
        return appsGroupID()
    }

    /// Removes a group from a draft, whatever it holds. Its websites and category leave the selection, so
    /// nothing recreates the group, and its apps move to `fallbackGroup(excluding:)`. Deleting the last group
    /// leaves an empty plan, which `revise` accepts.
    mutating func deleteGroup(_ id: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        let group = groups.remove(at: index)
        selection.webDomainTokens.subtract(group.sites)
        if let category = group.category { selection.categoryTokens.remove(category) }
        syncGroups()
    }

    private mutating func appsGroupID() -> UUID {
        if let group = groups.first(where: { $0.removeAt == nil && $0.category == nil && $0.name == LimitGroup.appsName }) {
            return group.id
        }
        let group = LimitGroup(id: groups.contains { $0.id == Self.appsGroupID } ? UUID() : Self.appsGroupID,
                               name: LimitGroup.appsName)
        groups.append(group)
        return group.id
    }

    private mutating func websitesGroupIndex() -> Int {
        if let index = groups.firstIndex(where: { $0.removeAt == nil && $0.category == nil && $0.name == LimitGroup.websitesName }) {
            return index
        }
        groups.append(LimitGroup(id: groups.contains { $0.id == Self.websitesGroupID } ? UUID() : Self.websitesGroupID,
                                 name: LimitGroup.websitesName))
        return groups.count - 1
    }

    // MARK: Moves

    /// The daily cap on one app from its own limit and its group, before extra time. Holds compare these base
    /// caps: extra time ends at the overnight reset, and a hold may outlast it. Extra time bought for the app raises its
    /// held limit as it does its own; extra time bought for a group stays with that group.
    private static func appCap(own: Int, group: Int?) -> Int? {
        [own >= 0 ? own : nil, group].compactMap { $0 }.min()
    }

    /// The loosest cap the app reaches within a day in `group`, once queued loosenings apply.
    private static func eventualCap(_ rule: AppRule, in group: LimitGroup?) -> Int? {
        appCap(own: rule.pendingMinutes ?? rule.minutes, group: group.map { $0.pendingMinutes ?? $0.minutes })
    }

    /// Moves an app now. When its cap in `from` was stricter than any it reaches in `to` within the day, that cap
    /// is held until `until`. A running hold that is stricter still is kept and, when this move needs a hold too,
    /// lasts until the later end, so moving back and forth never shortens it.
    private static func relocate(_ rule: inout AppRule, from: LimitGroup?, to: LimitGroup, until: Date) {
        let before = appCap(own: rule.minutes, group: from?.minutes)
        rule.groupID = to.id
        if let before, before < eventualCap(rule, in: to) ?? .max {
            rule.heldMinutes = min(before, rule.heldMinutes ?? .max)
            rule.heldUntil = max(until, rule.heldUntil ?? until)
        }
    }

    /// Drops a hold that no longer binds. A held limit at least as strict as the app's own limit, lasting at least
    /// as long as that limit's queued loosening, already covers it, so the loosening applies now: an app with
    /// 5 minutes of its own moved to a group without one shows only "5 min kept" for the day.
    private static func tidyHold(_ rule: inout AppRule, in group: LimitGroup?) {
        guard let held = rule.heldMinutes, rule.heldUntil != nil else {
            rule.heldMinutes = nil
            rule.heldUntil = nil
            return
        }
        if let cap = eventualCap(rule, in: group), held >= cap {
            rule.heldMinutes = nil
            rule.heldUntil = nil
            return
        }
        if let pending = rule.pendingMinutes, let at = rule.pendingAt, let until = rule.heldUntil,
           rule.minutes >= 0, held <= rule.minutes, until >= at {
            rule.minutes = pending
            rule.pendingMinutes = nil
            rule.pendingAt = nil
        }
    }

    // MARK: Saving

    /// Adopts an edited plan, usually built from `draft`. Groups match by id, or by category so choosing a
    /// leaving category again cancels its removal; rules match by token. Names, new groups, new apps, added
    /// sites, tighter limits and moves apply now; a move keeps the app's stricter previous cap for a day (see
    /// `relocate`), against the app's usage so far today. Looser limits and removals of apps and categories
    /// wait a day. Deselected websites leave at once. Groups left without members are dropped, and the plan
    /// may end up empty.
    mutating func revise(to new: Plan, at now: Date) {
        let due = now.addingTimeInterval(Self.delay)
        var draft = new
        draft.syncGroups()

        var ids: [UUID: UUID] = [:]
        var kept = Set<UUID>()
        var revisedGroups: [LimitGroup] = []
        for wanted in draft.groups {
            let match = groups.first { $0.id == wanted.id && !kept.contains($0.id) }
                ?? wanted.category.flatMap { category in groups.first { $0.category == category && !kept.contains($0.id) } }
            if var group = match {
                kept.insert(group.id)
                group.removeAt = nil
                group.name = wanted.name
                group.sites = wanted.sites
                if wanted.minutes != group.minutes || wanted.pendingMinutes != group.pendingMinutes {
                    group.limit(wanted.minutes, due: due)
                }
                ids[wanted.id] = group.id
                revisedGroups.append(group)
            } else {
                let taken = groups.contains { $0.id == wanted.id } || revisedGroups.contains { $0.id == wanted.id }
                let group = LimitGroup(id: taken ? UUID() : wanted.id, name: wanted.name, minutes: max(0, wanted.minutes),
                                       category: wanted.category, sites: wanted.sites)
                ids[wanted.id] = group.id
                revisedGroups.append(group)
            }
        }
        for var group in groups where !kept.contains(group.id) {
            group.sites = []
            if group.removeAt == nil { group.removeAt = due }
            revisedGroups.append(group)
        }

        var revisedRules: [AppRule] = []
        for var rule in rules {
            if let wanted = draft.rules.first(where: { $0.token == rule.token }) {
                let from = group(rule.groupID)
                rule.removeAt = nil
                if wanted.minutes != rule.minutes || wanted.pendingMinutes != rule.pendingMinutes {
                    rule.limit(wanted.minutes, due: due)
                }
                let target = ids[wanted.groupID] ?? wanted.groupID
                // Own limits only tighten now, so `minutes` still bounds the cap in force before this save.
                if target != rule.groupID, let to = revisedGroups.first(where: { $0.id == target }) {
                    Self.relocate(&rule, from: from, to: to, until: due)
                }
                Self.tidyHold(&rule, in: revisedGroups.first { $0.id == rule.groupID })
            } else if rule.removeAt == nil {
                rule.removeAt = due
            }
            revisedRules.append(rule)
        }
        for wanted in draft.rules where !revisedRules.contains(where: { $0.token == wanted.token }) {
            let taken = revisedRules.contains { $0.id == wanted.id }
            revisedRules.append(AppRule(id: taken ? UUID() : wanted.id, token: wanted.token, minutes: max(-1, wanted.minutes),
                                        groupID: ids[wanted.groupID] ?? wanted.groupID))
        }

        selection = draft.selection
        selection.applicationTokens.formUnion(revisedRules.map(\.token))
        selection.categoryTokens.formUnion(revisedGroups.compactMap(\.category))
        rules = revisedRules
        groups = revisedGroups
        dropEmptyGroups()
        if Self.costs.contains(draft.costPerMinute) { costPerMinute = draft.costPerMinute }
        schedule = draft.schedule
        start = draft.start
        end = draft.end
        adultFilter = draft.adultFilter
        onboarded = true
    }

    /// Applies queued removals and loosenings and ends held limits that are due. Returns whether anything changed.
    mutating func settle(at now: Date) -> Bool {
        let before = self
        func due(_ date: Date?) -> Bool { date.map { $0 <= now } ?? false }
        for index in rules.indices {
            if due(rules[index].pendingAt), let minutes = rules[index].pendingMinutes {
                rules[index].minutes = minutes
                rules[index].pendingMinutes = nil
                rules[index].pendingAt = nil
            }
            if due(rules[index].heldUntil) {
                rules[index].heldMinutes = nil
                rules[index].heldUntil = nil
            }
        }
        for index in groups.indices {
            if due(groups[index].pendingAt), let minutes = groups[index].pendingMinutes {
                groups[index].minutes = minutes
                groups[index].pendingMinutes = nil
                groups[index].pendingAt = nil
            }
        }
        selection.applicationTokens.subtract(rules.filter { due($0.removeAt) }.map(\.token))
        rules.removeAll { due($0.removeAt) }
        let leaving = groups.filter { due($0.removeAt) }
        if !leaving.isEmpty {
            selection.categoryTokens.subtract(leaving.compactMap(\.category))
            groups.removeAll { due($0.removeAt) }
            // Apps that stayed in a removed group had a day's notice; they find a new home.
            syncGroups()
        }
        dropEmptyGroups()
        return self != before
    }

    /// Nothing points at an empty group, so dropping it cannot loosen any limit.
    private mutating func dropEmptyGroups() {
        let members = rules
        groups.removeAll { group in
            group.category == nil && group.sites.isEmpty && !members.contains { $0.groupID == group.id }
        }
    }
}
