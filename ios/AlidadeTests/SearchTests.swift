import Almucantar
import XCTest

@testable import AlidadeApp

final class SearchTests: XCTestCase {
    private func skyline(distanceM: Double = 20_000, _ altitude: (Double) -> Double) -> HorizonProfile {
        let azimuths = (0..<1800).map { Double($0) * Horizon.stepDeg }
        return HorizonProfile(
            azimuthStepDeg: Horizon.stepDeg, altitudeDeg: azimuths.map(altitude), distanceM: azimuths.map { _ in distanceM },
            observerElevationM: 0)
    }

    private func bump(_ az: Double, _ center: Double) -> Double { exp(-(az - center) * (az - center) / 4) }

    func testPeaksAreTheProminentSummits() {
        // Two summits on a flat skyline, and a bump that is too small to count.
        let peaks = Horizon.peaks(skyline { 1 + 3 * self.bump($0, 90) + self.bump($0, 200) + 0.2 * self.bump($0, 300) })
        XCTAssertEqual(peaks.count, 2)
        XCTAssertEqual(peaks[0].azimuthDeg, 90, accuracy: 0.01)
        XCTAssertEqual(peaks[1].azimuthDeg, 200, accuracy: 0.01)
        // A peak next to the spot is a hill, not a landmark.
        XCTAssertTrue(Horizon.peaks(skyline(distanceM: 800) { abs($0 - 90) < 0.01 ? 5 : 1 }).isEmpty)
    }

    func testCombineKeepsTheHighestBand() {
        let near = skyline(distanceM: 1_000) { _ in 1 }
        let far = skyline(distanceM: 50_000) { $0 < 180 ? 2 : .nan }
        let sky = Horizon.combine([near, far], observerElevationM: 500)
        XCTAssertEqual(Horizon.altitude(sky, 90), 2, accuracy: 1e-9)
        XCTAssertEqual(sky.distanceM[450], 50_000)
        XCTAssertEqual(Horizon.altitude(sky, 270), 1, accuracy: 1e-9)
    }

    func testDiscCoverageIsTheAreaOfTheOverlap() {
        func coverage(_ d: Double, _ r: Double, _ m: Double) -> Double {
            Search.discCoverage(separationDeg: d, sunRadiusDeg: r, moonRadiusDeg: m)
        }
        XCTAssertEqual(coverage(0.6, 0.27, 0.27), 0)
        XCTAssertEqual(coverage(0, 0.27, 0.28), 1)
        XCTAssertEqual(coverage(0, 0.27, 0.25), 0.25 * 0.25 / (0.27 * 0.27), accuracy: 1e-12)
        // Two equal discs with the centers one radius apart cover 39.1 % of each other.
        XCTAssertEqual(coverage(0.27, 0.27, 0.27), 0.391, accuracy: 0.001)
    }

    func testFullHoursFollowTheWallClock() {
        // 2026-01-01 00:00 UTC is 05:30 in Kolkata: its full hours are at 30 minutes past in UTC.
        let start = 1_767_225_600.0
        let kolkata = TimeZone(identifier: "Asia/Kolkata")!
        XCTAssertEqual(fullHours(from: start, to: start + 3 * 3600, kolkata), [start + 1800, start + 5400, start + 9000])
    }

    func testDestinationAndCompass() {
        let north = destination(Observer(latitudeDeg: 48.2082, longitudeDeg: 16.3738), azimuthDeg: 0, distanceM: 111_195)
        XCTAssertEqual(north.latitudeDeg, 49.2082, accuracy: 0.001)
        // Across the date line, the longitude stays in -180 to 180.
        let east = destination(Observer(latitudeDeg: 0, longitudeDeg: 179.5), azimuthDeg: 90, distanceM: 166_793)
        XCTAssertEqual(east.longitudeDeg, -179, accuracy: 0.01)
        XCTAssertEqual(compass(67.5), "ENE")
        XCTAssertEqual(compass(359), "N")
    }

