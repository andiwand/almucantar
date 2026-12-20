import Combine
import CoreMotion
import Foundation
import Almucantar

/// The orientation from CoreMotion and the heading filter of the core (the same design as the
/// Android app: PLAN.md, section 5.4a).
///
/// The reference frame xArbitraryCorrectedZVertical has z up and an arbitrary x; the heading
/// filter estimates the offset to true north, the hard-iron bias, and a local disturbance. iOS
/// gives a calibrated magnetic field only with a reference frame that uses the magnetometer, so
/// this one uses it a little for the drift. iOS does not give its bias estimate, so the filter
/// starts with a bias of 0 and corrects the error that the OS calibration leaves. A sun tap also
/// corrects that bias, so the magnetometer does not pull the offset back.
///
/// The screens draw with `shownOffsetDeg`, not with the offset of `estimate`: it glides to each new
/// offset of the filter (see `OffsetGlide`), so the sky does not jump once per second.
@MainActor
final class MotionTracker: ObservableObject {
    @Published private(set) var deviceToFrame: Almucantar.Quaternion?
    @Published private(set) var estimate = HeadingEstimate()
    /// The heading offset for the view: it glides to the offset of `estimate`.
    @Published private(set) var shownOffsetDeg = 0.0
    @Published private(set) var available = true
    /// True if the heading is too rough to trust: the compass button is yellow.
    @Published private(set) var rough = true
    /// The error of the heading in degrees.
    var sigmaDeg: Double { estimate.varianceDeg2.squareRoot() }

    var observer = Observer(latitudeDeg: 48.2082, longitudeDeg: 16.3738)

    private let manager = CMMotionManager()
    private var filter: HeadingFilter?
    private var trust = CompassTrust()
    /// The heading from before the last lock, for `undoLock()`.
    private var beforeLock: (filter: HeadingFilter?, estimate: HeadingEstimate, timeS: TimeInterval?)?
    private var glide = OffsetGlide()
    private var lastTimestamp: TimeInterval?
    private var pendingDtS = 0.0
    private var lastMagnetometerUpdate: TimeInterval = 0
    /// Whether CMAttitude.quaternion rotates from the reference frame to the device (true), or
    /// the other way round. Apple does not say clearly, so the tracker finds it from gravity.
    private var conjugate: Bool?

