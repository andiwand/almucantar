package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer

/** A landmark stands near the horizon, so a phone that points elsewhere is not aimed yet. */
private const val MAX_LANDMARK_ALTITUDE_DEG = 25.0

/** What an alignment aims at. */
internal data class AimChoice(val kind: AimKind?, val landmark: Observer? = null)

/**
 * The target now. A lock keeps its own target until "Undo" or "Done": the [free] one can change at
 * any time, for example when the place gets a new accuracy or when the sun goes down.
 */
internal fun aimChoice(locked: AimChoice?, free: AimChoice): AimChoice = locked ?: free

/**
 * True if the hold gets the frames. After a lock, a second lock would take away the heading that
 * "Undo" restores. Behind the map of the landmarks ([picking]), the user does not aim. The ridge
 * has no hold.
 */
internal fun aimRuns(kind: AimKind?, locked: Boolean, picking: Boolean): Boolean =
    kind != null && kind != AimKind.RIDGE && !locked && !picking

/**
 * One attempt to put a target in the ring: the hold and its entry. It gives at most one
 * measurement. A new target or an "Undo" needs a new attempt.
 */
internal class AimAttempt(
    private val kind: AimKind?,
    extraErrorDeg: Double = 0.0,
    mustLeave: Boolean = false,
) {
    private val hold = AimHold(extraErrorDeg)
    val entry = AimEntry(kind, mustLeave)

    val phase: HoldPhase
        get() = hold.phase

    val progress: Double
        get() = hold.progress

    /**
     * Takes one frame, if the hold [runs] (see [aimRuns]). [target] is the true direction, [center]
     * the measured one of the ring, and [detected] the region that the camera sees. Returns the
     * measurement with the frame that completes the hold, else null.
     */
    fun step(
        runs: Boolean,
        timeS: Double,
        target: Horizontal,
        center: Horizontal?,
        detected: Horizontal?,
    ): HeadingMeasurement? {
        if (!runs || hold.phase == HoldPhase.LOCKED) return null
        val landmark = kind == AimKind.LANDMARK
        hold.step(
            timeS,
            entry.frame(
                timeS,
                target.azimuthDeg,
                target.altitudeDeg.takeIf { !landmark },
                center?.takeIf { !landmark || it.altitudeDeg < MAX_LANDMARK_ALTITUDE_DEG },
                detected.takeIf { kind == AimKind.SUN || kind == AimKind.MOON },
            ),
        )
        entry.after(timeS, hold.progress)
        return hold.result?.measurement
    }
}
