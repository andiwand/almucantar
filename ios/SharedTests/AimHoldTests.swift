import Almucantar
import XCTest

@testable import AlmucantarShared

final class AimHoldTests: XCTestCase {
    private static let frame = 1 / 60.0

    /// A frame with the target at the true azimuth `azimuth`, seen with the heading error `offset`.
    private func seen(
        azimuth: Double = 200, offset: Double = 11, altitude: Double = 30, measuredAltitude: Double? = nil, detected: Bool = true,
        away: Double = 0
    ) -> AimHold.Observation {
        let measured = Horizontal(
            azimuthDeg: (azimuth - offset + 720).truncatingRemainder(dividingBy: 360), altitudeDeg: measuredAltitude ?? altitude)
        let center = Horizontal(azimuthDeg: measured.azimuthDeg, altitudeDeg: measured.altitudeDeg - away)
        return AimHold.Observation(
            measured: detected ? measured : center, center: center, trueAzimuthDeg: azimuth, trueAltitudeDeg: altitude,
            detected: detected)
    }

    /// Runs `seconds` from `start` at 60 Hz and returns the time after it.
    @discardableResult
    private func run(_ hold: inout AimHold, from start: Double, _ seconds: Double, _ observation: (Int) -> AimHold.Observation?)
        -> Double
    {
        let count = Int((seconds * 60).rounded())
        for i in 0..<count { hold.step(timeS: start + Double(i) * Self.frame, observation: observation(i)) }
        return start + Double(count) * Self.frame
    }

    func testAStillHoldLocksAfterItsTimeWithTheCorrectOffset() {
        var hold = AimHold()
        let t = run(&hold, from: 0, 1.4) { _ in seen() }
        XCTAssertEqual(hold.state, .holding)
        XCTAssertEqual(hold.progress, 1.4 / 1.5, accuracy: 0.02)
        run(&hold, from: t, 0.2) { _ in seen() }
        XCTAssertEqual(hold.state, .locked)
        XCTAssertEqual(hold.result!.offsetDeg, 11, accuracy: 1e-6)
        XCTAssertEqual(hold.result!.errorDeg, 0.3, accuracy: 1e-6)
        XCTAssertEqual(hold.result!.varianceDeg2, pow(0.3 / cos(30 * Double.pi / 180), 2), accuracy: 1e-6)
    }

    func testTheMeanWorksAcrossNorthAndAcrossHalfATurn() {
        for center in [0.0, 180.0] {
            var hold = AimHold()
            run(&hold, from: 0, 2) { i in seen(azimuth: 3, offset: center + (i % 2 == 0 ? 0.5 : -0.5)) }
            XCTAssertEqual(hold.state, .locked)
            XCTAssertEqual(AimHold.wrap180(hold.result!.offsetDeg - center), 0, accuracy: 0.05)
        }
    }

    func testAShortLossKeepsTheProgressAndALongLossClearsIt() {
        var hold = AimHold()
        var t = run(&hold, from: 0, 1) { _ in seen() }
        let before = hold.progress
        t = run(&hold, from: t, 0.8) { _ in nil }
        XCTAssertEqual(hold.state, .lost)
        XCTAssertEqual(hold.progress, before, accuracy: 1e-9)
        t = run(&hold, from: t, 4.2) { _ in nil }
        XCTAssertEqual(hold.progress, 0)
        XCTAssertEqual(hold.state, .searching)
    }

    func testAWrongHeightNeverLocks() {
        for detected in [true, false] {
            var hold = AimHold()
            run(&hold, from: 0, 10) { _ in seen(measuredAltitude: 36, detected: detected) }
            XCTAssertEqual(hold.state, .wrongHeight)
            XCTAssertNil(hold.result)
        }
    }

    func testOneLongFrameDoesNotLock() {
        var hold = AimHold()
        let t = run(&hold, from: 0, 0.3) { _ in seen() }
        hold.step(timeS: t + 10, observation: seen())
        XCTAssertEqual(hold.state, .holding)
        XCTAssertLessThan(hold.progress, 0.35)
    }

