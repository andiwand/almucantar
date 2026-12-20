import Almucantar
import XCTest

@testable import SternstundeApp

final class RingPickerTests: XCTestCase {
    private func hit(_ star: Int, _ offDeg: Double, mag: Double = 2, hidden: Bool = false) -> Hit {
        Hit(target: .star(star), at: .zero, mag: mag, hidden: hidden, offDeg: offDeg)
    }

    private func pick(_ current: Target?, _ hits: Hit...) -> Target? { RingPicker.pick(hits, current: current, radiusDeg: 5) }

    func testTheRadiusFollowsTheShorterFieldOfView() {
        XCTAssertEqual(RingPicker.radiusDeg(fovDeg: 90), 5)
        XCTAssertEqual(RingPicker.radiusDeg(fovDeg: 25), 2, accuracy: 1e-9)
    }

    func testTheNameStaysUntilTheObjectIsClearlyOutside() {
        XCTAssertNil(pick(nil, hit(1, 5.1)), "it is not in the ring yet")
        XCTAssertEqual(pick(nil, hit(1, 4.9)), .star(1))
        XCTAssertEqual(pick(.star(1), hit(1, 6.9)), .star(1), "it left the ring only a little")
        XCTAssertNil(pick(.star(1), hit(1, 7.1)))
    }

    /// The same data as on Android and in the PWA.
    func testABrighterStarWinsButTheOneInTheRingStays() {
        let (a, b) = (hit(1, 2.0, mag: 2.8), hit(2, 2.6, mag: 1.7))
        XCTAssertEqual(RingPicker.score(a, radiusDeg: 5), 0.904, accuracy: 1e-9)
        XCTAssertEqual(RingPicker.score(b, radiusDeg: 5), 0.826, accuracy: 1e-9)
        XCTAssertEqual(pick(nil, a, b), .star(2))
        XCTAssertEqual(pick(.star(1), a, b), .star(1), "the difference is below 0.25")
        XCTAssertEqual(pick(.star(1), a, hit(2, 0.5, mag: 1.7)), .star(2))
    }

    func testTheMagnitudeHasLimitsAndAHiddenObjectNeverWins() {
        XCTAssertEqual(RingPicker.score(hit(1, 0, mag: -26), radiusDeg: 5), -0.54, accuracy: 1e-9)
        XCTAssertEqual(RingPicker.score(hit(1, 0, mag: 9), radiusDeg: 5), 1.08, accuracy: 1e-9)
        XCTAssertNil(pick(nil, hit(2, 0, mag: 0, hidden: true)))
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
        XCTAssertTrue(StarWords.row(.planet(.uranus), Self.stars, sky, up: true).hasSuffix(" up, for binoculars"))
        XCTAssertTrue(StarWords.row(.moon, Self.stars, sky, up: true).hasSuffix("% lit"))
        XCTAssertEqual(StarWords.row(.planet(.saturn), Self.stars, sky, up: true), "Southwest, three fists up")
        let times = RiseSet(rise: evening, set: evening + 3600, always: nil)
        XCTAssertEqual(StarWords.until(times, up: true, zone), "Up until " + PlaceTime.time(evening + 3600, zone))
        XCTAssertEqual(StarWords.until(times, up: false, zone), "Rises " + PlaceTime.time(evening, zone))
        let down = RiseSet(rise: nil, set: nil, always: false)
        XCTAssertEqual(StarWords.until(down, up: false, zone), "Does not rise today")
        XCTAssertEqual(StarWords.until(RiseSet(rise: nil, set: nil, always: true), up: true, zone), "Never sets")
        XCTAssertEqual(StarWords.untilAnswer(down, up: false, zone), "It does not rise today")
        XCTAssertEqual(StarWords.untilAnswer(times, up: true, zone), PlaceTime.time(evening + 3600, zone) + ", then it sets")
        XCTAssertEqual(StarWords.kind(.galacticCenter, Self.stars, index, sky), "In Sagittarius")
        XCTAssertEqual([-0.03, 0.2, 0.9, 1.5, 1.7].map(StarWords.color), ["Blue", "White", "Yellow", "Orange", "Red"])
        XCTAssertTrue(StarWords.moon(sky).hasPrefix("The moon is "))
        let unnamed = try XCTUnwrap((0..<Self.stars.count).first { Self.stars.names[$0] == nil })
        XCTAssertTrue(StarWords.title(.star(unnamed), Self.stars, index).hasPrefix("A star in "))
    }