    /// The shot of the website: the full moon of 24 November 2026 behind the Großglockner.
    func testDatesFindsTheMoonBehindTheSummit() throws {
        let eye = try XCTUnwrap(ScreenshotScene.ridge.site(aboveM: eyeHeightM))
        let top = try XCTUnwrap(ScreenshotScene.glockner.site(aboveM: 0))
        let shots = try Search.dates(.moon, eye: eye, landmark: top, name: "", startUtc: 1_793_962_800, days: 30)
        XCTAssertTrue(shots.contains { abs($0.unixUtc - 1_795_536_480) < 300 }, "\(shots.map(\.unixUtc))")
    }

    /// The total eclipse of 12 August 2026 is total in Burgos, and partial in Vienna.
    func testLocalEclipse() throws {
        let start = 1_785_542_400.0  // 2026-08-01
        let event = try XCTUnwrap(Search.upcomingEclipses(start).first { $0.solar })
        XCTAssertEqual(event.kind, .total)
        let burgos = try XCTUnwrap(Search.localEclipse(event, at: Observer(latitudeDeg: 42.34, longitudeDeg: -3.70)))
        XCTAssertEqual(burgos.kind, .total)
        XCTAssertGreaterThan(burgos.moonRadiusDeg, burgos.sunRadiusDeg)
        let vienna = try XCTUnwrap(Search.localEclipse(event, at: Observer(latitudeDeg: 48.21, longitudeDeg: 16.37)))
        XCTAssertEqual(vienna.kind, .partial)
    }
}

final class FavoritesTests: XCTestCase {
    private let spot = Observer(latitudeDeg: 47.045689, longitudeDeg: 12.607105)

    private func roundTrip(_ shot: Shot) throws -> Shot? {
        try JSONDecoder().decode(StoredShot.self, from: JSONEncoder().encode(StoredShot(shot))).shot()
    }

    func testAShotComesBack() throws {
        let t = 1_795_536_480.1
        var shot = Shot(
            subject: .moon, unixUtc: t, spot: spot, separationDeg: 0.12, body: Horizontal(azimuthDeg: 77.5, altitudeDeg: 1.25),
            pathStartUtc: t - 3600, pathEndUtc: t + 3600, riseUtc: t - 1000)
        XCTAssertEqual(try roundTrip(shot)?.riseUtc, t - 1000)
        shot.target = Target(
            direction: Horizontal(azimuthDeg: 71.2, altitudeDeg: 9.8), name: "Großglockner", distanceM: 7350, elevationM: 3798,
            place: Observer(latitudeDeg: 47.07457, longitudeDeg: 12.69434))
        let back = try XCTUnwrap(roundTrip(shot))
        XCTAssertEqual(back, shot)
        XCTAssertEqual(back.target, shot.target)
    }

    func testAnEclipseIsFoundAgain() throws {
        let event = try XCTUnwrap(Search.upcomingEclipses(1_785_542_400).first { $0.solar })
        let local = try XCTUnwrap(Search.localEclipse(event, at: spot))
        let shot = Shot(
            subject: .sun, unixUtc: event.peakUtc, spot: spot, body: Horizontal(azimuthDeg: 0, altitudeDeg: 0),
            pathStartUtc: event.peakUtc, pathEndUtc: event.peakUtc, eclipse: EclipseHere(event: event, local: local))
        // Another start of the search gives the same peak, but not the same bits.
        XCTAssertEqual(try XCTUnwrap(roundTrip(shot)?.eclipse).event.peakUtc, event.peakUtc, accuracy: 1)
    }

    @MainActor
    func testTheModelKeepsTheFavoritesAndTheChoices() async throws {
        let name = "AlidadeTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let first = Model(defaults: defaults)
        await first.load()
        first.subject = .sun
        first.toggleFavorite(ScreenshotScene.glockner)
        first.toggleFavorite(ScreenshotScene.ridge)
        let second = Model(defaults: defaults)
        await second.load()
        XCTAssertEqual(second.subject, .sun)
        XCTAssertEqual(second.favoritePlaces, [ScreenshotScene.ridge, ScreenshotScene.glockner])
        second.toggleFavorite(ScreenshotScene.ridge)
        XCTAssertEqual(second.favoritePlaces, [ScreenshotScene.glockner])
    }
}