    func testALargeScatterDrainsAndDoesNotLock() {
        var hold = AimHold()
        // ±3.6° of azimuth at 30° altitude is a scatter of 3° on the sky.
        let shaky = { (i: Int) in self.seen(offset: 11 + (i % 2 == 0 ? 3.6 : -3.6)) }
        let t = run(&hold, from: 0, 1.6, shaky)
        XCTAssertEqual(hold.state, .moving)
        XCTAssertNil(hold.result)
        // It drains also while the target stays in the ring, and then a still hold works.
        run(&hold, from: t, 6) { _ in seen() }
        XCTAssertEqual(hold.state, .locked)
        XCTAssertEqual(hold.result!.offsetDeg, 11, accuracy: 1e-6)
    }

    func testANoisyHoldHasALargerError() {
        var still = AimHold()
        var noisy = AimHold()
        run(&still, from: 0, 2) { _ in seen() }
        run(&noisy, from: 0, 2) { i in seen(offset: 11 + (i % 2 == 0 ? 1 : -1)) }
        XCTAssertEqual(noisy.state, .locked)
        XCTAssertGreaterThan(noisy.result!.errorDeg, still.result!.errorDeg + 0.5)
    }

    func testADetectedBodyMustBeInTheRing() {
        var hold = AimHold()
        run(&hold, from: 0, 3) { _ in seen(away: 4.5) }
        XCTAssertEqual(hold.state, .searching)
        run(&hold, from: 3, 3) { _ in seen(away: 3.5) }
        XCTAssertEqual(hold.state, .locked)
    }

    func testWithoutADetectionThePhoneMustBeStill() {
        var hold = AimHold()
        // 2° per second: after a second, the center is 1° from the mean, then it goes on.
        run(&hold, from: 0, 1.4) { i in seen(offset: 11 + Double(i) * 4 / 60, detected: false) }
        XCTAssertEqual(hold.state, .moving)
        XCTAssertNil(hold.result)
        var still = AimHold()
        run(&still, from: 0, 2) { _ in seen(detected: false) }
        XCTAssertEqual(still.result!.errorDeg, 0.7, accuracy: 1e-6)
    }

    func testALandmarkHasNoAltitudeAndItsPlaceAddsToTheError() {
        var hold = AimHold()
        run(&hold, from: 0, 2) { _ in
            var o = seen(detected: false)
            o.trueAltitudeDeg = nil
            o.extraErrorDeg = 2.4
            return o
        }
        XCTAssertEqual(hold.result!.errorDeg, 2.5, accuracy: 1e-6)
    }

    func testALandmarkUsesTheMeanAltitudeOfTheHold() {
        var hold = AimHold()
        // The last frame is 1.2° higher than the others.
        run(&hold, from: 0, 2) { i in
            var o = seen(altitude: i == 89 || i == 90 ? 21.2 : 20, detected: false)
            o.trueAltitudeDeg = nil
            return o
        }
        XCTAssertEqual(hold.result!.varianceDeg2, pow(hold.result!.errorDeg / cos(20 * Double.pi / 180), 2), accuracy: 2e-3)
    }

    func testTheCompassTurnsYellowAboveFiveAndQuietBelowThree() {
        var trust = CompassTrust()
        XCTAssertTrue(trust.rough)
        trust.update(sigmaDeg: 4)
        XCTAssertTrue(trust.rough)
        trust.update(sigmaDeg: 2.9)
        XCTAssertFalse(trust.rough)
        trust.update(sigmaDeg: 4.9)
        XCTAssertFalse(trust.rough)
        trust.update(sigmaDeg: 5.1)
        XCTAssertTrue(trust.rough)
    }

    func testTheErrorIsInMinutesUpToNinety() {
        XCTAssertEqual(CompassTrust.text(sigmaDeg: 12, minutesPerDeg: 3.89), "±47 min")
        XCTAssertEqual(CompassTrust.text(sigmaDeg: 25, minutesPerDeg: 4), "±25°")
        XCTAssertEqual(CompassTrust.text(sigmaDeg: 12), "±12°")
        XCTAssertEqual(CompassTrust.text(sigmaDeg: 180, minutesPerDeg: 4), "no direction yet")
    }

