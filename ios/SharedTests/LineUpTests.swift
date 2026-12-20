import Almucantar
import XCTest

@testable import AlmucantarShared

final class LineUpTests: XCTestCase {
    private func at(_ azimuth: Double, _ altitude: Double) -> Horizontal { Horizontal(azimuthDeg: azimuth, altitudeDeg: altitude) }

    func testTheDayOffersTheSunFirstAndALandmarkLast() {
        var scene = LineUpTargets.Scene(sun: at(200, 40), moon: at(100, 20), moonFraction: 0.5, terrainDeg: [1, 5])
        XCTAssertEqual(LineUpTargets.available(scene), [.sun, .moon, .ridge, .landmark])
        // A low or a very high sun, a thin moon, and a flat horizon are not offered.
        scene = LineUpTargets.Scene(sun: at(200, 1.5), moon: at(100, 20), moonFraction: 0.05, terrainDeg: [1, 2.5, .nan])
        XCTAssertEqual(LineUpTargets.available(scene), [.landmark])
        scene.sun = at(200, 80)
        XCTAssertEqual(LineUpTargets.available(scene), [.landmark])
    }

    func testWithoutTheCameraOnlyTheRidgeAndTheLandmarkWork() {
        let scene = LineUpTargets.Scene(sun: at(200, 40), moon: at(100, 20), moonFraction: 1, terrainDeg: [1, 5], camera: false)
        XCTAssertEqual(LineUpTargets.available(scene), [.ridge, .landmark])
    }

    func testWithoutAPlaceThereIsNoTarget() {
        let sirius = BrightObject(name: "Sirius", direction: at(140, 20), mag: -1.4)
        let scene = LineUpTargets.Scene(
            sun: at(200, -40), moon: at(100, 20), moonFraction: 1, bright: [sirius], terrainDeg: [1, 5], hasPlace: false)
        XCTAssertEqual(LineUpTargets.available(scene), [])
        XCTAssertNil(LineUpTargets.next(after: .moon, in: []))
    }

    func testTheRidgeNeedsAGoodPlace() {
        XCTAssertEqual(LineUpTargets.ridgeErrorDeg(accuracyM: 0), 1, accuracy: 1e-9)
        XCTAssertEqual(LineUpTargets.ridgeErrorDeg(accuracyM: 500), 3.03, accuracy: 0.01)
        var scene = LineUpTargets.Scene(terrainDeg: [1, 5], accuracyM: 800)
        XCTAssertEqual(LineUpTargets.available(scene), [.ridge, .landmark])
        scene.accuracyM = 900
        XCTAssertEqual(LineUpTargets.available(scene), [.landmark])
    }

    func testANearLandmarkIsRefusedWithARoughPlace() {
        let here = Observer(latitudeDeg: 47, longitudeDeg: 12)
        // 1.1 km to the north.
        let near = Observer(latitudeDeg: 47.01, longitudeDeg: 12)
        XCTAssertEqual(LineUpTargets.landmarkErrorDeg(near, from: here, accuracyM: 20), 1.3, accuracy: 0.1)
        XCTAssertGreaterThan(LineUpTargets.landmarkErrorDeg(near, from: here, accuracyM: nil), LineUpTargets.maxPlaceErrorDeg)
        // The place of the phone itself gives no direction at all.
        XCTAssertGreaterThan(LineUpTargets.landmarkErrorDeg(here, from: here, accuracyM: 5), LineUpTargets.maxPlaceErrorDeg)
        XCTAssertEqual(LineUpText.noLandmark(refused: true).title, "Pick something farther away")
        XCTAssertEqual(LineUpText.noLandmark(refused: false).title, "Pick something you can see")
    }