final class PlanTests: XCTestCase {
    func testTheMainButtonFollowsThePlan() {
        XCTAssertEqual(ShotScreen.Step.next(kept: false, atSpot: true), .keep)
        XCTAssertEqual(ShotScreen.Step.next(kept: true, atSpot: false), .navigate)
        XCTAssertEqual(ShotScreen.Step.next(kept: true, atSpot: true), .live)
    }

    func testThePhoneIsAtTheSpotWithinTheAccuracy() {
        let spot = ScreenshotScene.ridge.observer
        func here(_ distanceM: Double, _ accuracyM: Double) -> Bool {
            Here(observer: destination(spot, azimuthDeg: 40, distanceM: distanceM), accuracyM: accuracyM).isAt(spot)
        }
        XCTAssertTrue(here(280, 10))
        XCTAssertFalse(here(350, 10))
        XCTAssertTrue(here(1200, 1500))
        XCTAssertFalse(here(1700, 1500))
    }

    func testTheWordsOfTheLightAndTheMoon() {
        XCTAssertEqual(
            [(3.0, true), (-4, true), (-10, false), (-19, true)].map { Light.word(sunDeg: $0.0, sinks: $0.1) },
            ["Daylight", "Dusk", "Dawn", "Night"])
        // 24 November 2026, 17:08 in Kals: the sun has set.
        XCTAssertEqual(Light(1_795_536_480, at: ScreenshotScene.ridge.observer).word, "Dusk")
        XCTAssertEqual([0.97, 0.969, 0.78, 0.1, 0.09].map(moonWord), ["full moon", "97% lit", "78% lit", "10% lit", "thin crescent"])
    }

    func testTheTitleAndTheCountdownNameTheLandmark() throws {
        let shot = try XCTUnwrap(ScreenshotScene.moonShot())
        XCTAssertEqual(shot.title, "Moon behind Großglockner")
        XCTAssertEqual(LiveScreen.event(shot, left: 1440), "until the moon meets Großglockner")
        XCTAssertEqual(LiveScreen.event(shot, left: 20), "the moon meets Großglockner")
        XCTAssertEqual(inSentence("Peak to the ENE"), "the peak to the ENE")
        XCTAssertEqual([SubjectId.sun, .milkyWay, .venus].map(theSubject), ["the sun", "the Milky Way", "Venus"])
    }

    func testTheLiveViewFollowsTheClockOnlyInThePathOfTheShot() throws {
        let shot = try XCTUnwrap(ScreenshotScene.moonShot())
        XCTAssertTrue(LiveScreen.follows(shot.unixUtc - 1800, shot))
        XCTAssertFalse(LiveScreen.follows(shot.unixUtc - 86400, shot))
    }

    func testTheLabelsOfTheLiveViewDoNotCoverEachOther() {
        var room = LiveScreen.LabelRoom()
        XCTAssertTrue(room.take(CGRect(x: 0, y: 0, width: 100, height: 50)))
        XCTAssertFalse(room.take(CGRect(x: 90, y: 40, width: 30, height: 14)))
        XCTAssertTrue(room.take(CGRect(x: 90, y: 60, width: 30, height: 14)))
        XCTAssertEqual(room.taken.count, 2)
    }

    func testTheSharedLinkWorksOnEachPhone() {
        XCTAssertEqual(
            ShotScreen.sharedLink(Observer(latitudeDeg: 47.045689, longitudeDeg: 12.607)),
            "https://www.openstreetmap.org/?mlat=47.04569&mlon=12.60700#map=15/47.04569/12.60700")
    }

    func testTheOrderOfTheSubjects() {
        XCTAssertEqual(Subject.all.map(\.id), [.moon, .sun, .milkyWay, .venus, .jupiter, .saturn, .mars])
        XCTAssertEqual(Subject.all.map(\.id), SubjectId.allCases)
    }

