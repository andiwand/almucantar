package at.stefl.sternstunde

import at.stefl.almucantar.core.HorizonProfile
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.sunPosition
import at.stefl.almucantar.shared.MoonPhase
import at.stefl.almucantar.shared.angleBetweenDeg
import at.stefl.almucantar.shared.compassWord
import at.stefl.almucantar.shared.fistsText
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.roundToInt

/** The samples of a night: one every 10 minutes. */
private const val NIGHT_STEP_S = 600.0

/** The eye sees the bright stars below this altitude of the sun. */
private const val DARK_SUN_DEG = -6.0

/** The altitude of the center of the sun at sunrise and sunset. */
private const val SUNSET_DEG = -0.83

/** The night that a time belongs to: each night goes from noon to noon and has the first date. */
fun nightDate(unixUtc: Double, zone: ZoneId): LocalDate =
    Instant.ofEpochSecond(unixUtc.toLong()).atZone(zone).minusHours(12).toLocalDate()

/**
 * The strip of a night: from dusk to dawn, with the height of the sun. [sun] has altitudes at equal
 * steps, about 10 minutes. If the sun does not cross the horizon ([hasDusk] is false), it goes from
 * noon to noon.
 */
class Night(
    val startUtc: Double,
    val endUtc: Double,
    val sun: FloatArray,
    val hasDusk: Boolean,
) {
    val count: Int
        get() = sun.size

    fun time(index: Int): Double = startUtc + index * (endUtc - startUtc) / (count - 1)

    /** The place of a time on the strip, from 0 to 1. */
    fun part(unixUtc: Double): Float =
        ((unixUtc - startUtc) / (endUtc - startUtc)).toFloat().coerceIn(0f, 1f)

    /** The samples in which the stars are visible. */
    val dark: List<Int> = sun.indices.filter { sun[it] < DARK_SUN_DEG }

    companion object {
        fun of(date: LocalDate, observer: Observer, zone: ZoneId): Night {
            val start = date.atTime(12, 0).atZone(zone).toEpochSecond().toDouble()
            val end = date.plusDays(1).atTime(12, 0).atZone(zone).toEpochSecond().toDouble()
            fun sun(from: Double, to: Double): FloatArray {
                val count = ((to - from) / NIGHT_STEP_S).roundToInt().coerceAtLeast(1) + 1
                return FloatArray(count) {
                    val t = from + it * (to - from) / (count - 1)
                    sunPosition(t, observer).altitudeDeg.toFloat()
                }
            }
            val day = sun(start, end)
            val (dusk, dawn) = duskToDawn(day) ?: return Night(start, end, day, hasDusk = false)
            val span = end - start
            val (from, to) = start + dusk * span to start + dawn * span
            return Night(from, to, sun(from, to), hasDusk = true)
        }

        /**
         * The night that the strip shows at a time, with its date: the night that the time is in,
         * or the coming one in the day.
         */
        fun at(unixUtc: Double, observer: Observer, zone: ZoneId): Pair<LocalDate, Night> {
            val date = nightDate(unixUtc, zone)
            val night = of(date, observer, zone)
            // In the morning, the coming night is more useful than the one that is over.
            if (unixUtc <= night.endUtc + 60) return date to night
            return date.plusDays(1).let { it to of(it, observer, zone) }
        }
    }
}

/**
 * The time on the night [day] with the clock of [unixUtc], a time on the night [from]. Near dawn,
 * the same clock can be after the night of one season and in the night of another one. Then it is
 * the end of the night [day], so one step of the date is always one night. [nightOf] is the night
 * that the app shows at a time, and [endOf] is the end of a night.
 */
internal fun timeOnNight(
    unixUtc: Double,
    from: LocalDate,
    day: LocalDate,
    zone: ZoneId,
    nightOf: (Double) -> LocalDate,
    endOf: (LocalDate) -> Double,
): Double {
    val same =
        Instant.ofEpochSecond(unixUtc.toLong())
            .atZone(zone)
            .plusDays(ChronoUnit.DAYS.between(from, day))
            .toEpochSecond()
            .toDouble()
    // Without a dusk, a night ends at noon, and noon is already the next night.
    return if (nightOf(same) == day) same else endOf(day) - 60
}

/**
 * The sunset and the sunrise after it, as parts of the time of [sun], the altitudes of the sun at
 * equal steps from noon to noon. Null in a polar day and in a polar night.
 */
