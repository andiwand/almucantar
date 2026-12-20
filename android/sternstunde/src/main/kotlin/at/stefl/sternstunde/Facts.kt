package at.stefl.sternstunde

import java.math.BigDecimal
import java.math.RoundingMode
import java.util.Locale
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

/** A fact about a thing, for example "Distance" and "8.6 light years". */
data class Fact(val label: String, val text: String)

/** The absolute V magnitude of the sun. */
private const val SUN_MAGNITUDE = 4.83

private const val LY_PER_PARSEC = 3.26156

/**
 * A number with [places] decimals (or rounded to tens and hundreds if it is negative) and a comma
 * every three digits. The exact value is rounded, half to even, as Python does it.
 */
private fun rounded(value: Double, places: Int): String {
    val number = BigDecimal(value).setScale(places, RoundingMode.HALF_EVEN)
    return String.format(Locale.ROOT, "%,.${maxOf(0, places)}f", number)
}

/** A number with some significant digits. */
private fun grouped(value: Double, digits: Int): String =
    rounded(value, digits - 1 - floor(log10(value)).toInt())

/**
 * The facts that the app calculates for a star: `star_facts` of `scripts/stars/build_stars.py`.
 * [ly] is the distance in light years, or 0 if it is not known well. [year] is the one of the sky.
 */
fun starFacts(ly: Double, mag: Double, year: Int): List<Fact> = buildList {
    if (ly == 0.0) {
        add(Fact("Distance", "not measured well"))
        return@buildList
    }
    val distance = if (ly < 100) rounded(ly, 1) else "about ${rounded(ly, 0)}"
    add(Fact("Distance", "$distance light years"))
    val left = year - ly
    if (ly < 30) {
        add(Fact("Its light left", "in ${floor(left + 0.5).toInt()}"))
    } else if (ly <= 1000) {
        val step = if (ly < 300) 10 else 50
        add(Fact("Its light left", "around ${floor(left / step + 0.5).toInt() * step}"))
    }
    val absolute = mag - 5 * log10(ly / LY_PER_PARSEC / 10)
    val power = 10.0.pow((SUN_MAGNITUDE - absolute) / 2.5)
    val text =
        when {
            power >= 1.5 -> "about ${grouped(power, if (power >= 1000) 1 else 2)} times the Sun"
            power >= 0.67 -> "about the same as the Sun"
            else -> "about ${grouped(power * 100, 1)}% of the Sun"
        }
    add(Fact("True brightness", text))
}

/** The facts of a thing, the distance first. A constellation has none. */
fun Target.facts(data: StarData, year: Int): List<Fact> =
    when (this) {
        is Target.Star ->
            starFacts(data.ly[index], data.magnitude(index), year) +
                data.names[index]?.let { data.facts[it] }.orEmpty()
        is Target.ObjectTarget -> data.objects[index].facts
        is Target.ConstellationTarget -> emptyList()
        else -> data.facts[name(data)].orEmpty()
    }