    func testTheNightTakesTheBrightestLonelyStarAtAGoodHeight() {
        let sirius = BrightObject(name: "Sirius", direction: at(140, 20), mag: -1.4)
        let low = BrightObject(name: "Venus", direction: at(240, 8), mag: -4)
        let castor = BrightObject(name: "Castor", direction: at(90, 40), mag: 1.6)
        let pollux = BrightObject(name: "Pollux", direction: at(93, 38), mag: 1.1)
        var scene = LineUpTargets.Scene(sun: at(0, -40), bright: [low, castor, pollux, sirius])
        XCTAssertEqual(LineUpTargets.available(scene), [.bright("Sirius"), .landmark])
        // The moon is near Sirius, and Castor and Pollux are near each other.
        scene.moon = at(142, 21)
        XCTAssertEqual(LineUpTargets.available(scene), [.landmark])
        scene.moon = nil
        scene.sun = at(0, -5)
        XCTAssertEqual(LineUpTargets.available(scene), [.landmark])
    }

    func testTheNextTargetGoesAround() {
        let list: [LineUpTarget] = [.sun, .ridge, .landmark]
        XCTAssertEqual(LineUpTargets.next(after: .sun, in: list), .ridge)
        XCTAssertEqual(LineUpTargets.next(after: .landmark, in: list), .sun)
        XCTAssertEqual(LineUpTargets.next(after: .moon, in: list), .sun)
        XCTAssertEqual(LineUpTargets.next(after: .landmark, in: [.landmark]), .landmark)
    }

    func testThePlaceIsInWordsAndFists() {
        XCTAssertEqual(LineUpTargets.place(at(135, 22)), "Southeast, two fists up")
        XCTAssertEqual(LineUpTargets.place(at(359, 3)), "North, just above the horizon")
        XCTAssertEqual(LineUpTargets.place(at(270, 11)), "West, one fist up")
        XCTAssertEqual(LineUpTargets.heightAndSide(at(135, 22)), "Two fists up, southeast")
    }

    private func message(_ target: LineUpTarget, _ state: AimHold.State, undone: Bool = false) -> LineUpText.Message {
        LineUpText.message(target: target, state: state, undone: undone, place: "Two fists up, southeast")
    }

    /// The table of the texts in the contract.
    func testTheTextsAreTheOnesOfTheContract() {
        let warning = "Look at the screen, not at the sun"
        let sirius = LineUpTarget.bright("Sirius")
        XCTAssertEqual(message(.sun, .searching), .init(title: "Put the sun in the ring", detail: warning))
        XCTAssertEqual(message(sirius, .searching), .init(title: "Put Sirius in the ring", detail: "Two fists up, southeast"))
        XCTAssertEqual(message(.sun, .holding), .init(title: "Hold still", detail: warning))
        XCTAssertEqual(message(sirius, .holding), .init(title: "Hold still"))
        XCTAssertEqual(message(.moon, .moving), .init(title: "Hold a little stiller", detail: "Keep the moon in the ring"))
        XCTAssertEqual(
            message(.sun, .lost),
            .init(title: "The sun went away", detail: "Hold on, it continues when the sun is back", warning: warning))
        XCTAssertEqual(message(.sun, .wrongHeight), .init(title: "That isn't the sun", detail: "It is too high or too low", warning: warning))
        XCTAssertEqual(message(.ridge, .searching), .init(title: "Drag the line onto the ridge"))
        XCTAssertEqual(
            message(.sun, .searching, undone: true),
            .init(title: "The old heading is back", detail: "Turn away and aim again", warning: warning))
        XCTAssertEqual(message(.ridge, .searching, undone: true).title, "The old heading is back")
        XCTAssertEqual(message(sirius, .searching, undone: true).title, "The old heading is back")
        XCTAssertEqual(LineUpText.noPlace(notice: nil).title, "Where are you?")
    }

