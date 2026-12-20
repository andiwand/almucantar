import Almucantar
import XCTest

@testable import SternstundeApp

final class RingPickerTests: XCTestCase {
    private func hit(_ star: Int, _ offDeg: Double, mag: Double = 2, hidden: Bool = false) -> Hit {
        Hit(target: .star(star), at: .zero, mag: mag, hidden: hidden, offDeg: offDeg)
    }

    private func update(_ ring: inout RingPicker, _ hits: Hit...) -> Target? {
        ring.update(hits, radiusDeg: 5)
        return ring.target
    }

    func testTheRadiusFollowsTheShorterFieldOfView() {
        XCTAssertEqual(RingPicker.radiusDeg(fovDeg: 90), 5)
        XCTAssertEqual(RingPicker.radiusDeg(fovDeg: 25), 2, accuracy: 1e-9)
    }

    func testTheNameStaysUntilTheObjectIsClearlyOutside() {
        var ring = RingPicker()
        XCTAssertNil(update(&ring, hit(1, 5.1)), "it is not in the ring yet")
        XCTAssertEqual(update(&ring, hit(1, 4.9)), .star(1))
        XCTAssertEqual(update(&ring, hit(1, 6.9)), .star(1), "it left the ring only a little")
        XCTAssertNil(update(&ring, hit(1, 7.1)))
    }

    /// The same data as on Android and in the PWA.
    func testABrighterStarWinsButTheOneInTheRingStays() {
        let (a, b) = (hit(1, 2.0, mag: 2.8), hit(2, 2.6, mag: 1.7))
        XCTAssertEqual(RingPicker.score(a, radiusDeg: 5), 0.904, accuracy: 1e-9)
        XCTAssertEqual(RingPicker.score(b, radiusDeg: 5), 0.826, accuracy: 1e-9)
        var ring = RingPicker()
        XCTAssertEqual(update(&ring, a, b), .star(2))
        ring = RingPicker()
        XCTAssertEqual(update(&ring, a), .star(1))
        XCTAssertEqual(update(&ring, a, b), .star(1), "the difference is below 0.25")
        XCTAssertEqual(update(&ring, a, hit(2, 0.5, mag: 1.7)), .star(2))
    }

    func testTheMagnitudeHasLimitsAndAHiddenObjectNeverWins() {
        XCTAssertEqual(RingPicker.score(hit(1, 0, mag: -26), radiusDeg: 5), -0.54, accuracy: 1e-9)
        XCTAssertEqual(RingPicker.score(hit(1, 0, mag: 9), radiusDeg: 5), 1.08, accuracy: 1e-9)
        var ring = RingPicker()
        XCTAssertNil(update(&ring, hit(2, 0, mag: 0, hidden: true)))
    }
}

final class NightTests: XCTestCase {
    private let vienna = Observer(latitudeDeg: 48.2082, longitudeDeg: 16.3738)
    private let zone = TimeZone(identifier: "Europe/Vienna")!
    /// 18 December 2026, 21:30 in Vienna.
    private let evening = 1_797_625_800.0
    private static let stars: StarData = {
        let url = Bundle(for: NightTests.self).url(forResource: "stars", withExtension: "json")!
        return try! StarData.decode(Data(contentsOf: url))
    }()

    func testTheRingTakesOnlyBrightStarsWithANameAndTheBodies() throws {
        let data = Self.stars
        func takes(_ t: Target) -> Bool { RingPicker.takes(t, data) }
        XCTAssertTrue(takes(.star(try XCTUnwrap(data.index(of: "Rigel")))))
        XCTAssertTrue([.planet(.uranus), .moon, .sun, .galacticCenter].allSatisfy(takes))
        XCTAssertFalse(takes(.constellation(0)))
        XCTAssertFalse(takes(.star(try XCTUnwrap((0..<data.count).first { data.names[$0] == nil }))))
        XCTAssertFalse(takes(.star(try XCTUnwrap((0..<data.count).first { data.names[$0] != nil && data.mag[$0] > 4.5 }))))
    }

    func testTheNightGoesFromDuskToDawn() throws {
        let night = Night.around(evening, observer: vienna, timeZone: zone)
        XCTAssertEqual(night.start, night.dusk)
        // The evening is 21:30, and the dusk is at 16:01. A text of the time depends on the region of the simulator.
        XCTAssertEqual(night.start, evening - (5 * 60 + 29) * 60, accuracy: 60)
        XCTAssertEqual(try XCTUnwrap(night.dawn), evening + 10.18 * 3600, accuracy: 300)
        XCTAssertEqual(night.midnight, evening + 2.5 * 3600, accuracy: 1)
    }

    func testTheDayHasTheNightAfterIt() throws {
        // 14:00: the strip goes from the next dusk to the dawn after it.
        let night = Night.around(evening - 7.5 * 3600, observer: vienna, timeZone: zone)
        XCTAssertEqual(night.start, evening - 5.48 * 3600, accuracy: 300)
        XCTAssertEqual(night.start, night.dusk)
        XCTAssertEqual(night.end, night.dawn)
        XCTAssertTrue(night.contains(evening - 7.5 * 3600))
        XCTAssertEqual(night.midnight, evening + 2.5 * 3600, accuracy: 1)
    }

