package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sqrt

/** Why a hold waits, or that it is done. */
enum class HoldPhase {
    /** The target is not in the ring. */
    SEARCHING,
    HOLDING,
    /** The phone moves too much, or the samples do not agree. */
    MOVING,
    /** The target was in the ring and is gone, for example behind a cloud. */
    LOST,
    /** The thing in the ring is too high or too low for the target. */
    WRONG_HEIGHT,
    LOCKED,
}

/**
 * One frame of a hold. The measured directions are in the orientation frame (a heading offset of
 * 0), so a change of the heading does not disturb a hold.
 */
data class HoldFrame(
    /** The true azimuth of the target now. */
    val trueAzimuthDeg: Double,
    /** The true altitude of the target now, or null if it is not known (a landmark). */
    val trueAltitudeDeg: Double?,
    /** The direction of the center of the ring, or null without an orientation. */
    val center: Horizontal?,
    /** The target in the camera image, if the app found it. */
    val detected: Horizontal? = null,
    /** The user says that the target is in the ring (see [AimEntry]). */
    val tapped: Boolean = false,
)

/** The heading offset of a full hold. [errorDeg] is the error on the sky. */
data class HoldResult(
    val offsetDeg: Double,
    val errorDeg: Double,
    val scatterDeg: Double,
    val measurement: HeadingMeasurement,
)

/**
 * The hold of an alignment: the user puts the target in the ring and holds the phone still, and the
 * app takes the mean of many frames. It has no clock and no sensors. The rules and the limits are
 * in `design/2026-12-20-implementation.md`, and they are the same on iOS and on the web.
 *
 * A detected target is where the camera sees it. Without a detection, the user must say that the
 * target is in the ring, and then it is at the center of the ring. [extraErrorDeg] is a known error
 * of the target itself, for example the bearing of a landmark.
 */
class AimHold(private val extraErrorDeg: Double = 0.0) {
    var phase = HoldPhase.SEARCHING
        private set

    /** From 0 to 1. */
    var progress = 0.0
        private set

    var result: HoldResult? = null
        private set

    private class Sample(val offsetDeg: Double, val direction: Horizontal, val detected: Boolean)

    private val samples = mutableListOf<Sample>()
    private var lastS = Double.NaN
    private var badForS = 0.0
    /** The samples did not agree, so the ring drains to 0 before a new hold. */
    private var drains = false

    fun step(timeS: Double, frame: HoldFrame) {
        if (phase == HoldPhase.LOCKED) return
        val passed = if (lastS.isNaN()) 0.0 else (timeS - lastS).coerceAtLeast(0.0)
        lastS = timeS
        val measured = frame.detected ?: frame.center.takeIf { frame.tapped }
        val problem = problemOf(frame, measured)
        if (problem != null || measured == null || drains) {
            phase = problem ?: HoldPhase.MOVING
            drain(passed)
            return
        }
        phase = HoldPhase.HOLDING
        badForS = 0.0
        samples +=
            Sample(
                wrap180(frame.trueAzimuthDeg - measured.azimuthDeg),
                measured,
                frame.detected != null,
            )
        progress = (progress + passed.coerceAtMost(MAX_FRAME_S) / HOLD_S).coerceAtMost(1.0)
        if (progress >= 1.0 - 1e-9 && samples.size >= MIN_SAMPLES)
            finish(frame.trueAltitudeDeg ?: meanDirection().altitudeDeg)
    }

    private fun problemOf(frame: HoldFrame, measured: Horizontal?): HoldPhase? {
        val away = if (samples.isEmpty()) HoldPhase.SEARCHING else HoldPhase.LOST
        if (measured == null || frame.center == null) return away
        if (angleBetweenDeg(measured, frame.center) > RING_DEG) return away
        val altitude = frame.trueAltitudeDeg
        if (altitude != null && abs(measured.altitudeDeg - altitude) > ALTITUDE_GATE_DEG)
            return HoldPhase.WRONG_HEIGHT
        if (frame.detected == null && samples.isNotEmpty()) {
            if (angleBetweenDeg(measured, meanDirection()) > STILL_DEG) return HoldPhase.MOVING
        }
        return null
    }

    /** A short loss keeps the progress; then the ring drains, and the samples go away at 0. */
    private fun drain(passedS: Double) {
        val before = badForS
        badForS += passedS
        val drained = if (drains) passedS else badForS - maxOf(before, GRACE_S)
        if (drained > 0) progress -= drained / DRAIN_S
        if (progress <= 0) {
            progress = 0.0
            samples.clear()
            drains = false
        }
    }

    private fun finish(altitudeDeg: Double) {
        var x = 0.0
        var y = 0.0
        for (s in samples) {
            x += cos(Math.toRadians(s.offsetDeg))
            y += sin(Math.toRadians(s.offsetDeg))
        }
        val mean = Math.toDegrees(atan2(y, x))
        val cosAltitude = cos(Math.toRadians(altitudeDeg))
        val deviation =
            sqrt(samples.sumOf { s -> wrap180(s.offsetDeg - mean).let { it * it } } / samples.size)
        val scatter = deviation * cosAltitude
        if (scatter > MAX_SCATTER_DEG) {
            phase = HoldPhase.MOVING
            drains = true
            return
        }
        val floor = if (samples.all { it.detected }) DETECTED_FLOOR_DEG else AIMED_FLOOR_DEG
        val error = hypot(hypot(floor, scatter), extraErrorDeg)
        val azimuthError = error / cosAltitude
        result =
            HoldResult(
                wrap360(mean),
                error,
                scatter,
                HeadingMeasurement(wrap360(mean), azimuthError * azimuthError),
            )
        phase = HoldPhase.LOCKED
    }

    private fun meanDirection(): Horizontal {
        var east = 0.0
        var north = 0.0
        var up = 0.0
        for (s in samples) {
            val azimuth = Math.toRadians(s.direction.azimuthDeg)
            val altitude = Math.toRadians(s.direction.altitudeDeg)
            east += cos(altitude) * sin(azimuth)
            north += cos(altitude) * cos(azimuth)
            up += sin(altitude)
        }
        return Horizontal(
            wrap360(Math.toDegrees(atan2(east, north))),
            Math.toDegrees(atan2(up, hypot(east, north))),
        )
    }

    companion object {
        const val HOLD_S = 1.5
        const val RING_DEG = 4.0
        const val STILL_DEG = 1.5
        const val ALTITUDE_GATE_DEG = 5.0
        const val GRACE_S = 1.0
        const val DRAIN_S = 3.0
        const val MIN_SAMPLES = 15
        const val MAX_SCATTER_DEG = 1.5
        const val MAX_TARGET_ALTITUDE_DEG = 75.0
        const val DETECTED_FLOOR_DEG = 0.3
        const val AIMED_FLOOR_DEG = 0.7
        /** The longest step of the progress, so a pause does not complete a hold. */
        const val MAX_FRAME_S = 0.1
    }
}

internal fun wrap360(deg: Double) = deg.mod(360.0)

internal fun wrap180(deg: Double) = (deg + 180).mod(360.0) - 180
