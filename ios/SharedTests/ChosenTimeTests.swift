import XCTest

@testable import AlmucantarShared

final class ChosenTimeTests: XCTestCase {
    private let vienna = PlaceTime.calendar(TimeZone(identifier: "Europe/Vienna")!)
    /// 2026-10-24T15:30 in Vienna (CEST), the day before the end of the daylight saving time.
    private let now = Date(timeIntervalSince1970: 1_792_848_600)

    private func time(_ chosen: ChosenTime, _ now: Date? = nil) -> Double { chosen.time(now: now ?? self.now, calendar: vienna) }

    func testNowIsTheTimeOfTheClock() {
        XCTAssertTrue(ChosenTime().isNow)
        XCTAssertEqual(time(ChosenTime()), now.timeIntervalSince1970)
    }

    func testAChosenTimeStaysWhenMidnightPasses() {
        let morning = 1_792_814_400.0
        for days in [0.0, -100, 190] {
            let t = morning + days * 86400
            let chosen = ChosenTime(t, calendar: vienna)
            XCTAssertFalse(chosen.isNow)
            XCTAssertEqual(time(chosen), t)
            XCTAssertEqual(time(chosen, now.addingTimeInterval(12 * 3600)), t, "the clock passed midnight")
        }
    }

    func testAnotherDayKeepsTheTimeOfTheClock() {
        var chosen = ChosenTime()
        // One step later and one step earlier, as the keys and VoiceOver do it.
        chosen.selectDay(now.timeIntervalSince1970 + 86400, now: now, calendar: vienna, limitDays: 183)
        // The day after has 25 hours: 15:30 CET is 14:30 UTC.
        XCTAssertEqual(time(chosen), now.timeIntervalSince1970 + 25 * 3600)
        chosen.selectDay(time(chosen) - 86400, now: now, calendar: vienna, limitDays: 183)
        XCTAssertTrue(chosen.isNow, "today at the time of the clock is now")
        chosen.selectDay(now.timeIntervalSince1970 - 86400, now: now, calendar: vienna, limitDays: 183)
        XCTAssertEqual(time(chosen), now.timeIntervalSince1970 - 86400)
    }

    func testAStepOfADayIsOneDayAtEachTimeOfTheDay() {
        for hour in [0.0, 6, 12, 18, 23] {
            let start = 1_781_992_800.0 + hour * 3600
            for step in [-1.0, 1, 30] {
                var chosen = ChosenTime(start, calendar: vienna)
                chosen.selectDay(start + step * 86400, now: Date(timeIntervalSince1970: start), calendar: vienna, limitDays: 183)
                XCTAssertEqual(time(chosen), start + step * 86400, "\(hour) h, \(step) days")
            }
        }
    }

    func testTheDaysHaveALimit() {
        var chosen = ChosenTime(now.timeIntervalSince1970, calendar: vienna)
        chosen.selectDay(now.timeIntervalSince1970 + 400 * 86400, now: now, calendar: vienna, limitDays: 183)
        XCTAssertEqual(time(chosen), now.timeIntervalSince1970 + 183 * 86400)
    }
}
