import Almucantar
import Foundation

/// The hold of the alignment: the user puts a target in the ring and holds the phone still. Each frame
/// gives the time and what the phone sees; after a full hold, the result is the heading offset with
/// the error that the hold really had. It has no clock and no sensors.
///
/// All measured directions are in the orientation frame (a heading offset of 0), so a change of the
/// heading does not disturb a hold. The rules are in `design/2026-12-20-implementation.md`, and
/// Android and the web have the same ones.
struct AimHold {
    /// The time of a full hold, in seconds.
    static let holdS = 1.5
    /// The largest distance of a detected body from the center of the ring.
    static let ringDeg = 4.0
    /// Without a detection: the largest distance of the center from the mean of the hold.
    static let stillDeg = 1.5
    /// The largest difference of the measured and the true altitude.
    static let altitudeGateDeg = 5.0
    /// The progress stays for this time after the target is lost, in seconds.
    static let graceS = 1.0
    /// After that, a full ring drains in this time, in seconds.
    static let drainS = 3.0
    static let minSamples = 15
    /// A hold with a larger scatter does not lock. It drains.
    static let maxScatterDeg = 1.5
    /// A higher target is not offered, because its azimuth is badly defined.
    static let maxTargetAltitudeDeg = 75.0
    /// The smallest error of a result, with a detection and without one.
    static let detectedFloorDeg = 0.3
    static let aimedFloorDeg = 0.7
    /// The longest step of the progress, in seconds, so a pause does not complete a hold.
    static let maxStepS = 0.1

    enum State: Equatable {
        /// The target is not in the ring.
        case searching
        case holding
        /// The phone moves too much.
        case moving
        /// The target was in the ring and is gone.
        case lost
        /// Something is in the ring, but not at the height of the target.
        case wrongHeight
        case locked
    }

    /// What one frame sees.
    struct Observation {
        /// The measured direction: the detected region, or the center of the ring.
        var measured: Horizontal
        /// The direction of the center of the ring.
        var center: Horizontal
        var trueAzimuthDeg: Double
        /// The true altitude, or nil if nobody knows it (a landmark).
        var trueAltitudeDeg: Double?
        /// The camera found the body.
        var detected: Bool
        /// An error that the hold cannot see, for example the one of the place of a landmark.
        var extraErrorDeg = 0.0
    }

    struct Result: Equatable {
        var offsetDeg: Double
        /// The error as an angle on the sky.
        var errorDeg: Double
        var scatterDeg: Double
        /// The variance of the heading, which is larger for a high target.
        var varianceDeg2: Double

        var measurement: HeadingMeasurement { HeadingMeasurement(offsetDeg: offsetDeg, varianceDeg2: varianceDeg2) }
    }

    private(set) var state = State.searching
    /// The part of the hold that is done, from 0 to 1.
    private(set) var progress = 0.0
    private(set) var result: Result?

    private var offsets: [Double] = []
    /// True if the camera found the body in each sample.
    private var allDetected = true
    private var centers = SIMD3<Double>(0, 0, 0)
    private var lastS: Double?
    private var lastGoodS: Double?
    /// The scatter was too large: the ring drains to 0 before a new hold starts.
    private var draining = false

    /// Takes the frame at `timeS`. `observation` is nil if the frame does not show the target.
    mutating func step(timeS: Double, observation: Observation?) {
        guard state != .locked else { return }
        let last = lastS ?? timeS
        lastS = timeS
        let seen = judge(observation)
        guard seen == .holding, !draining, let observation else {
            state = draining ? .moving : seen == .searching && progress > 0 ? .lost : seen
            // The drain starts after the grace, or at once for a hold that was not still.
            let from = draining ? last : max(last, (lastGoodS ?? last) + Self.graceS)
            progress = max(0, progress - max(0, timeS - from) / Self.drainS)
            if progress == 0 { clear() }
            return
        }
        state = .holding
        progress = min(1, progress + min(Self.maxStepS, max(0, timeS - last)) / Self.holdS)
        lastGoodS = timeS
        offsets.append(Self.wrap180(observation.trueAzimuthDeg - observation.measured.azimuthDeg))
        centers += Geo.enu(observation.center)
        allDetected = allDetected && observation.detected
        // The steps of the time are not exact numbers, so a full hold can end a little below 1.
        guard progress > 1 - 1e-9, offsets.count >= Self.minSamples else { return }
        let found = Self.evaluate(
            offsets, altitudeDeg: observation.trueAltitudeDeg ?? Geo.horizontal(centers).altitudeDeg,
            extraErrorDeg: observation.extraErrorDeg, detected: allDetected)
        if found.scatterDeg > Self.maxScatterDeg {
            draining = true
            state = .moving
        } else {
            result = found
            progress = 1
            state = .locked
        }
    }