internal fun duskToDawn(sun: FloatArray): Pair<Double, Double>? {
    fun crossing(i: Int) =
        (i - 1 + (sun[i - 1] - SUNSET_DEG) / (sun[i - 1] - sun[i])) / (sun.size - 1)
    val dusk =
        (1 until sun.size).firstOrNull { sun[it - 1] > SUNSET_DEG && sun[it] <= SUNSET_DEG }
            ?: return null
    val dawn =
        (dusk + 1 until sun.size).firstOrNull { sun[it - 1] <= SUNSET_DEG && sun[it] > SUNSET_DEG }
            ?: return null
    return crossing(dusk) to crossing(dawn)
}

/** The height of a thing over a night, above the terrain if there is a profile. */
class ThingNight(
    val target: Target,
    val heights: FloatArray,
    /** The moment when the thing is highest while it is dark (for the sun: in the day). */
    val bestUtc: Double?,
    val bestDeg: Float,
)

fun Target.over(
    night: Night,
    data: StarData,
    observer: Observer,
    profile: HorizonProfile?,
): ThingNight {
    val heights =
        FloatArray(night.count) {
            val d = directionAt(data, night.time(it), observer)
            // Behind the terrain, the thing is down. The height itself is the one over the horizon.
            if (d.altitudeDeg < horizonAt(profile, d.azimuthDeg)) minOf(d.altitudeDeg.toFloat(), 0f)
            else d.altitudeDeg.toFloat()
        }
    val best = bestSample(heights, if (this is Target.Sun) heights.indices.toList() else night.dark)
    return ThingNight(this, heights, best?.let(night::time), best?.let { heights[it] } ?: 0f)
}

/** The sample with the largest height above the horizon among [allowed]. */
internal fun bestSample(heights: FloatArray, allowed: List<Int>): Int? =
    allowed.maxByOrNull { heights[it] }?.takeIf { heights[it] > 0 }

/** A thing that can be in the ring. */
class RingThing(val target: Target, val direction: Horizontal, val mag: Double)

/**
 * A magnitude is worth this part of the radius of the ring, so a bright star wins near a faint one.
 */
private const val RING_MAG_WEIGHT = 0.18

/**
 * Another thing must be better than the one in the ring by this much, so the name does not flicker.
 */
private const val RING_HYSTERESIS = 0.25

/** A thing leaves the ring at this multiple of the radius. */
private const val RING_LEAVE = 1.4

/** The radius of the ring for the shorter field of view of the screen, in degrees. */
fun ringRadiusDeg(shorterFovDeg: Double): Double = (0.08 * shorterFovDeg).coerceAtMost(5.0)

/**
 * The thing in the ring: the nearest one to the [center] of the view within [radiusDeg]; a brighter
 * one wins a near tie. The thing that had the name before ([current]) keeps it until another one is
 * clearly better.
 */
fun pickInRing(
    current: Target?,
    things: List<RingThing>,
    center: Horizontal,
    radiusDeg: Double,
): Target? {
    fun score(t: RingThing) =
        angleBetweenDeg(t.direction, center) / radiusDeg +
            RING_MAG_WEIGHT * t.mag.coerceIn(-3.0, 6.0)
    val best =
        things
            .filter { angleBetweenDeg(it.direction, center) <= radiusDeg }
            .minByOrNull { score(it) }
    val kept = things.firstOrNull { it.target == current }
    if (
        kept != null &&
            angleBetweenDeg(kept.direction, center) <= radiusDeg * RING_LEAVE &&
            (best == null || score(kept) <= score(best) + RING_HYSTERESIS)
    )
        return kept.target
    return best?.target
}

/** The things of a sky that the ring can name: what the eye sees, and not below the horizon. */
fun ringThings(sky: SkyAt, stars: StarData, profile: HorizonProfile?): List<RingThing> = buildList {
    val limit = StarLook.limitingMagnitude(sky.sun.altitudeDeg)
    fun up(d: Horizontal) = d.altitudeDeg > horizonAt(profile, d.azimuthDeg)
    for (i in 0 until stars.size) {
        if (stars.mag[i] > minOf(limit, 4.5)) break
        if (i !in stars.names) continue
        val d = sky.star(i)
        if (up(d)) add(RingThing(Target.Star(i), d, stars.mag[i].toDouble()))
    }
    // A galaxy or a cluster is there as soon as the eye sees it: it is not one of many.
    stars.objects.forEachIndexed { i, o ->
        val d = sky.skyObject(i)
        if (o.mag <= limit && up(d)) add(RingThing(Target.ObjectTarget(i), d, o.mag))
    }
    for (p in sky.planets) {
        if (p.mag <= limit && up(p.direction))
            add(RingThing(Target.PlanetTarget(p.planet), p.direction, p.mag))
    }
    if (sky.moon.fraction >= 0.02 && up(sky.moon.direction))
        add(RingThing(Target.Moon, sky.moon.direction, -4.0))
    if (up(sky.sun)) add(RingThing(Target.Sun, sky.sun, -4.0))
    // The Milky Way shows only in a dark sky.
    val center = Target.GalacticCenter.direction(sky)
    if (limit >= 3.5 && up(center)) add(RingThing(Target.GalacticCenter, center, 6.5))
}

