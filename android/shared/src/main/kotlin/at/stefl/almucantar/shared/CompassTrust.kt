package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt

/**
 * The state of the compass button: it asks for an alignment above [ASK_DEG], and it is quiet again
 * below [QUIET_DEG], so it does not flicker between the two.
 */
object CompassTrust {
    const val ASK_DEG = 5.0
    const val QUIET_DEG = 3.0

    /** True if the button asks for an alignment. [asked] is the state before. */
    fun asks(asked: Boolean, errorDeg: Double): Boolean =
        if (asked) errorDeg >= QUIET_DEG else errorDeg > ASK_DEG
}

/** The largest error that the compass button gives in minutes. */
private const val MAX_ERROR_MINUTES = 90.0

/** The error of the sun as an app shows it: "±47 min", or "±12°" where minutes mean nothing. */
fun errorText(errorDeg: Double, minutesPerDegree: Double?): String {
    val minutes = minutesPerDegree?.let { it * errorDeg }
    return when {
        minutes != null && minutes <= MAX_ERROR_MINUTES ->
            "±${minutes.roundToInt().coerceAtLeast(1)} min"
        errorDeg >= 90 -> "no direction yet"
        else -> "±${errorDeg.roundToInt().coerceAtLeast(1)}°"
    }
}

/**
 * The minutes that the sun needs for 1° of azimuth, from two positions [secondsApart] seconds
 * apart. Null if the sun is below the horizon, or if its azimuth does not change.
 */
fun minutesPerDegree(before: Horizontal, after: Horizontal, secondsApart: Double): Double? {
    if (before.altitudeDeg < 0 || after.altitudeDeg < 0) return null
    val turn = abs(wrap180(after.azimuthDeg - before.azimuthDeg))
    if (turn < 1e-6) return null
    return secondsApart / 60 / turn
}

/** The eight directions as words, for example "southeast". */
fun compassWord(azimuthDeg: Double): String =
    listOf(
        "north",
        "northeast",
        "east",
        "southeast",
        "south",
        "southwest",
        "west",
        "northwest",
    )[(wrap360(azimuthDeg) / 45).roundToInt() % 8]

/** A height in fists at arm's length (about 10° each), for example "two fists up". */
fun fistsText(altitudeDeg: Double): String =
    when (val fists = (altitudeDeg / 10).roundToInt()) {
        in Int.MIN_VALUE..0 -> "just above the horizon"
        1 -> "one fist up"
        in 2..8 ->
            listOf("two", "three", "four", "five", "six", "seven", "eight")[fists - 2] + " fists up"
        else -> "straight up"
    }

/** The angle of a difference of azimuths at an altitude, on the sky. */
internal fun onSky(azimuthDeg: Double, altitudeDeg: Double) =
    azimuthDeg * cos(Math.toRadians(altitudeDeg))
