import Foundation

/// The time that the strips of the sky views choose. The day is a date and not an offset from today, so it stays
/// when midnight passes. All days and times are in the time zone of `calendar`, the time zone of the place.
struct ChosenTime: Equatable, Sendable {
    /// The year, the month, and the day, or nil for today.
    private(set) var day: DateComponents?
    /// The wall clock time, or nil for the one of now.
    private(set) var minuteOfDay: Int?

    /// Now: it follows the clock.
    init() {}

    init(_ unixUtc: Double, calendar: Calendar) {
        let date = Date(timeIntervalSince1970: unixUtc)
        day = calendar.dateComponents([.year, .month, .day], from: date)
        minuteOfDay = Self.minute(date, calendar)
    }

    var isNow: Bool { day == nil && minuteOfDay == nil }

    /// A time in the chosen day.
    func date(now: Date, calendar: Calendar) -> Date { day.flatMap { calendar.date(from: $0) } ?? now }

    /// The chosen time in Unix seconds.
    func time(now: Date, calendar: Calendar) -> Double {
        if isNow { return now.timeIntervalSince1970 }
        let minute = minuteOfDay ?? Self.minute(now, calendar)
        let start = calendar.startOfDay(for: date(now: now, calendar: calendar))
        // The wall clock time, not midnight + minutes: a day with a DST change has 23 or 25 hours.
        return (calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start) ?? start)
            .timeIntervalSince1970
    }

    /// Chooses another day at the same time of the day: the one with this time nearest to `unixUtc`, at most
    /// `limitDays` from today.
    mutating func selectDay(_ unixUtc: Double, now: Date, calendar: Calendar, limitDays: Int) {
        let minute = minuteOfDay ?? Self.minute(now, calendar)
        let near = Date(timeIntervalSince1970: unixUtc - Double(minute) * 60 + 43200)
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: near)).day ?? 0
        let offset = min(limitDays, max(-limitDays, days))
        let chosen = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        day = offset == 0 && minuteOfDay == nil ? nil : calendar.dateComponents([.year, .month, .day], from: chosen)
    }

    private static func minute(_ date: Date, _ calendar: Calendar) -> Int {
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        return clock.hour! * 60 + clock.minute!
    }
}
