import Almucantar
import XCTest

@testable import SonnseiteApp

final class YearAtMarkTests: XCTestCase {
    private let vienna = Observer(latitudeDeg: 48.2082, longitudeDeg: 16.3738)
    private let zone = TimeZone(identifier: "Europe/Vienna")!
    /// 20 December 2026, 12:00 in Vienna.
    private let now = 1_797_764_400.0

    private func year(_ azimuth: Double, _ altitude: Double) -> YearAtMark {
        YearAtMark.compute(
            observer: vienna, mark: Horizontal(azimuthDeg: azimuth, altitudeDeg: altitude), now: now, timeZone: zone)
    }

    private func utc(_ year: Int, _ month: Int, _ day: Int) -> Double {
        PlaceTime.calendar(zone).date(from: DateComponents(year: year, month: month, day: day, hour: 13))!.timeIntervalSince1970
    }

    func testTheSummerIsBetweenTheTwoDates() throws {
        let y = year(180, 41.8)
        // The dates are the ones of this mark: about the two equinoxes, the next one first.
        XCTAssertEqual(y.dates.count, 2)
        XCTAssertEqual(try XCTUnwrap(y.dates.first), utc(2027, 3, 21), accuracy: 2 * 86400)
        XCTAssertEqual(try XCTUnwrap(y.dates.last), utc(2027, 9, 23), accuracy: 2 * 86400)
        XCTAssertEqual(y.altitudes.count, 122)
        XCTAssertEqual(y.altitudes.compactMap { $0 }.max()!, 65.2, accuracy: 0.3)
        XCTAssertTrue(y.answer.hasPrefix("The sun is above your mark from "), y.answer)
        XCTAssertTrue(y.buttonTitle(utc(2027, 3, 21)).hasPrefix("Show "), y.buttonTitle(utc(2027, 3, 21)))
    }

    func testAMarkThatTheSunNeverCrosses() {
        XCTAssertEqual(year(180, 70).answer, "The sun never gets this high in this direction.")
        XCTAssertEqual(year(180, 10).answer, "The sun is above your mark on every day of the year.")
    }

    func testTheDirectionInWords() {
        XCTAssertEqual(year(250, 20).direction, "Looking west-southwest, 20° up")
        XCTAssertEqual(year(359, -2).direction, "Looking north, 2° down")
    }

    func testTheBubble() throws {
        // The sun is in the south at about 11:52, 18.4° high.
        let sun = try XCTUnwrap(
            findAzimuthTimes(observer: vienna, azimuthDeg: 180, startUtc: now - 43200, endUtc: now + 43200).first)
        func text(_ crossing: AzimuthCrossing?, _ altitude: Double?, _ rough: Double? = nil) -> String {
            let mark = altitude.map { Horizontal(azimuthDeg: 180, altitudeDeg: $0) }
            let t = MarkText(crossing, mark: mark, timeZone: zone, roughMinutes: rough)
            return t.title + "|" + t.detail
        }
        let time = PlaceTime.time(sun.unixUtc, zone)
        XCTAssertEqual(text(sun, 15), time + "|sun above your mark")
        XCTAssertEqual(text(sun, 22), time + "|sun below your mark")
        XCTAssertEqual(text(sun, sun.sun.altitudeDeg + 0.2), time + "|sun at your mark")
        for (terrain, detail) in [(25.0, "sun behind the mountains"), (5, "sun above your mark"), (.nan, "sun above your mark")] {
            let mark = MarkText(
                sun, mark: Horizontal(azimuthDeg: 180, altitudeDeg: 15), timeZone: zone, roughMinutes: nil, terrainDeg: terrain)
            XCTAssertEqual(mark.detail, detail)
        }
        // The text of 11:50 depends on the region of the simulator.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let midnight = calendar.startOfDay(for: Date(timeIntervalSince1970: sun.unixUtc)).timeIntervalSince1970
        let about = "about " + PlaceTime.time(midnight + (11 * 60 + 50) * 60, zone)
        XCTAssertEqual(text(sun, 15, 41), about + "|41 min either way")
        XCTAssertEqual(text(sun, 15, 200), about + "|the compass is too rough")
        // Behind the mountains, the error of the time says nothing.
        let hidden = MarkText(sun, mark: Horizontal(azimuthDeg: 180, altitudeDeg: 15), timeZone: zone, roughMinutes: 41, terrainDeg: 25)
        XCTAssertEqual(hidden.title + "|" + hidden.detail, about + "|sun behind the mountains")
        XCTAssertEqual(text(nil, 15), "No sun here|on this day")
        XCTAssertEqual(text(nil, nil), "Aim lower|at a place that the sun can reach")
    }

    func testTheSpeedOfTheSun() throws {
        // At noon in winter the sun goes about 0.24° of azimuth per minute in Vienna.
        XCTAssertEqual(try XCTUnwrap(SunSpeed.minutesPerDeg(unixUtc: now, observer: vienna)), 4.1, accuracy: 0.6)
        XCTAssertNil(SunSpeed.minutesPerDeg(unixUtc: now + 12 * 3600, observer: vienna))
    }

    func testTheYearBandIsLongInSummer() throws {
        let band = YearBand(observer: vienna, now: Date(timeIntervalSince1970: now), calendar: PlaceTime.calendar(zone))
        XCTAssertEqual(try XCTUnwrap(band.lengths.max()), 16.1 / 24, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(band.lengths.min()), 8.35 / 24, accuracy: 0.01)
        XCTAssertEqual(band.marks.count, 4)
    }
}