    func start() {
        guard manager.isDeviceMotionAvailable else {
            available = false
            return
        }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(using: .xArbitraryCorrectedZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            MainActor.assumeIsolated { self.update(motion) }
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }

    /// The demo mode of the store screenshots: a fixed orientation and a fixed heading, without
    /// sensors. With `live`, it publishes the orientation 60 times per second, as the sensors do.
    func startDemo(deviceToFrame q: Almucantar.Quaternion, headingSigmaDeg: Double, live: Bool = false) {
        available = true
        deviceToFrame = q
        estimate = HeadingEstimate(offsetDeg: 0, varianceDeg2: headingSigmaDeg * headingSigmaDeg)
        glide.jump(estimate.offsetDeg)
        shownOffsetDeg = glide.offsetDeg
        updateTrust()
        guard live else { return }
        demoTimer = Timer.publish(every: 1 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.deviceToFrame = q }
    }

    private var demoTimer: AnyCancellable?

    /// The error that is left in a field that the OS calibrated, in µT.
    private static let calibratedBiasSigmaUt = 5.0

    /// Combines the result of a hold with the heading, and keeps the heading from before it.
    func lock(_ measurement: HeadingMeasurement) {
        beforeLock = (filter, estimate, lastTimestamp)
        apply(measurement)
    }

    /// Puts back the heading from before the last lock, with the time since then as a prediction.
    func undoLock() {
        guard let before = beforeLock else { return }
        beforeLock = nil
        pendingDtS = 0
        filter = before.filter
        estimate = before.estimate
        if let f = before.filter, let then = before.timeS, let now = lastTimestamp, now > then {
            filter = (try? headingFilterPredict(f, dtS: now - then)) ?? f
            estimate = filter?.estimate ?? before.estimate
        }
        glide.jump(estimate.offsetDeg)
        shownOffsetDeg = glide.offsetDeg
        updateTrust()
    }

    /// Ends the time in which `undoLock()` works.
    func keepLock() { beforeLock = nil }

    private func updateTrust() {
        trust.update(sigmaDeg: sigmaDeg)
        if rough != trust.rough { rough = trust.rough }
    }

    /// A heading that differs from the measurement of the user by more than this many combined errors is wrong.
    private static let wrongAfterSigmas = 3.0

    /// Combines a measurement of the user with the heading. After a wrong heading, the filter starts again: it also
    /// learned a wrong bias of the magnetometer, which would pull the heading back in the next minutes.
    func apply(_ measurement: HeadingMeasurement) {
        guard let start = startedFilter() else { return }
        var f = predicted(start)
        let combined = (f.varianceDeg2 + measurement.varianceDeg2).squareRoot()
        if abs(AimHold.wrap180(measurement.offsetDeg - f.offsetDeg)) > Self.wrongAfterSigmas * combined, let fresh = Self.freshFilter() {
            f = fresh
        }
        guard let updated = try? headingFilterUpdate(f, measurement) else { return }
        set(updated)
    }

    private func startedFilter() -> HeadingFilter? { filter ?? Self.freshFilter() }

    private static func freshFilter() -> HeadingFilter? {
        try? headingFilterStart(biasUt: Vector3(x: 0, y: 0, z: 0), biasSigmaUt: calibratedBiasSigmaUt)
    }

    /// A sample of the magnetometer `dtS` seconds after the last step of the filter.
    func addField(_ fieldUt: Vector3, deviceToFrame q: Almucantar.Quaternion, unixUtc: Double, dtS: Double = 0) {
        pendingDtS += dtS
        guard let start = startedFilter(),
            let updated = try? headingFilterUpdateMagnetometer(
                predicted(start), deviceToFrame: q, fieldUt: fieldUt, observer: observer, unixUtc: unixUtc)
        else { return }
        set(updated)
    }

    private func predicted(_ f: HeadingFilter) -> HeadingFilter {
        let dt = pendingDtS
        pendingDtS = 0
        guard dt > 0 else { return f }
        return (try? headingFilterPredict(f, dtS: dt)) ?? f
    }

    private func set(_ f: HeadingFilter) {
        // The first offset of the filter replaces the arbitrary offset 0 at once.
        if filter == nil {
            glide.jump(f.estimate.offsetDeg)
            shownOffsetDeg = glide.offsetDeg
        }
        filter = f
        estimate = f.estimate
        updateTrust()
    }

    private func update(_ motion: CMDeviceMotion) {
        let a = motion.attitude.quaternion
        var q = Almucantar.Quaternion(w: a.w, x: a.x, y: a.y, z: a.z)
        if conjugate == nil { conjugate = Self.needsConjugate(q, gravity: motion.gravity) }  // nil until the tilt is clear
        if conjugate == true { q = Almucantar.Quaternion(w: q.w, x: -q.x, y: -q.y, z: -q.z) }

        var dt = 0.0
        if let last = lastTimestamp, motion.timestamp > last {
            dt = motion.timestamp - last
            pendingDtS += dt
        }
        lastTimestamp = motion.timestamp
        deviceToFrame = q
        // The prediction copies the covariance, so it runs at most ten times per second.
        if pendingDtS >= 0.1, let f = filter { set(predicted(f)) }

        // The disturbance model of the filter assumes about one sample per second.
        let field = motion.magneticField
        if field.accuracy != .uncalibrated, motion.timestamp - lastMagnetometerUpdate >= 1 {
            lastMagnetometerUpdate = motion.timestamp
            addField(
                Vector3(x: field.field.x, y: field.field.y, z: field.field.z), deviceToFrame: q,
                unixUtc: Date().timeIntervalSince1970)
        }

        // Until the filter has a first offset, the view shows the offset 0 of the frame.
        if filter != nil {
            glide.follow(estimate.offsetDeg, dtS: dt)
            shownOffsetDeg = glide.offsetDeg
        }
    }

    /// The gravity of CoreMotion points down, in the device frame. With the correct direction of
    /// the quaternion, rotating "down" of the frame into the device frame gives that vector. The
    /// two directions give almost the same vector if the device is nearly flat, so the function
    /// decides only if they differ clearly (a tilt of more than about 30°), else it returns nil.
    static func needsConjugate(_ q: Almucantar.Quaternion, gravity: CMAcceleration) -> Bool? {
        let down = (x: 0.0, y: 0.0, z: -1.0)
        let dot = { (v: (x: Double, y: Double, z: Double)) in v.x * gravity.x + v.y * gravity.y + v.z * gravity.z }
        // q rotates from the device to the frame, so its inverse rotates "down" into the device.
        let asGiven = dot(rotate(Almucantar.Quaternion(w: q.w, x: -q.x, y: -q.y, z: -q.z), down))
        let conjugated = dot(rotate(q, down))
        return abs(asGiven - conjugated) > 0.5 ? conjugated > asGiven : nil
    }

    static func rotate(_ q: Almucantar.Quaternion, _ v: (x: Double, y: Double, z: Double)) -> (x: Double, y: Double, z: Double) {
        // v' = v + 2 u × (u × v + w v)
        let u = (x: q.x, y: q.y, z: q.z)
        let t = (
            x: u.y * v.z - u.z * v.y + q.w * v.x, y: u.z * v.x - u.x * v.z + q.w * v.y,
            z: u.x * v.y - u.y * v.x + q.w * v.z
        )
        return (
            x: v.x + 2 * (u.y * t.z - u.z * t.y), y: v.y + 2 * (u.z * t.x - u.x * t.z),
            z: v.z + 2 * (u.x * t.y - u.y * t.x)
        )
    }
}

/// The heading offset that the screen shows. The heading filter changes its offset once per second,
/// in steps of some degrees while it calibrates the magnetometer. So the shown offset glides to the
/// offset of the filter, and the sky does not jump. Only the offset glides: the orientation of the
/// device goes to the screen without a delay, so the overlay stays on the camera image in a turn.
///
/// The same rules are in `android/shared/src/main/kotlin/at/stefl/almucantar/shared/OffsetGlide.kt`.
struct OffsetGlide {
    /// The time constant of the glide: after 1 s (the next filter step), 92 % of a step is done.
    static let timeConstantS = 0.4
    /// A step of the offset larger than this jumps at once.
    static let jumpDeg = 45.0
    /// The longest time step: after a pause of the sensors, the glide does not jump.
    static let maxStepS = 0.1

    /// The shown offset in degrees, in [0, 360).
    private(set) var offsetDeg = 0.0
    private var started = false

    /// Sets the shown offset to `targetDeg` at once, for example for the first estimate.
    mutating func jump(_ targetDeg: Double) {
        offsetDeg = Self.wrap360(targetDeg)
        started = true
    }

    /// Moves the shown offset toward `targetDeg` for a time step of `dtS` seconds. A step larger
    /// than `jumpDeg` does not glide, because a glide over a large angle looks like a turn of the
    /// sky.
    mutating func follow(_ targetDeg: Double, dtS: Double) {
        let difference = Self.wrap180(targetDeg - offsetDeg)
        if !started || abs(difference) > Self.jumpDeg {
            jump(targetDeg)
            return
        }
        let dt = min(max(dtS, 0), Self.maxStepS)
        offsetDeg = Self.wrap360(offsetDeg + difference * (1 - exp(-dt / Self.timeConstantS)))
    }

    private static func wrap360(_ deg: Double) -> Double {
        let r = deg.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    private static func wrap180(_ deg: Double) -> Double {
        (deg.truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
    }
}