    @MainActor
    func testAHoldCorrectsAWrongLockFully() {
        let motion = MotionTracker()
        motion.lock(HeadingMeasurement(offsetDeg: 30, varianceDeg2: 0.25))
        XCTAssertEqual(motion.sigmaDeg, 0.5, accuracy: 0.05)
        let wrong = motion.estimate
        motion.lock(HeadingMeasurement(offsetDeg: 0, varianceDeg2: 0.25))
        XCTAssertEqual(AimHold.wrap180(motion.estimate.offsetDeg), 0, accuracy: 0.5)
        XCTAssertEqual(motion.sigmaDeg, 0.5, accuracy: 0.05)
        motion.undoLock()
        XCTAssertEqual(motion.estimate.offsetDeg, wrong.offsetDeg, accuracy: 1e-9)
        XCTAssertEqual(motion.sigmaDeg, wrong.varianceDeg2.squareRoot(), accuracy: 1e-9)
    }

    /// A wrong lock also teaches the filter a wrong bias. After the correction, the bias must not pull the heading back.
    @MainActor
    func testTheHeadingStaysAfterTheCorrectionOfAWrongLock() throws {
        let motion = MotionTracker()
        let utc = 1_797_625_800.0
        // The phone is still, the frame has north at 0°, and the field is the true one: 21 µT to magnetic north, 44 µT down.
        let q = SkyOrientation.upright(azimuthDeg: 189, pitchDeg: 30)
        let declination = try magneticDeclinationDeg(observer: motion.observer, unixUtc: utc) * .pi / 180
        let f = MotionTracker.rotate(
            Almucantar.Quaternion(w: q.w, x: -q.x, y: -q.y, z: -q.z), (21 * sin(declination), 21 * cos(declination), -44))
        func hold(stillFor seconds: Int) -> Double {
            var worst = 0.0
            for _ in 0..<seconds {
                motion.addField(Vector3(x: f.x, y: f.y, z: f.z), deviceToFrame: q, unixUtc: utc, dtS: 1)
                worst = max(worst, abs(AimHold.wrap180(motion.estimate.offsetDeg)))
            }
            return worst
        }
        motion.lock(HeadingMeasurement(offsetDeg: 30, varianceDeg2: 0.25))
        XCTAssertGreaterThan(hold(stillFor: 60), 20, "the lock is wrong, and the filter believes it")
        motion.lock(HeadingMeasurement(offsetDeg: 0, varianceDeg2: 0.25))
        XCTAssertEqual(AimHold.wrap180(motion.estimate.offsetDeg), 0, accuracy: 0.5)
        XCTAssertLessThan(hold(stillFor: 600), 1)
    }

    @MainActor
    func testTwoHoldsThatAgreeGiveTheirMean() {
        let motion = MotionTracker()
        motion.lock(HeadingMeasurement(offsetDeg: 1, varianceDeg2: 0.25))
        motion.lock(HeadingMeasurement(offsetDeg: 0, varianceDeg2: 0.25))
        XCTAssertEqual(motion.estimate.offsetDeg, 0.5, accuracy: 0.05)
    }

    @MainActor
    func testUndoPutsTheHeadingBack() {
        let motion = MotionTracker()
        motion.startDemo(
            deviceToFrame: SkyOrientation.upright(azimuthDeg: 189, pitchDeg: 30), headingSigmaDeg: 12)
        XCTAssertTrue(motion.rough)
        motion.lock(HeadingMeasurement(offsetDeg: 11, varianceDeg2: 0.25))
        XCTAssertEqual(motion.estimate.offsetDeg, 11, accuracy: 0.2)
        XCTAssertFalse(motion.rough)
        motion.undoLock()
        XCTAssertEqual(motion.estimate.offsetDeg, 0, accuracy: 1e-9)
        XCTAssertEqual(motion.sigmaDeg, 12, accuracy: 1e-9)
        XCTAssertTrue(motion.rough)
    }
}
