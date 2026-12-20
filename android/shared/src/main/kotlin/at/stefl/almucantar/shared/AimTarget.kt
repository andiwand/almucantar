package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HorizonProfile
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.Planet
import at.stefl.almucantar.core.moonIlluminatedFraction
import at.stefl.almucantar.core.moonPosition
import at.stefl.almucantar.core.planetMagnitude
import at.stefl.almucantar.core.planetPosition
import at.stefl.almucantar.core.sunPosition
import kotlin.math.atan
import kotlin.math.hypot

/** The kinds of targets of an alignment, in the order in which the app offers them. */
enum class AimKind {
    SUN,
    MOON,
    STAR,
    RIDGE,
    LANDMARK,
}

/**
 * A bright star or a planet at one time. [directionAt] gives its direction at another time, because
 * the sky turns during an alignment.
 */
class NightObject(
    val name: String,
    val mag: Double,
    val direction: Horizontal,
    val directionAt: (Double) -> Horizontal,
)

private const val MIN_SUN_ALTITUDE_DEG = 2.0
private const val MIN_MOON_ALTITUDE_DEG = 5.0
private const val MIN_MOON_FRACTION = 0.1
/** The stars are visible below this altitude of the sun. */
private const val MAX_SUN_ALTITUDE_FOR_STARS_DEG = -6.0
private val STAR_ALTITUDES_DEG = 15.0..65.0
/** Another object of this magnitude or brighter near the target can be taken for it. */
const val AIM_RIVAL_MAG = 2.5
private const val RIVAL_DEG = 5.0
/** A flatter terrain line does not show where it belongs. */
private const val MIN_RIDGE_RELIEF_DEG = 2.0

/**
 * The target among the [objects] of the night: the brightest one at a comfortable height that has
 * no bright neighbor. The [moon] is a neighbor too, because its light hides a star.
 */
fun pickNightObject(objects: List<NightObject>, moon: Horizontal? = null): NightObject? =
    objects
        .filter { it.mag <= AIM_RIVAL_MAG && it.direction.altitudeDeg in STAR_ALTITUDES_DEG }
        .filter { moon == null || angleBetweenDeg(it.direction, moon) >= RIVAL_DEG }
        .sortedBy { it.mag }
        .firstOrNull { o ->
            objects.none { other ->
                other !== o &&
                    other.mag <= AIM_RIVAL_MAG &&
                    angleBetweenDeg(other.direction, o.direction) < RIVAL_DEG
            }
        }

/** True if the terrain line is high and low enough to find its place on the real ridge. */
fun hasRidge(altitudeDeg: DoubleArray): Boolean {
    val known = altitudeDeg.filter { !it.isNaN() }
    return known.isNotEmpty() && known.max() - known.min() >= MIN_RIDGE_RELIEF_DEG
}

/** What the sky and the place offer now. */
class AimSky(
    val sun: Horizontal,
    val moon: Horizontal,
    val moonFraction: Double,
    /** The target of the night, or null. */
    val star: NightObject?,
    /** True if the terrain line helps, and the place is good enough for it. */
    val hasRidge: Boolean,
    /** True if the user is at a known place: the sun, the ridge, and a landmark need it. */
    val placeKnown: Boolean,
)

/**
 * The targets that work now, the first one first. Without the [camera], the user cannot put a thing
 * of the sky in the ring.
 */
fun aimTargets(sky: AimSky, camera: Boolean): List<AimKind> = buildList {
    val max = AimHold.MAX_TARGET_ALTITUDE_DEG
    if (!sky.placeKnown) return@buildList
    if (camera) {
        if (sky.sun.altitudeDeg in MIN_SUN_ALTITUDE_DEG..max) add(AimKind.SUN)
        if (
            sky.moon.altitudeDeg in MIN_MOON_ALTITUDE_DEG..max &&
                sky.moonFraction >= MIN_MOON_FRACTION
        )
            add(AimKind.MOON)
        if (sky.star != null && sky.sun.altitudeDeg < MAX_SUN_ALTITUDE_FOR_STARS_DEG)
            add(AimKind.STAR)
    }
    if (sky.hasRidge) add(AimKind.RIDGE)
    add(AimKind.LANDMARK)
}

/** The planets that the eye can see, as targets of the night at [unixUtc]. */
fun brightPlanets(unixUtc: Double, observer: Observer): List<NightObject> =
    listOf(Planet.VENUS, Planet.JUPITER, Planet.MARS, Planet.SATURN, Planet.MERCURY)
        .map { planet ->
            NightObject(
                planet.name.lowercase().replaceFirstChar { it.uppercase() },
                planetMagnitude(planet, unixUtc),
                planetPosition(planet, unixUtc, observer),
            ) {
                planetPosition(planet, it, observer)
            }
        }
        .filter { it.mag <= AIM_RIVAL_MAG }

/**
 * The sky for an alignment at [unixUtc]. [stars] are the bright stars, if the app has them, without
 * the planets.
 */
fun aimSky(
    unixUtc: Double,
    place: Place,
    profile: HorizonProfile?,
    stars: List<NightObject>,
): AimSky {
    val moon = moonPosition(unixUtc, place.observer)
    return AimSky(
        sunPosition(unixUtc, place.observer),
        moon,
        moonIlluminatedFraction(unixUtc),
        pickNightObject(stars + brightPlanets(unixUtc, place.observer), moon),
        profile != null &&
            hasRidge(profile.altitudeDeg) &&
            ridgeErrorDeg(place.accuracyM) <= CompassTrust.ASK_DEG,
        place.isKnown,
    )
}

/** The error of a terrain line that the user dragged onto the real ridge. */
private const val RIDGE_DRAG_ERROR_DEG = 1.0
/** The usual distance of a ridge that the user sees. */
private const val RIDGE_DISTANCE_M = 10_000.0

/**
 * The error of a lock on the ridge, in degrees. The terrain line is the one of the place, so the
 * error of the place ([accuracyM], or null) turns it.
 */
fun ridgeErrorDeg(accuracyM: Double?): Double =
    hypot(
        RIDGE_DRAG_ERROR_DEG,
        Math.toDegrees(atan((accuracyM ?: DROPPED_PLACE_ERROR_M) / RIDGE_DISTANCE_M)),
    )

/** The assumed error of a place without an accuracy, for example from the map, in meters. */
private const val DROPPED_PLACE_ERROR_M = 500.0
private const val MIN_LANDMARK_DISTANCE_M = 50.0

/**
 * The error of the bearing of a landmark at a distance, in degrees: an error e of the place at a
 * distance d is atan(e / d). [accuracyM] is the error of the place, or null.
 */
fun landmarkErrorDeg(distanceM: Double, accuracyM: Double?): Double =
    Math.toDegrees(
        atan(
            ((accuracyM ?: DROPPED_PLACE_ERROR_M) + 5.0) /
                distanceM.coerceAtLeast(MIN_LANDMARK_DISTANCE_M)
        )
    )

/**
 * False for a landmark whose lock has an error above the limit of the compass button, so the button
 * stays yellow after it.
 */
fun landmarkIsFarEnough(distanceM: Double, accuracyM: Double?): Boolean =
    hypot(landmarkErrorDeg(distanceM, accuracyM), AimHold.AIMED_FLOOR_DEG) <= CompassTrust.ASK_DEG