    func testTheTextsOfALock() {
        func detail(_ result: LineUpText.Result, _ drawn: String = "path", _ minutes: Double? = 3.5) -> String {
            LineUpText.locked(result, drawn: drawn, minutesPerDeg: minutes).detail
        }
        XCTAssertEqual(detail(.turned(11)), "The path was 11° off, about 38 minutes")
        XCTAssertEqual(detail(.turned(60)), "The path was 60° off")
        XCTAssertEqual(detail(.turned(11), "sky", nil), "The sky was 11° off")
        XCTAssertEqual(detail(.turned(0.6)), "It was right already")
        XCTAssertEqual(detail(.first), "The app knows the direction now")
    }

    func testTheMessageWithTheSunAlwaysWarns() {
        for state in [AimHold.State.searching, .holding, .moving, .lost, .wrongHeight] {
            let text = message(.sun, state)
            XCTAssertTrue([text.detail, text.warning].contains("Look at the screen, not at the sun"))
        }
    }

    private let moon = Horizontal(azimuthDeg: 100, altitudeDeg: 30)

    func testALampBesideTheMoonDoesNotStopTheUser() {
        let center = at(90, 30)
        var entry = AimEntry(.moon)
        // A lamp in the ring at a wrong height, and one outside the ring: the button stays.
        for lamp in [at(90, 24), at(95, 30)] {
            _ = entry.observation(timeS: 0, truth: moon, center: at(90, 27), detected: lamp)
            XCTAssertTrue(entry.asksForTap)
        }
        // The moon itself needs no tap.
        XCTAssertEqual(entry.observation(timeS: 0, truth: moon, center: center, detected: at(91, 30))?.detected, true)
        XCTAssertFalse(entry.asksForTap)
        // After a tap, the lamp does not count.
        entry.userTapped()
        let seen = entry.observation(timeS: 0, truth: moon, center: center, detected: at(95, 30))
        XCTAssertEqual(seen?.measured, center)
        XCTAssertEqual(seen?.detected, false)
    }

    func testAfterAnUndoTheBodyMustLeaveTheRing() {
        let center = at(90, 30)
        var entry = AimEntry(.sun, undone: true)
        XCTAssertNil(entry.observation(timeS: 0, truth: moon, center: center, detected: center))
        // A loss of some frames is not a leave.
        XCTAssertNil(entry.observation(timeS: 0.1, truth: moon, center: center, detected: nil))
        XCTAssertNil(entry.observation(timeS: 0.4, truth: moon, center: center, detected: center))
        XCTAssertNil(entry.observation(timeS: 0.5, truth: moon, center: center, detected: nil))
        XCTAssertNil(entry.observation(timeS: 0.9, truth: moon, center: center, detected: nil))
        XCTAssertTrue(entry.mustLeave)
        _ = entry.observation(timeS: 1.1, truth: moon, center: center, detected: nil)
        XCTAssertFalse(entry.mustLeave)
        // A detection outside the ring is a leave at once.
        entry = AimEntry(.sun, undone: true)
        _ = entry.observation(timeS: 0, truth: moon, center: center, detected: at(96, 30))
        XCTAssertFalse(entry.mustLeave)
        XCTAssertFalse(AimEntry(.bright("Sirius"), undone: true).mustLeave)
    }

    func testALandmarkNeedsAPhoneNearTheHorizon() {
        var entry = AimEntry(.landmark)
        XCTAssertTrue(entry.asksForTap)
        entry.userTapped()
        XCTAssertNil(entry.observation(timeS: 0, truth: at(100, 0), center: at(90, 40), detected: nil))
        let seen = entry.observation(timeS: 0, truth: at(100, 0), center: at(90, 12), detected: nil, extraErrorDeg: 2)
        XCTAssertEqual(seen?.extraErrorDeg, 2)
        XCTAssertNil(seen?.trueAltitudeDeg)
    }