    @MainActor
    func testWhereIAmFollowsThePhone() async throws {
        let name = "AlidadeFollowTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let model = Model(defaults: defaults)
        let home = ScreenshotScene.ridge.observer
        func at(_ distanceM: Double) -> Here { Here(observer: destination(home, azimuthDeg: 90, distanceM: distanceM), accuracyM: 20) }
        model.setSpot(home, here: true)
        await model.followDevice(allowed: true) { at(100) }
        XCTAssertEqual(model.spot?.observer, home, "the phone is still there")
        await model.followDevice(allowed: true) { at(5000) }
        XCTAssertEqual(model.spot?.observer, at(5000).observer)
        XCTAssertTrue(model.spotIsHere)
        await model.followDevice(allowed: true) { nil }
        XCTAssertFalse(model.followsPhone)
        await model.followDevice(allowed: false) { XCTFail("it must not look"); return nil }
        XCTAssertFalse(model.followsPhone)
        // A place that the user chose stays.
        model.setSpot(home)
        await model.followDevice(allowed: true) { at(5000) }
        XCTAssertEqual(model.spot?.observer, home)
    }

    @MainActor
    func testTheLastWordOfTheUserWins() throws {
        let name = "AlidadeWordTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let model = Model(defaults: defaults)
        model.choose(.subject, .venus)
        XCTAssertTrue(model.overHorizon)
        model.chooseWherever()
        XCTAssertFalse(model.overHorizon, "the line of the spots needs a landmark")
        model.chooseHorizon()
        XCTAssertFalse(model.wherever)
        model.choose(.everything)
        model.chooseLandmark()
        XCTAssertEqual(model.what, .subject)
        XCTAssertFalse(Model(defaults: defaults).overHorizon)
        model.choose(.eclipse)
        XCTAssertTrue(Model(defaults: defaults).overHorizon)
    }

    func testTheDialSnapsToTheUsualLenses() {
        XCTAssertEqual(LensDial.snap(296), 300)
        XCTAssertEqual(LensDial.snap(200), 200)
        XCTAssertEqual(LensDial.snap(5), 24)
        XCTAssertEqual(LensDial.snap(5_000), 600)
        XCTAssertEqual(LensDial.next(300, up: true), 600)
        XCTAssertEqual(LensDial.next(200, up: false), 135)
        XCTAssertEqual(LensDial.next(600, up: true), 600)
        // The middle is the one of the real width, not of one phone.
        XCTAssertFalse(LensDial.isUp(x: 200, width: 500))
        XCTAssertTrue(LensDial.isUp(x: 170, width: 320))
    }

    func testTheCountdown() {
        XCTAssertEqual(LiveScreen.countdown(24 * 60), "24 min")
        XCTAssertEqual(LiveScreen.countdown(95 * 60), "1 h 35 min")
        XCTAssertEqual(LiveScreen.countdown(12 * 86400), "12 days")
        XCTAssertEqual(LiveScreen.countdown(30), "Now")
        XCTAssertEqual(LiveScreen.countdown(-300), "5 min ago")
    }

    func testTheLightGoesFromDayToNight() {
        XCTAssertEqual(LightStrip.color(-30), LightStrip.color(-18))
        XCTAssertGreaterThan(LightStrip.color(20).b, LightStrip.color(-15).b)
    }

    /// The choices of version 0.1.0 have no first word: a landmark means the sentence with the landmark.
    @MainActor
    func testTheChoicesOfTheOldVersionGiveTheSentence() throws {
        let name = "AlidadePlanTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        XCTAssertEqual(Model(defaults: defaults).what, .everything)
        let old = #"{"subject":"sun","extraM":0,"landmark":{"latitudeDeg":47,"longitudeDeg":12,"name":"Kals"}}"#
        defaults.set(Data(old.utf8), forKey: "state-v1")
        let model = Model(defaults: defaults)
        XCTAssertEqual(model.what, .subject)
        XCTAssertEqual(model.subject, .sun)
        XCTAssertEqual(model.landmarkName, "a peak near Kals")
        model.wherever = true
        XCTAssertTrue(Model(defaults: defaults).wherever)
    }
}
