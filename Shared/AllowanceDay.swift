import Foundation

/// Usage and history retain their existing midnight *labels*. Only convert wall-clock
/// instants to a label, never a stored date. Use local clock components, not three elapsed
/// hours: the clock can skip or repeat an hour overnight.
enum AllowanceDay {
    static let resetHour = 3

    static func key(at now: Date, calendar: Calendar = .current) -> Date {
        let date = calendar.startOfDay(for: now)
        guard calendar.component(.hour, from: now) < resetHour else { return date }
        return calendar.date(byAdding: .day, value: -1, to: date) ?? date
    }

    static func contains(_ key: Date, at now: Date) -> Bool {
        Calendar.current.isDate(key, inSameDayAs: Self.key(at: now))
    }
}

/// A 10-minute pause of daily limits approved by the Quiet Pass PIN.
struct EmergencyBreak: Codable, Equatable {
    private static let duration: TimeInterval = 10 * 60
    let end: Date

    init(start: Date) { end = start.addingTimeInterval(Self.duration) }

    func active(at now: Date) -> Bool {
        let remaining = end.timeIntervalSince(now)
        return remaining > 0 && remaining <= Self.duration
    }
}