    /// Says what a frame is: `.holding` is a good one.
    private func judge(_ o: Observation?) -> State {
        guard let o else { return .searching }
        if o.detected && Geo.angleBetweenDeg(o.measured, o.center) > Self.ringDeg { return .searching }
        if let altitude = o.trueAltitudeDeg {
            if altitude > Self.maxTargetAltitudeDeg { return .searching }
            if abs(o.measured.altitudeDeg - altitude) > Self.altitudeGateDeg { return .wrongHeight }
        }
        if !o.detected && !offsets.isEmpty && Geo.angleBetweenDeg(Geo.horizontal(centers), o.center) > Self.stillDeg {
            return .moving
        }
        return .holding
    }

    private mutating func clear() {
        offsets = []
        allDetected = true
        centers = SIMD3(0, 0, 0)
        lastGoodS = nil
        draining = false
    }

    /// `altitudeDeg` is the one of the target. For a landmark, nobody knows it, so it is the mean of the hold.
    private static func evaluate(_ offsets: [Double], altitudeDeg: Double, extraErrorDeg: Double, detected: Bool) -> Result {
        let radians = offsets.map { $0 * .pi / 180 }
        let mean = atan2(radians.map(sin).reduce(0, +), radians.map(cos).reduce(0, +)) * 180 / .pi
        let squares = offsets.map { pow(wrap180($0 - mean), 2) }.reduce(0, +)
        let cosine = cos(altitudeDeg * .pi / 180)
        let scatter = (squares / Double(offsets.count)).squareRoot() * cosine
        let floor = detected ? detectedFloorDeg : aimedFloorDeg
        let error = (floor * floor + scatter * scatter + extraErrorDeg * extraErrorDeg).squareRoot()
        return Result(offsetDeg: mean, errorDeg: error, scatterDeg: scatter, varianceDeg2: pow(error / cosine, 2))
    }

    /// An angle in [-180, 180).
    static func wrap180(_ deg: Double) -> Double {
        let r = (deg + 180).truncatingRemainder(dividingBy: 360)
        return (r < 0 ? r + 360 : r) - 180
    }
}

/// The tap "It's in the ring", for a target that the camera does not find. It is good for one hold: when the
/// ring is empty again, the user taps again. Without that, a phone that is only still would lock on nothing.
struct AimTap: Equatable {
    /// A tap that starts no hold ends after this time, for example at a wrong height, in seconds.
    static let waitS = 3.0

    private(set) var active = false
    private var started = false
    private var emptySinceS: Double?

    mutating func tap() { self = AimTap(active: true) }
    mutating func clear() { self = AimTap() }

    /// Takes the progress of the hold after each frame.
    mutating func update(progress: Double, timeS: Double) {
        guard active else { return }
        if progress > 0 {
            started = true
            return
        }
        let since = emptySinceS ?? timeS
        emptySinceS = since
        if started || timeS - since > Self.waitS { clear() }
    }

    init(active: Bool = false) { self.active = active }
}