    func testThePolarNightGoesFromNoonToNoon() {
        let night = Night.around(evening, observer: Observer(latitudeDeg: 78.2, longitudeDeg: 15.6), timeZone: zone)
        XCTAssertNil(night.dusk)
        XCTAssertEqual(night.end - night.start, 86400)
        XCTAssertEqual(night.start, evening - 9.5 * 3600)
    }

    @MainActor
    func testTheStripStaysWhileTheTimeIsInIt() {
        let cache = NightCache()
        let day = cache.night(evening - 7.5 * 3600, observer: vienna, timeZone: zone)
        XCTAssertEqual(cache.night(evening, observer: vienna, timeZone: zone), day)
        XCTAssertNotEqual(cache.night(evening + 12 * 3600, observer: vienna, timeZone: zone), day)
    }

    func testTheYearOfBetelgeuse() throws {
        let star = Target.star(try XCTUnwrap(Self.stars.index(of: "Betelgeuse")))
        // At 21:30 it is the highest at the end of January or in February.
        let year = YearCurve.compute(star, now: evening, minuteOfDay: 1290, data: Self.stars, observer: vienna, timeZone: zone)
        let best = try XCTUnwrap(year.parts.indices.max { year.parts[$0] < year.parts[$1] })
        let day = (Double(best) / Double(year.parts.count - 1) - 0.5) * 366
        XCTAssertEqual(day, 45, accuracy: 15)
        XCTAssertEqual(year.marks.count, 4)
        XCTAssertTrue(YearCurve.compute(nil, now: evening, minuteOfDay: 0, data: Self.stars, observer: vienna, timeZone: zone).parts.isEmpty)
    }

    func testTheBestTimeOfBetelgeuse() throws {
        let night = Night.around(evening, observer: vienna, timeZone: zone)
        let star = Target.star(try XCTUnwrap(Self.stars.index(of: "Betelgeuse")))
        let curve = try NightCurve.compute(star, night: night, data: Self.stars, observer: vienna, profile: nil)
        XCTAssertEqual(curve.heights.count, NightCurve.steps + 1)
        let best = try XCTUnwrap(curve.best)
        XCTAssertEqual(best.altitudeDeg, 49.2, accuracy: 0.3)
        XCTAssertEqual(best.unixUtc, evening + 2.5 * 3600, accuracy: 900)
        XCTAssertLessThan(curve.heights[0], 0, "it rises after dusk")
        // The sun does not come up in the night.
        XCTAssertNil(try NightCurve.compute(.galacticCenter, night: night, data: Self.stars, observer: vienna, profile: nil).best)
    }

    func testTheWords() throws {
        let index = ConstellationIndex(Self.stars)
        let sky = try XCTUnwrap(SkyAt.compute(data: Self.stars, milkyWay: .create(), unixUtc: evening, observer: vienna))
        func words(_ name: String) throws -> String {
            StarWords.kind(.star(try XCTUnwrap(Self.stars.index(of: name))), Self.stars, index, sky)
        }
        XCTAssertEqual(try words("Betelgeuse"), "Red star in Orion")
        XCTAssertEqual(try words("Rigel"), "Blue star in Orion")
        XCTAssertEqual(StarWords.kind(.planet(.uranus), Self.stars, index, sky), "Planet, for binoculars")
        XCTAssertTrue(StarWords.row(.planet(.uranus), sky, up: true).hasSuffix(" up, for binoculars"))
        XCTAssertTrue(StarWords.row(.moon, sky, up: true).hasSuffix("% lit"))
        XCTAssertEqual(StarWords.row(.planet(.saturn), sky, up: true), "Southwest, three fists up")
        let times = RiseSet(rise: evening, set: evening + 3600, always: nil)
        XCTAssertEqual(StarWords.until(times, up: true, zone), "up until " + PlaceTime.time(evening + 3600, zone))
        XCTAssertEqual(StarWords.until(times, up: false, zone), "rises " + PlaceTime.time(evening, zone))
        let down = RiseSet(rise: nil, set: nil, always: false)
        XCTAssertEqual(StarWords.until(down, up: false, zone), "does not rise today")
        XCTAssertEqual(StarWords.untilAnswer(down, up: false, zone), "It does not rise today")
        XCTAssertEqual(StarWords.untilAnswer(times, up: true, zone), PlaceTime.time(evening + 3600, zone) + ", then it sets")
        XCTAssertEqual(StarWords.kind(.galacticCenter, Self.stars, index, sky), "In Sagittarius")
        XCTAssertEqual([-0.03, 0.2, 0.9, 1.5, 1.7].map(StarWords.color), ["Blue", "White", "Yellow", "Orange", "Red"])
        XCTAssertTrue(StarWords.moon(sky).hasPrefix("The moon is "))
        let unnamed = try XCTUnwrap((0..<Self.stars.count).first { Self.stars.names[$0] == nil })
        XCTAssertTrue(StarWords.title(.star(unnamed), Self.stars, index).hasPrefix("A star in "))
    }

    func testTheListHasTheHighestFirst() throws {
        let sky = try XCTUnwrap(SkyAt.compute(data: Self.stars, milkyWay: .create(), unixUtc: evening, observer: vienna))
        let heights = FindPanel.up(sky, Self.stars, profile: nil).map { $0.direction(sky).altitudeDeg }
        XCTAssertGreaterThan(heights.count, 5)
        XCTAssertEqual(heights, heights.sorted(by: >))
        XCTAssertGreaterThan(heights.last!, 0)
    }
}
