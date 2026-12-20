package at.stefl.alidade

import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt

// The plan as one sentence: "The moon behind Großglockner from where I am." Each word of the plan
// opens its choices. Pure functions, the same rules as in the PWA
// (web/alidade/app/src/sentence.ts).

/** What the user wants to catch: one subject, everything in the sky, or an eclipse. */
enum class What {
    SUBJECT,
    ALL,
    ECLIPSE,
}

/** A word of the sentence that the user can change. */
enum class Word {
    WHAT,
    BEHIND,
    FROM,
    DAYS,
}

data class Plan(
    val what: What = What.ALL,
    val subject: SubjectId = SubjectId.MOON,
    /** Behind the landmark, else over the horizon with all its peaks. */
    val behindLandmark: Boolean = false,
    /** From each spot where it works, else from the one spot. */
    val wherever: Boolean = false,
)

/** A part of the sentence: plain text, or a [word] that the user can change. */
data class Part(val text: String, val word: Word? = null)

/** The name of a subject in a sentence. */
fun subjectWord(id: SubjectId): String =
    when (id) {
        SubjectId.MOON -> "moon"
        SubjectId.SUN -> "sun"
        else -> subjectOf(id).name
    }

/** "the moon", "the Milky Way", but "Venus". */
fun theSubject(id: SubjectId): String =
    when (id) {
        SubjectId.MOON,
        SubjectId.SUN,
        SubjectId.MILKY_WAY -> "the ${subjectWord(id)}"
        else -> subjectWord(id)
    }

/** The sentence of [plan]. [landmark], [from], and [days] are the words for the choices. */
fun sentence(plan: Plan, landmark: String, from: String, days: String): List<Part> {
    val spot = Part(if (plan.wherever) "wherever it works" else from, Word.FROM)
    val end = Part(".")
    if (plan.what == What.ECLIPSE)
        return listOf(Part("The next "), Part("eclipses", Word.WHAT), Part(" from "), spot, end)
    val start =
        if (plan.what == What.ALL) listOf(Part("Everything", Word.WHAT))
        else {
            val name = subjectWord(plan.subject)
            if (theSubject(plan.subject) == name) listOf(Part(name, Word.WHAT))
            else listOf(Part("The "), Part(name, Word.WHAT))
        }
    if (plan.behindLandmark)
        return start +
            listOf(Part(" behind "), Part(landmark, Word.BEHIND), Part(" from "), spot, end)
    return start +
        listOf(
            Part(" over "),
            Part("the horizon", Word.BEHIND),
            Part(" from "),
            spot,
            Part(" in "),
            Part(days, Word.DAYS),
            end,
        )
}

/**
 * A plan that the app can answer: not each combination of the words has a search. The last change
 * of the user, [changed], wins.
 */
fun settle(plan: Plan, changed: Word): Plan {
    var p = plan
    if (p.what != What.SUBJECT) {
        // A landmark needs one subject.
        if (changed == Word.WHAT) p = p.copy(behindLandmark = false, wherever = false)
        else if (p.behindLandmark || p.wherever) p = p.copy(what = What.SUBJECT)
    }
    // "Wherever it works" needs a landmark, because the line of the spots starts there.
    if (p.wherever && !p.behindLandmark)
        p = if (changed == Word.FROM) p.copy(behindLandmark = true) else p.copy(wherever = false)
    return p
}

/**
 * The plan after the spot moved. If the user [chosen] the spot, the plan is from that one spot. If
 * the app only follows the phone, the plan stays.
 */
fun planAtSpot(plan: Plan, chosen: Boolean): Plan =
    if (chosen && plan.wherever) settle(plan.copy(wherever = false), Word.FROM) else plan

/** What the alignment says while it has no location of the phone. */
fun noLocationText(allowed: Boolean, refused: Boolean, searching: Boolean): String =
    when {
        allowed && searching -> LOOKING
        allowed -> "The phone has no location now"
        refused -> "Allow the location in the Android settings"
        else -> "The spot of the shot can be far from you"
    }

const val LOOKING = "Looking for your location …"

/** The one main button of a shot. */
enum class NextStep {
    KEEP,
    NAVIGATE,
    LIVE,
}

/** At the spot, the live view is the next step. */
private const val AT_SPOT_M = 300.0

/**
 * True if the phone is at the spot, from its distance and the accuracy of its location. The user
 * can allow only the approximate location, about 2 km off, so the accuracy can be the larger limit.
 */
fun atSpot(distanceM: Double, accuracyM: Double?): Boolean =
    distanceM <= maxOf(AT_SPOT_M, accuracyM ?: 0.0)

/** The next step of a plan: keep the shot, go there, and look. */
fun nextStep(kept: Boolean, atSpot: Boolean): NextStep =
    when {
        !kept -> NextStep.KEEP
        atSpot -> NextStep.LIVE
        else -> NextStep.NAVIGATE
    }

const val MIN_FOCAL_MM = 24
const val MAX_FOCAL_MM = 600

/** The focal length at a position from 0 to 1 of the dial. Equal steps are equal zooms. */
fun focalAt(position: Float): Int {
    val mm = MIN_FOCAL_MM * (MAX_FOCAL_MM.toDouble() / MIN_FOCAL_MM).pow(position.toDouble())
    // The dial holds at the usual lenses.
    LENSES.firstOrNull { abs(dialPosition(it) - position) < 0.012f }
        ?.let {
            return it
        }
    return mm.roundToInt().coerceIn(MIN_FOCAL_MM, MAX_FOCAL_MM)
}

/** The position of a focal length on the dial, from 0 to 1. */
fun dialPosition(focalMm: Int): Float =
    (ln(focalMm.toDouble() / MIN_FOCAL_MM) / ln(MAX_FOCAL_MM.toDouble() / MIN_FOCAL_MM)).toFloat()

/** "24 min", "5 h", or "12 days" until a time, "now", or "3 h ago". */
fun untilText(seconds: Double): String {
    val s = abs(seconds)
    if (s < 60) return "now"
    val text =
        when {
            s < 5400 -> "${(s / 60).roundToInt()} min"
            s < 36 * 3600 -> "${(s / 3600).roundToInt()} h"
            else -> "${(s / 86_400).roundToInt()} days"
        }
    return if (seconds < 0) "$text ago" else text
}

/** One word for the light, from the airless altitude of the sun and its direction. */
fun lightWord(sunDeg: Double, sinks: Boolean): String =
    when {
        sunDeg >= 0 -> "Daylight"
        sunDeg < -18 -> "Night"
        sinks -> "Dusk"
        else -> "Dawn"
    }

/** "Peak to the ENE" in a sentence: "the peak to the ENE". A name of the user stays as it is. */
fun inSentence(name: String): String =
    if (name.startsWith("Peak") || name.startsWith("Landmark"))
        "the ${name.replaceFirstChar { it.lowercase() }}"
    else name
