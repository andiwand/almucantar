package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import kotlin.math.abs

/**
 * Decides which frames can start a hold. The camera finds the sun and the moon. For all other
 * targets, and for a moon that the camera does not find, the user taps "It's in the ring": without
 * that, a still phone at the correct height would lock on nothing. The tap is good for one hold.
 *
 * With [mustLeave] (after an undo), a detected body must leave the ring one time first. If not, the
 * lock would come back at once.
 */
class AimEntry(private val kind: AimKind?, mustLeave: Boolean = false) {
    var mustLeave = mustLeave && (kind == AimKind.SUN || kind == AimKind.MOON)
        private set

    var tapped = false
        private set

    /** True if the button "It's in the ring" has a use now. */
    var asksForTap = needsTap()
        private set

    private var started = false
    private var emptySinceS = Double.NaN
    private var unseenSinceS = Double.NaN

    fun tap() {
        tapped = true
        started = false
        emptySinceS = Double.NaN
        asksForTap = false
    }

    private fun needsTap() = kind != null && kind != AimKind.SUN && kind != AimKind.RIDGE

    /** The frame for the hold. [detected] is the region that the camera sees near the ring. */
    fun frame(
        timeS: Double,
        trueAzimuthDeg: Double,
        trueAltitudeDeg: Double?,
        center: Horizontal?,
        detected: Horizontal?,
    ): HoldFrame {
        val fits =
            detected != null &&
                (trueAltitudeDeg == null ||
                    abs(detected.altitudeDeg - trueAltitudeDeg) <= AimHold.ALTITUDE_GATE_DEG)
        val inRing =
            detected != null &&
                center != null &&
                angleBetweenDeg(detected, center) <= AimHold.RING_DEG
        if (mustLeave) {
            if (detected != null) unseenSinceS = Double.NaN
            else if (unseenSinceS.isNaN()) unseenSinceS = timeS
            // A detection can fail for some frames, so a short loss is not a leave.
            if ((detected != null && !inRing) || timeS - unseenSinceS >= LEFT_AFTER_S)
                mustLeave = false
        }
        asksForTap = needsTap() && !tapped && !mustLeave && !(inRing && fits)
        // A lamp beside the moon must not stop the user who sees the moon in the ring.
        val seen = detected.takeIf { !mustLeave && !(tapped && !(fits && inRing)) }
        return HoldFrame(trueAzimuthDeg, trueAltitudeDeg, center, seen, tapped && !mustLeave)
    }

    /** Takes the [progress] of the hold after each frame. An empty ring ends the tap. */
    fun after(timeS: Double, progress: Double) {
        if (!tapped) return
        if (progress > 0) {
            started = true
            return
        }
        if (emptySinceS.isNaN()) emptySinceS = timeS
        if (started || timeS - emptySinceS > TAP_WAIT_S) {
            tapped = false
            asksForTap = needsTap()
        }
    }

    companion object {
        /** A tap that starts no hold, for example at a wrong height, ends after this time. */
        const val TAP_WAIT_S = 3.0
        const val LEFT_AFTER_S = 0.5
    }
}
