package at.stefl.sternstunde

import at.stefl.almucantar.core.Horizontal
import kotlin.math.abs
import kotlin.math.sqrt

/** The alignment takes only objects to this magnitude, because the user must see them. */
const val ALIGN_MAX_MAG = 2.5

/**
 * The error of the altitude of a tap, in degrees: the tap, the tilt of the phone, and the
 * refraction. The game rotation vector gives the tilt well, so this error is small.
 */
private const val ALIGN_ALT_SIGMA_DEG = 1.5

/** The smallest and the largest error of the heading for the search, in degrees. */
private const val ALIGN_AZ_SIGMA_MIN_DEG = 5.0
private const val ALIGN_AZ_SIGMA_MAX_DEG = 90.0

/** A tapped object must be in this number of errors of the tap. */
private const val ALIGN_GATE = 3.0

/**
 * The weight of the magnitude in the score. It is small, so a brighter object wins only a near tie:
 * from a star of magnitude 2.5 to the moon, it is about one error of the tap.
 */
private const val ALIGN_MAG_WEIGHT = 0.3

/** An object for the alignment, with its true direction and its magnitude. */
class AlignCandidate(val target: Target, val direction: Horizontal, val mag: Double)

/** The result of the search: the object, or the reason that there is none. */
sealed interface AlignPick {
    data class Found(val target: Target, val direction: Horizontal) : AlignPick

    /** The selected object is not at the altitude of the tap. */
    data class SelectedElsewhere(val target: Target, val altitudeDeg: Double) : AlignPick

    data object NotFound : AlignPick
}

/**
 * Finds the object that the user tapped in the camera image. The drawn objects are not in the right
 * place, because the heading is wrong: that is the reason for the alignment. So the search does not
 * use the distance on the screen. It uses the direction of the tap: its altitude is good, and its
 * azimuth has the error of the heading ([headingSigmaDeg]).
 *
 * A selected object wins if it is at the altitude of the tap. Else the search takes the bright
 * object with the smallest difference, in units of the errors; a brighter object wins a near tie.
 *
 * [tap] is the direction of the tap with the current heading.
 */
fun pickAlignTarget(
    tap: Horizontal,
    headingSigmaDeg: Double,
    candidates: List<AlignCandidate>,
    selected: AlignCandidate?,
): AlignPick {
    if (selected != null) {
        val dAlt = abs(selected.direction.altitudeDeg - tap.altitudeDeg)
        if (dAlt <= ALIGN_GATE * ALIGN_ALT_SIGMA_DEG)
            return AlignPick.Found(selected.target, selected.direction)
    }
    val sigmaAz = headingSigmaDeg.coerceIn(ALIGN_AZ_SIGMA_MIN_DEG, ALIGN_AZ_SIGMA_MAX_DEG)
    val best =
        candidates
            .filter { it.mag <= ALIGN_MAX_MAG }
            .mapNotNull { c ->
                val alt = (c.direction.altitudeDeg - tap.altitudeDeg) / ALIGN_ALT_SIGMA_DEG
                val az = azimuthDifference(c.direction.azimuthDeg, tap.azimuthDeg) / sigmaAz
                if (abs(alt) > ALIGN_GATE || abs(az) > ALIGN_GATE) null
                else
                    c to
                        alt * alt + az * az + ALIGN_MAG_WEIGHT * c.mag.coerceIn(-3.0, ALIGN_MAX_MAG)
            }
            .minByOrNull { it.second }
            ?.first
    return when {
        best != null -> AlignPick.Found(best.target, best.direction)
        selected != null ->
            AlignPick.SelectedElsewhere(selected.target, selected.direction.altitudeDeg)
        else -> AlignPick.NotFound
    }
}

/** The difference [a] − [b] of two azimuths, from −180° to 180°. */
internal fun azimuthDifference(a: Double, b: Double): Double {
    val d = (a - b) % 360.0
    return when {
        d > 180 -> d - 360
        d < -180 -> d + 360
        else -> d
    }
}

/** The bright objects of [sky]: the stars to [ALIGN_MAX_MAG], the planets, the moon, the sun. */
fun alignCandidates(sky: SkyAt, stars: StarData): List<AlignCandidate> = buildList {
    for (i in 0 until stars.size) {
        if (stars.mag[i] > ALIGN_MAX_MAG) break
        add(AlignCandidate(Target.Star(i), sky.star(i), stars.mag[i].toDouble()))
    }
    for (p in sky.planets) add(AlignCandidate(Target.PlanetTarget(p.planet), p.direction, p.mag))
    add(AlignCandidate(Target.Moon, sky.moon.direction, -12.0))
    add(AlignCandidate(Target.Sun, sky.sun, -26.0))
}

/** The selected object as a candidate, if the user can tap it: not a constellation or a region. */
fun alignSelected(selected: Target?, sky: SkyAt): AlignCandidate? =
    when (selected) {
        null,
        is Target.ConstellationTarget,
        Target.GalacticCenter -> null
        else -> AlignCandidate(selected, selected.direction(sky), 0.0)
    }

/** The error of the heading of a variance, in degrees. */
fun headingSigma(varianceDeg2: Double): Double = sqrt(varianceDeg2.coerceAtLeast(0.0))