/** The constellation of a star: the index of the one with the star in its lines, or null. */
fun StarData.constellationOf(star: Int): Int? =
    constellations.indexOfFirst { c -> c.lines.any { star in it } }.takeIf { it >= 0 }

/** The index of the constellation of an object. */
fun StarData.constellationOf(o: SkyObject): Int? =
    constellations.indexOfFirst { it.id == o.constellation }.takeIf { it >= 0 }

/** The constellation that the view brightens for a thing. */
fun Target.constellation(data: StarData): Int? =
    when (this) {
        is Target.Star -> data.constellationOf(index)
        is Target.ConstellationTarget -> index
        is Target.ObjectTarget -> data.constellationOf(data.objects[index])
        else -> null
    }

/** The color of a star that the eye sees, from its color index B−V. */
internal fun starColorWord(bv: Double): String =
    when {
        bv < -0.02 -> "Blue"
        bv < 0.3 -> "White"
        bv < 1 -> "Yellow"
        bv < 1.6 -> "Orange"
        else -> "Red"
    }

/** A planet or an object of this magnitude or fainter needs binoculars. */
internal const val BINOCULARS_MAG = 5.3

/** What a thing is, in a few words: "Red star in Orion". */
fun Target.kind(data: StarData, sky: SkyAt): String =
    when (this) {
        is Target.Star -> {
            starColorWord(data.bv[index].toDouble()) +
                " star" +
                (data.constellationOf(index)?.let { " in ${data.constellations[it].name}" } ?: "")
        }
        is Target.PlanetTarget -> {
            val mag = sky.planets.first { it.planet == planet }.mag
            if (mag >= BINOCULARS_MAG) "Planet, for binoculars" else "Planet"
        }
        is Target.ObjectTarget -> {
            val o = data.objects[index]
            o.kind + (data.constellationOf(o)?.let { " in ${data.constellations[it].name}" } ?: "")
        }
        Target.Moon -> MoonPhase.litText(sky.moon.fraction)
        Target.Sun -> "Our star"
        is Target.ConstellationTarget -> "Constellation"
        Target.GalacticCenter -> "In Sagittarius"
    }

/** The detail of a row of the search: where the thing is, and what helps to find it. */
internal fun rowText(where: String, mag: Double?, moonFraction: Double?): String =
    when {
        moonFraction != null -> "$where, ${MoonPhase.litText(moonFraction)}"
        mag != null && mag >= BINOCULARS_MAG -> "$where, for binoculars"
        else -> where
    }

/** The magnitude of a thing, or null if it has none that helps. */
fun Target.magnitude(data: StarData, sky: SkyAt): Double? =
    when (this) {
        is Target.Star -> data.mag[index].toDouble()
        is Target.PlanetTarget -> sky.planets.first { it.planet == planet }.mag
        is Target.ObjectTarget -> data.objects[index].mag
        else -> null
    }

/** True if the thing is over the horizon, or over the terrain if there is a profile. */
fun Target.isUp(sky: SkyAt, profile: HorizonProfile?): Boolean =
    direction(sky).let { it.altitudeDeg > horizonAt(profile, it.azimuthDeg) }

/** Until when a thing is up, or when it comes: "Up until 06:36", "Rises 19:20". */
fun RiseSet.text(up: Boolean, local: (Double) -> String): String =
    when {
        always == true -> "Never sets"
        always == false -> "Does not rise today"
        up -> set?.let { "Up until ${local(it)}" } ?: "Up"
        else -> rise?.let { "Rises ${local(it)}" } ?: "Down"
    }

/** The direction in words: "Southeast, almost four fists up". */
fun whereText(direction: Horizontal): String {
    val side = compassWord(direction.azimuthDeg).replaceFirstChar { it.titlecase(Locale.ROOT) }
    return if (direction.altitudeDeg < 0) "Below the horizon in the ${side.lowercase(Locale.ROOT)}"
    else "$side, ${fistsText(direction.altitudeDeg)}"
}
