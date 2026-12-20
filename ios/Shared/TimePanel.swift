import Foundation

/// The selected time of the sky views. The day is an offset from today, and a nil minute is the time now. All
/// days and times are in the time zone of `calendar`, the time zone of the place. The strips change it.
enum TimePanel {
    /// The selected time in Unix seconds: now, or the wall clock time `minuteOfDay` on the day
    /// `dayOffset` days from today.
    static func time(now: Date, dayOffset: Double, minuteOfDay: Double?, calendar: Calendar) -> Double {
        if minuteOfDay == nil && dayOffset == 0 { return now.timeIntervalSince1970 }
        let components = calendar.dateComponents([.hour, .minute], from: now)
        let minute = minuteOfDay.map { Int($0) } ?? components.hour! * 60 + components.minute!
        let day = calendar.date(byAdding: .day, value: Int(dayOffset), to: now)!
        let start = calendar.startOfDay(for: day)
        // The wall clock time, not midnight + minutes: a day with a DST change has 23 or 25 hours.
        return (calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: start) ?? start)
            .timeIntervalSince1970
    }
}