/// Decides which frames can start a hold. The camera finds the sun and the moon. For all other targets, and for a
/// moon that the camera does not find, the user taps "It's in the ring". Android has the same rules in `AimEntry.kt`.
struct AimEntry: Equatable {
    /// After an undo, the target has left the ring after this time without a detection, in seconds. A detection
    /// can fail for some frames, so a shorter loss does not count.
    static let leftAfterS = 0.5
    /// A landmark stands near the horizon, so a phone that points higher is not aimed.
    static let maxLandmarkAltitudeDeg = 25.0

    private let target: LineUpTarget?
    /// After an undo, a detected body must leave the ring one time, or the hold would lock again at once.
    private(set) var mustLeave: Bool
    private(set) var tap = AimTap()
    /// True if the button "It's in the ring" has a use now.
    private(set) var asksForTap: Bool
    private var unseenSinceS: Double?

    init(_ target: LineUpTarget? = nil, undone: Bool = false) {
        self.target = target
        let leave = undone && (target == .sun || target == .moon)
        mustLeave = leave
        asksForTap = Self.needsTap(target) && !leave
    }

    private static func needsTap(_ target: LineUpTarget?) -> Bool { target != nil && target != .sun && target != .ridge }

    mutating func userTapped() {
        tap.tap()
        asksForTap = false
    }

    /// What the hold gets for a frame. `detected` is the region that the camera sees near the ring. It counts only
    /// in the ring and at the correct height, so a lamp beside the moon does not stop the user.
    mutating func observation(timeS: Double, truth: Horizontal, center: Horizontal, detected: Horizontal?, extraErrorDeg: Double = 0)
        -> AimHold.Observation?
    {
        let inRing = detected.map { Geo.angleBetweenDeg($0, center) <= AimHold.ringDeg } ?? false
        let fits = inRing && abs(detected!.altitudeDeg - truth.altitudeDeg) <= AimHold.altitudeGateDeg
        if mustLeave {
            unseenSinceS = detected == nil ? unseenSinceS ?? timeS : nil
            let unseen = unseenSinceS.map { timeS - $0 >= Self.leftAfterS } ?? false
            if unseen || detected != nil && !inRing { mustLeave = false }
        }
        asksForTap = Self.needsTap(target) && !tap.active && !mustLeave && !fits
        if mustLeave { return nil }
        if let detected, fits || !tap.active {
            return AimHold.Observation(
                measured: detected, center: center, trueAzimuthDeg: truth.azimuthDeg, trueAltitudeDeg: truth.altitudeDeg, detected: true)
        }
        guard tap.active, target != .landmark || abs(center.altitudeDeg) < Self.maxLandmarkAltitudeDeg else { return nil }
        return AimHold.Observation(
            measured: center, center: center, trueAzimuthDeg: truth.azimuthDeg,
            trueAltitudeDeg: target == .landmark ? nil : truth.altitudeDeg, detected: false, extraErrorDeg: extraErrorDeg)
    }

    /// Takes the progress of the hold after each frame. An empty ring ends the tap.
    mutating func after(progress: Double, timeS: Double) {
        tap.update(progress: progress, timeS: timeS)
    }
}

/// How far the user can trust the compass: the state of the compass button. It turns yellow above 5°
/// and quiet below 3°, so it does not flicker between the two.
struct CompassTrust: Equatable {
    static let roughAboveDeg = 5.0
    static let quietBelowDeg = 3.0

    /// True if the heading is too rough. Without an estimate, it is.
    private(set) var rough = true

    mutating func update(sigmaDeg: Double) {
        if sigmaDeg > Self.roughAboveDeg { rough = true }
        if sigmaDeg < Self.quietBelowDeg { rough = false }
    }

    /// The error for the user: minutes of the sun if `minutesPerDeg` is known and the minutes make
    /// sense, else degrees.
    static func text(sigmaDeg: Double, minutesPerDeg: Double? = nil) -> String {
        if let minutesPerDeg {
            let minutes = sigmaDeg * minutesPerDeg
            if minutes <= 90 { return String(format: "±%.0f min", minutes) }
        }
        return sigmaDeg >= 90 ? "no direction yet" : String(format: "±%.0f°", sigmaDeg)
    }
}
