package at.stefl.sonnseite

import java.time.LocalDate
import kotlin.math.roundToInt

/**
 * The day and the minute that the user chose; null follows the clock. The day is a date, so it does
 * not move when midnight passes.
 */
internal data class ChosenTime(val date: LocalDate? = null, val minute: Int? = null) {
    /** True if the app shows the time now. */
    val live: Boolean
        get() = date == null && minute == null

    fun dateOn(today: LocalDate): LocalDate = date ?: today

    fun withMinute(minute: Int, today: LocalDate) = ChosenTime(dateOn(today), minute)

    /** The way back to today with the strip of the year is also the way back to now. */
    fun withDate(date: LocalDate, today: LocalDate) =
        if (date == today && minute == null) ChosenTime() else copy(date = date)
}

/** The days of the year strip, from today. */
internal val YEAR_DAYS = -60..365

private val YEAR_SPAN = (YEAR_DAYS.last - YEAR_DAYS.first).toFloat()

/** One day, as a part of the year strip. */
internal val YEAR_DAY_STEP = 1 / YEAR_SPAN

/** The place of a day on the year strip, from 0 to 1. [day] counts from today. */
internal fun yearPart(day: Int): Float = ((day - YEAR_DAYS.first) / YEAR_SPAN).coerceIn(0f, 1f)

/** The day at a place of the year strip. */
internal fun yearDay(part: Float): Int = (part * YEAR_SPAN).roundToInt() + YEAR_DAYS.first

/** The place of the bubble beside the mark, in dp. [left] is from the left border. */
internal class BubbleSpan(val left: Float, val minWidth: Float, val maxWidth: Float)

private const val BUBBLE_GAP_DP = 20f
private const val BUBBLE_BORDER_DP = 12f

/**
 * Where the bubble is on a screen of the width [screenDp]: to the right of the mark, which is in
 * the center. On a narrow screen it is narrower, and it never goes over the border. [widthDp] is
 * its width, when it is known.
 */
internal fun bubbleSpan(screenDp: Float, widthDp: Float? = null): BubbleSpan {
    val start = screenDp / 2 + BUBBLE_GAP_DP
    val max = (screenDp - BUBBLE_BORDER_DP - start).coerceIn(140f, 188f)
    val left = minOf(start, screenDp - BUBBLE_BORDER_DP - (widthDp ?: max))
    return BubbleSpan(left.coerceAtLeast(0f), minOf(170f, max), max)
}
