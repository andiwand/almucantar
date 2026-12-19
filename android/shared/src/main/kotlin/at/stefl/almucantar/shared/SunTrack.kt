package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import kotlin.math.exp

/** A saturated region of one camera frame that can be the sun: its direction and angular radius. */
data class SunCandidate(val direction: Horizontal, val radiusDeg: Double)

/**
 * The sun in the camera image over time. One frame alone is not stable: the glare around the sun
 * changes its size, it breaks into pieces, and a reflection can be nearer to the calculated sun for
 * one frame. So the track stays on one region, smooths it, and keeps it for a moment when a frame
 * does not show it.
 *
 * All directions are in the orientation frame (a heading offset of 0), so a change of the heading
 * does not move the track. The same rules are in `ios/Shared/SunTrack.swift`.
 */
data class SunTrack(
    val direction: Horizontal,
    val radiusDeg: Double,
    /** The sun is at its calculated place. */
    val aligned: Boolean,
    /** False until the region is there for [SHOW_AFTER_S], so a short reflection does not show. */
    val shown: Boolean,
    val firstSeenS: Double,
    val lastSeenS: Double,
) {
    companion object {
        /**
         * A new region with a larger radius than this is an overexposed sky, not the sun (0.27°).
         */
        const val MAX_RADIUS_DEG = 3.0
        /** The glare of a known sun can grow to this radius. */
        const val MAX_TRACKED_RADIUS_DEG = 5.0
        /** The region of the next frame is at most this far from the track. */
        const val MAX_STEP_DEG = 3.0
        const val SHOW_AFTER_S = 0.3
        const val LOST_AFTER_S = 0.7
        const val TIME_CONSTANT_S = 0.15
        /** The sun counts as aligned within the first angle, and until it leaves the second one. */
        const val ALIGNED_DEG = 1.0
        const val NOT_ALIGNED_DEG = 1.5

        /**
         * The track after a frame at [timeS] with the regions [candidates]. [sun] is the calculated
         * sun, and a region farther than [maxSeparationDeg] from it is not the sun.
         */
        fun next(
            track: SunTrack?,
            candidates: List<SunCandidate>,
            sun: Horizontal,
            maxSeparationDeg: Double,
            timeS: Double,
        ): SunTrack? {
            val old = track?.takeIf {
                timeS - it.lastSeenS <= LOST_AFTER_S &&
                    angleBetweenDeg(it.direction, sun) <= maxSeparationDeg
            }
            val maxRadius = if (old == null) MAX_RADIUS_DEG else MAX_TRACKED_RADIUS_DEG
            val possible = candidates.filter {
                it.radiusDeg <= maxRadius && angleBetweenDeg(it.direction, sun) <= maxSeparationDeg
            }
            if (old == null) {
                val found =
                    possible.minByOrNull { angleBetweenDeg(it.direction, sun) } ?: return null
                return SunTrack(
                    found.direction,
                    found.radiusDeg,
                    aligned = angleBetweenDeg(found.direction, sun) <= ALIGNED_DEG,
                    shown = false,
                    firstSeenS = timeS,
                    lastSeenS = timeS,
                )
            }
            val found =
                possible
                    .minByOrNull { angleBetweenDeg(it.direction, old.direction) }
                    ?.takeIf { angleBetweenDeg(it.direction, old.direction) <= MAX_STEP_DEG }
                    ?: return old
            val part = 1 - exp(-(timeS - old.lastSeenS).coerceAtLeast(0.0) / TIME_CONSTANT_S)
            val direction = between(old.direction, found.direction, part)
            val limit = if (old.aligned) NOT_ALIGNED_DEG else ALIGNED_DEG
            return old.copy(
                direction = direction,
                radiusDeg = old.radiusDeg + (found.radiusDeg - old.radiusDeg) * part,
                aligned = angleBetweenDeg(direction, sun) <= limit,
                shown = old.shown || timeS - old.firstSeenS >= SHOW_AFTER_S,
                lastSeenS = timeS,
            )
        }

        /** The direction at the part [part] of the way from [a] to the near direction [b]. */
        private fun between(a: Horizontal, b: Horizontal, part: Double): Horizontal {
            val turn = (b.azimuthDeg - a.azimuthDeg + 540).mod(360.0) - 180
            return Horizontal(
                (a.azimuthDeg + turn * part).mod(360.0),
                a.altitudeDeg + (b.altitudeDeg - a.altitudeDeg) * part,
            )
        }
    }
}