    func testTheDockWithoutAThing() throws {
        let night = try XCTUnwrap(SkyAt.compute(data: Self.stars, milkyWay: .create(), unixUtc: evening, observer: vienna))
        XCTAssertEqual(StarWords.nothing(night), ["Night", StarWords.moon(night), "Put a star in the ring to see its name"])
        let day = try XCTUnwrap(SkyAt.compute(data: Self.stars, milkyWay: .create(), unixUtc: evening - 9 * 3600, observer: vienna))
        XCTAssertEqual(StarWords.nothing(day), ["Day", "Drag the strip to the night", StarWords.moon(day)])
    }

    func testTheGalaxiesAreThingsAsTheStarsAre() throws {
        let data = Self.stars
        let index = ConstellationIndex(data)
        let sky = try XCTUnwrap(SkyAt.compute(data: data, milkyWay: .create(), unixUtc: evening, observer: vienna))
        func object(_ id: String) throws -> Target { .object(try XCTUnwrap(data.objects.firstIndex { $0.id == id })) }
        let andromeda = try object("M31")
        XCTAssertEqual(StarWords.title(andromeda, data, index), "Andromeda Galaxy")
        XCTAssertEqual(StarWords.kind(andromeda, data, index, sky), "Galaxy in Andromeda")
        XCTAssertEqual(StarWords.kind(try object("M45"), data, index, sky), "Star cluster in Taurus")
        XCTAssertTrue(RingPicker.takes(andromeda, data))
        XCTAssertFalse(andromeda.hasPath)
        // In the list, M13 is for binoculars and the Pleiades are not.
        XCTAssertTrue(StarWords.row(try object("M13"), data, sky, up: true).hasSuffix(", for binoculars"))
        XCTAssertFalse(StarWords.row(try object("M45"), data, sky, up: true).contains("binoculars"))
        // The direction of the sky is the one of the calculation for one thing.
        XCTAssertEqual(
            try andromeda.direction(data, unixUtc: evening, observer: vienna).altitudeDeg, andromeda.direction(sky).altitudeDeg, accuracy: 1e-9)
        XCTAssertEqual(try andromeda.riseAndSet(data, unixUtc: evening, observer: vienna, profile: nil).always, true)
        // "Up now" has the three famous ones, and not the faint ones.
        let up = FindPanel.up(sky, data, profile: nil)
        XCTAssertTrue(try ["M31", "M42", "M45"].allSatisfy { up.contains(try object($0)) })
        XCTAssertFalse(up.contains(try object("M44")))
    }

    func testTheSearchFindsAnObjectByItsNameAndItsNumber() throws {
        let data = Self.stars
        for (query, id) in [("M31", "M31"), ("m 31", "M31"), ("andromeda gal", "M31"), ("pleia", "M45"), ("NGC869", "NGC 869"), ("Orion Neb", "M42")] {
            let found = try XCTUnwrap(FindPanel.search(query, data).first, query)
            XCTAssertEqual(found, .object(try XCTUnwrap(data.objects.firstIndex { $0.id == id })), query)
        }
        XCTAssertEqual(FindPanel.search("sirius", data).first, .star(0))
        XCTAssertTrue(FindPanel.search("  ", data).isEmpty)
    }

    @MainActor
    func testACalculationForADragIsFastEnoughForAFrame() throws {
        let cache = Latest<Int, Int>()
        var count = 0
        for key in [1, 1, 2, 2, 1] { _ = cache.value(key) { count += 1; return key } }
        XCTAssertEqual(count, 3)
        let night = Night.around(evening, observer: vienna, timeZone: zone)
        for target in [Target.star(5), .moon, .planet(.jupiter)] {
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<20 {
                _ = try target.riseAndSet(Self.stars, unixUtc: evening, observer: vienna, profile: nil)
                _ = try NightCurve.compute(target, night: night, data: Self.stars, observer: vienna, profile: nil)
                _ = YearCurve.compute(target, now: evening, minuteOfDay: 0, data: Self.stars, observer: vienna, timeZone: zone)
            }
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 50
            print("TIMING \(target): \(ms) ms")
            XCTAssertLessThan(ms, 100)
        }
    }

    func testTheListHasTheHighestFirst() throws {
        let sky = try XCTUnwrap(SkyAt.compute(data: Self.stars, milkyWay: .create(), unixUtc: evening, observer: vienna))
        let heights = FindPanel.up(sky, Self.stars, profile: nil).map { $0.direction(sky).altitudeDeg }
        XCTAssertGreaterThan(heights.count, 5)
        XCTAssertEqual(heights, heights.sorted(by: >))
        XCTAssertGreaterThan(heights.last!, 0)
    }
}