    func testAVerticalPullIsNotOnTheStrip() {
        var axis = DragAxis()
        let start = CGPoint(x: 100, y: 20)
        XCTAssertFalse(axis.isSideways(start: start, translation: CGSize(width: 3, height: -9)))
        XCTAssertFalse(axis.isSideways(start: start, translation: CGSize(width: 40, height: -20)), "the start decides")
        XCTAssertTrue(axis.isSideways(start: CGPoint(x: 101, y: 20), translation: CGSize(width: 9, height: 2)))
    }

    func testThePlaceButtonHasTheNameOfTheTown() {
        XCTAssertEqual(LocationProvider.townName("near Kals · 47.005°, 12.640°"), "Kals")
        XCTAssertEqual(LocationProvider.townName("Vienna · no location"), "Vienna")
        XCTAssertEqual(LocationProvider.townName("Vienna"), "Vienna")
    }

    @MainActor
    func testTheLocationOfAnAppKeepsItsAccuracy() {
        let defaults = UserDefaults(suiteName: "LineUpTests")!
        defaults.removePersistentDomain(forName: "LineUpTests")
        let location = LocationProvider(defaults: defaults, loadsStoredPlace: false)
        XCTAssertFalse(location.hasPlace)
        location.use(Observer(latitudeDeg: 47, longitudeDeg: 12), accuracyM: 1400, timeZone: .current)
        XCTAssertEqual(location.accuracyM, 1400)
        XCTAssertTrue(location.hasPlace)
        XCTAssertNil(StoredPlace.load(from: defaults))
    }

    /// Runs frames with the center of the ring at `azimuth`, like the view does for a star.
    private func run(_ hold: inout AimHold, _ tap: inout AimTap, from: Double, seconds: Double, azimuth: (Int) -> Double) {
        for i in 0..<Int(seconds * 30) {
            let t = from + Double(i) / 30
            let center = at(azimuth(i), 30)
            let seen = AimHold.Observation(
                measured: center, center: center, trueAzimuthDeg: 100, trueAltitudeDeg: 30, detected: false)
            hold.step(timeS: t, observation: tap.active ? seen : nil)
            tap.update(progress: hold.progress, timeS: t)
        }
    }

    func testAStarNeedsANewTapWhenTheRingIsEmptyAgain() {
        var (hold, tap) = (AimHold(), AimTap())
        // Without a tap, a still phone does nothing.
        run(&hold, &tap, from: 0, seconds: 3) { _ in 90 }
        XCTAssertEqual(hold.progress, 0)
        tap.tap()
        run(&hold, &tap, from: 3, seconds: 0.7) { _ in 90 }
        XCTAssertGreaterThan(hold.progress, 0.3)
        // The phone turns away and is still again: the ring drains, and no new hold starts.
        run(&hold, &tap, from: 3.7, seconds: 10) { _ in 130 }
        XCTAssertFalse(tap.active)
        XCTAssertEqual(hold.progress, 0)
        XCTAssertNotEqual(hold.state, .locked)
        tap.tap()
        run(&hold, &tap, from: 14, seconds: 2) { _ in 90 }
        XCTAssertEqual(hold.state, .locked)
    }

    func testATapAtAWrongHeightEnds() {
        var tap = AimTap()
        tap.tap()
        tap.update(progress: 0, timeS: 10)
        tap.update(progress: 0, timeS: 12)
        XCTAssertTrue(tap.active)
        tap.update(progress: 0, timeS: 13.5)
        XCTAssertFalse(tap.active)
    }

    func testTheSelectionOfAStripIsTheInverseOfTheTime() {
        let calendar = PlaceTime.calendar(TimeZone(identifier: "Europe/Vienna")!)
        let now = Date(timeIntervalSince1970: 1_797_625_800)
        for days in [-100.0, 0, 190] {
            let t = TimePanel.time(now: now, dayOffset: days, minuteOfDay: 615, calendar: calendar)
            let back = TimePanel.selection(unixUtc: t, now: now, calendar: calendar)
            XCTAssertEqual(back.dayOffset, days)
            XCTAssertEqual(back.minuteOfDay, 615)
        }
    }
}
