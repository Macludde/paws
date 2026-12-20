import Foundation

struct Day: Codable {
    let date: Date
    var focus = 0
    /// Energy spent on extra minutes.
    var spent = 0
    var energy: Int { max(0, 100 - spent) }
    /// Minutes per app rule id, reported at quarters of that app's own or held allowance (its group's when it has neither).
    fileprivate(set) var apps: [UUID: Int] = [:]
    /// Minutes per group id, reported at quarters of the group's allowance.
    fileprivate(set) var groups: [UUID: Int] = [:]
    /// Extra minutes bought today per app rule or group id.
    var extra: [UUID: Int] = [:]
    /// Minutes tracked before groups existed, so older history keeps its totals.
    private var legacy = 0

    /// Minutes tracked today for one app rule or group id.
    func minutes(for id: UUID) -> Int {
        apps[id] ?? groups[id] ?? 0
    }

    /// Every app belongs to a group, so group minutes cover everything tracked.
    var total: Int { max(legacy, groups.values.reduce(0, +)) }

    init(date: Date) { self.date = date }

    private enum CodingKeys: String, CodingKey {
        case date, focus, spent, apps, groups, extra, legacy
    }

    private enum LegacyKeys: String, CodingKey {
        case used, bonusUsed
    }

    // Days written before groups lack the newer keys and counted a shared budget and pooled extra time.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decode(Date.self, forKey: .date)
        focus = try container.decodeIfPresent(Int.self, forKey: .focus) ?? 0
        spent = try container.decodeIfPresent(Int.self, forKey: .spent) ?? 0
        apps = try container.decodeIfPresent([UUID: Int].self, forKey: .apps) ?? [:]
        groups = try container.decodeIfPresent([UUID: Int].self, forKey: .groups) ?? [:]
        extra = try container.decodeIfPresent([UUID: Int].self, forKey: .extra) ?? [:]
        if let legacy = try container.decodeIfPresent(Int.self, forKey: .legacy) {
            self.legacy = legacy
        } else {
            let old = try decoder.container(keyedBy: LegacyKeys.self)
            legacy = try (old.decodeIfPresent(Int.self, forKey: .used) ?? 0) + (old.decodeIfPresent(Int.self, forKey: .bonusUsed) ?? 0)
                + apps.values.reduce(0, +)
        }
    }
}

struct Session: Codable {
    let end: Date
    let minutes: Int
}

struct Pasture: Codable {
    static let purchaseOptions = [1, 5, 10, 15, 20]
    static let purchaseRates = [2, 3, 5, 10, 0]
    private var days: [Day] = []
    var session: Session?
    var emergency: EmergencyBreak?
    private(set) var hay = 0

    func week(at now: Date) -> [Day] {
        let calendar = Calendar.current
        let today = AllowanceDay.key(at: now)
        return (-6...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            return days.first { calendar.isDate($0.date, inSameDayAs: date) } ?? Day(date: date)
        }
    }

    mutating func settle(at now: Date) {
        if let emergency, emergency.end <= now { self.emergency = nil }
        if let session, session.end <= now {
            self.session = nil
            hay += session.minutes / 15
            update(day: AllowanceDay.key(at: session.end)) { $0.focus += session.minutes }
        }
        if days.count > 7 { days = week(at: now) }
    }

    private mutating func update(day date: Date, _ change: (inout Day) -> Void) {
        if let index = days.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) {
            change(&days[index])
        } else {
            var day = Day(date: Calendar.current.startOfDay(for: date))
            change(&day)
            days.append(day)
        }
    }

    // Events carry cumulative minutes, so replay and out-of-order delivery are harmless.
    mutating func record(app id: UUID, minutes: Int, at now: Date) {
        update(day: AllowanceDay.key(at: now)) { $0.apps[id] = max($0.apps[id] ?? 0, minutes) }
    }

    mutating func record(group id: UUID, minutes: Int, at now: Date) {
        update(day: AllowanceDay.key(at: now)) { $0.groups[id] = max($0.groups[id] ?? 0, minutes) }
    }

    func today(at now: Date) -> Day {
        let key = AllowanceDay.key(at: now)
        return days.first { Calendar.current.isDate($0.date, inSameDayAs: key) } ?? Day(date: key)
    }

    /// One debit even when both the app and its group receive today's minutes.
    mutating func buy(minutes: Int, rate: Int, for id: UUID, group: UUID? = nil, at now: Date) -> Bool {
        guard Self.purchaseRates.contains(rate), rate > 0, Self.purchaseOptions.contains(minutes),
              minutes * rate <= today(at: now).energy else { return false }
        update(day: AllowanceDay.key(at: now)) {
            $0.spent += minutes * rate
            $0.extra[id, default: 0] += minutes
            if let group, group != id { $0.extra[group, default: 0] += minutes }
        }
        return true
    }

    mutating func refundPurchase(since day: Day) {
        update(day: day.date) {
            $0.spent = day.spent
            $0.extra = day.extra
        }
    }
}

func withinSchedule(_ now: Date, start: Int, end: Int) -> Bool {
    let calendar = Calendar.current
    let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
    return start <= end ? (start..<end).contains(minute) : minute >= start || minute < end
}
