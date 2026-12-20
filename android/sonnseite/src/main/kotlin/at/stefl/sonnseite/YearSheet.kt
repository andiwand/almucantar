package at.stefl.sonnseite

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.TimeMatch
import at.stefl.almucantar.core.findAzimuthTimes
import at.stefl.almucantar.core.sunPosition
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.WideButton
import at.stefl.almucantar.shared.compassWord
import at.stefl.almucantar.shared.dashed
import at.stefl.almucantar.shared.dayBounds
import at.stefl.almucantar.shared.labelPaint
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The days between two samples of a year. */
private const val YEAR_STEP_DAYS = 5

/**
 * The heights of the sun in the direction of a mark over a calendar year, one value every
 * [YEAR_STEP_DAYS] days. A day without a crossing has -90°.
 */
internal fun yearHeights(
    observer: Observer,
    azimuthDeg: Double,
    year: Int,
    zone: ZoneId,
): FloatArray {
    val first = LocalDate.of(year, 1, 1)
    return FloatArray(first.lengthOfYear() / YEAR_STEP_DAYS + 1) { i ->
        val (start, end) = dayBounds(first.plusDays(i.toLong() * YEAR_STEP_DAYS), zone)
        findAzimuthTimes(observer, azimuthDeg, start, end)
            .maxOfOrNull { it.sun.altitudeDeg }
            ?.toFloat() ?: -90f
    }
}

/**
 * The season in which the sun is above a mark, as a sentence. [days] are the two days of the year
 * (1 to 366) when the sun goes through the mark, or less. [aboveAt] tells for a day of the year if
 * the sun is above the mark, and [name] names the day.
 */
internal fun seasonText(
    days: List<Int>,
    aboveAt: (Int) -> Boolean,
    name: (Int) -> String,
): String {
    val sorted = days.distinct().sorted()
    if (sorted.size < 2) {
        return if (aboveAt(172) && aboveAt(355)) "The sun is above your mark on every day."
        else if (sorted.isEmpty() && !aboveAt(172) && !aboveAt(355))
            "The sun never gets as high as your mark."
        else "The sun touches your mark around the longest or the shortest day."
    }
    val (a, b) = sorted.first() to sorted.last()
    return if (aboveAt((a + b) / 2)) "The sun is above your mark from ${name(a)} to ${name(b)}."
    else "The sun is above your mark from ${name(b)} to ${name(a)}."
}

private fun longDate() = DateTimeFormatter.ofPattern("d MMMM", Locale.getDefault())

internal fun monthName() = DateTimeFormatter.ofPattern("MMM", Locale.getDefault())

/** The dates of a year when the sun goes through [mark]. */
internal class YearAnswer(val mark: Horizontal, val dates: List<TimeMatch>)

/** The dates of [mark], or null while the app has only the answer of an older mark. */
internal fun YearAnswer?.datesFor(mark: Horizontal): List<TimeMatch>? =
    this?.takeIf { it.mark == mark }?.dates

/**
 * "The sun at your mark": the answer for the whole year. [dates] is null while the app looks for
 * them. [onShow] shows the sky at a time.
 */
@Composable
fun YearSheet(
    mark: Horizontal,
    observer: Observer,
    today: LocalDate,
    zone: ZoneId,
    dates: List<TimeMatch>?,
    onShow: (Double) -> Unit,
    onClose: () -> Unit,
) {
    val skin = LocalSkin.current
    val heights by
        produceState<FloatArray?>(null, mark, observer, today.year, zone) {
            value =
                withContext(Dispatchers.Default) {
                    yearHeights(observer, mark.azimuthDeg, today.year, zone)
                }
        }
    val format = longDate()
    fun date(t: Double) = Instant.ofEpochSecond(t.toLong()).atZone(zone).toLocalDate()
    Sheet("The sun at your mark", onClose) {
        SheetTitle(
            "The sun at your mark",
            "Looking %s, %.0f° up".format(compassWord(mark.azimuthDeg), mark.altitudeDeg),
        )
        val h = heights
        val season =
            when {
                mark.altitudeDeg < 0 -> "Your mark is below the horizon."
                h == null || dates == null -> "…"
                else ->
                    seasonText(
                        dates.map { date(it.unixUtc).dayOfYear },
                        { h[(it / YEAR_STEP_DAYS).coerceIn(0, h.size - 1)] > mark.altitudeDeg },
                        { format.format(LocalDate.ofYearDay(today.year, it)) },
                    )
            }
        // Each part has its space from the start, so nothing moves when the answer comes.
        val textPx = with(LocalDensity.current) { 12.sp.toPx() }
        val months = monthName()
        val names = listOf(1, 3, 5, 7, 9, 11).map { months.format(LocalDate.of(2026, it, 1)) }
        val marks =
            dates.orEmpty().map {
                date(it.unixUtc).let { d -> (d.dayOfYear - 1) / 365f to shortDate().format(d) }
            }
        Canvas(
            Modifier.padding(top = 18.dp, bottom = 12.dp).fillMaxWidth().height(190.dp).semantics {
                contentDescription = season
            }
        ) {
            if (h != null)
                drawYear(h, mark.altitudeDeg.toFloat(), marks, names, skin.accent, textPx)
        }
        Text(season, color = skin.ink, fontSize = 17.sp, minLines = 2)
        // The next date first: it is the one that the user waits for.
        dates
            .orEmpty()
            .sortedBy { it.unixUtc }
            .forEachIndexed { i, match ->
                WideButton(
                    "Show ${format.format(date(match.unixUtc))}, " +
                        SkyDay.formatTime(match.unixUtc, zone),
                    { onShow(match.unixUtc) },
                    Modifier.padding(top = if (i == 0) 18.dp else 10.dp).fillMaxWidth(),
                    primary = i == 0,
                )
            }
        // Without a date, and while the app looks for them, the two buttons keep their space.
        if (mark.altitudeDeg >= 0)
            for (i in dates.orEmpty().size..1) {
                WideButton(
                    "…",
                    {},
                    Modifier.padding(top = if (i == 0) 18.dp else 10.dp)
                        .fillMaxWidth()
                        .alpha(if (dates == null) 1f else 0f)
                        .clearAndSetSemantics {},
                    primary = i == 0,
                    enabled = false,
                )
            }
    }
}

internal fun shortDate() = DateTimeFormatter.ofPattern("d MMM", Locale.getDefault())

/** The heights over the year, bright above the mark, with the dates at the mark. */
private fun DrawScope.drawYear(
    heights: FloatArray,
    mark: Float,
    dates: List<Pair<Float, String>>,
    months: List<String>,
    color: Color,
    textPx: Float,
) {
    val base = size.height - textPx * 1.9f
    val top = maxOf(heights.max(), mark, 10f) * 1.12f
    fun y(deg: Float) = base * (1 - deg.coerceAtLeast(0f) / top)
    val hill = Path()
    hill.moveTo(0f, base)
    heights.forEachIndexed { i, h -> hill.lineTo(size.width * i / (heights.size - 1), y(h)) }
    hill.lineTo(size.width, base)
    hill.close()
    val line = y(mark)
    clipRect(bottom = line) { drawPath(hill, color) }
    clipRect(top = line) { drawPath(hill, color.copy(alpha = 0.28f)) }
    drawLine(Color(0x80FFFFFF), Offset(0f, base), Offset(size.width, base), 1.dp.toPx())
    if (mark >= 0)
        drawLine(
            Color.White,
            Offset(0f, line),
            Offset(size.width, line),
            1.8f.dp.toPx(),
            pathEffect = dashed(1f, 4.dp.toPx()).pathEffect,
        )
    val canvas = drawContext.canvas.nativeCanvas
    for ((x, label) in dates) {
        val at = Offset(x * size.width, line)
        drawCircle(Color.White, 6.5f.dp.toPx(), at)
        val paint = labelPaint(textPx * 1.12f)
        val half = paint.measureText(label) / 2
        // The label goes away from the middle of the year, where the hill is.
        val side = if (x < 0.5f) -1 else 1
        canvas.drawText(
            label,
            (at.x + side * (half + 4.dp.toPx())).coerceIn(half, size.width - half),
            at.y - 10.dp.toPx(),
            paint,
        )
    }
    months.forEachIndexed { i, name ->
        canvas.drawText(
            name,
            size.width * (i * 2 + 0.5f) / 12,
            size.height - textPx * 0.4f,
            labelPaint(textPx, bold = false),
        )
    }
}

/** The length of the day (0 to 1) on days from today, one value every [stepDays] days. */
internal fun dayLengths(
    observer: Observer,
    today: LocalDate,
    days: IntRange,
    stepDays: Int,
    zone: ZoneId,
): FloatArray {
    val starts = (days.first..days.last step stepDays).toList()
    return FloatArray(starts.size) { i ->
        val (start, end) = dayBounds(today.plusDays(starts[i].toLong()), zone)
        // Every 20 minutes is exact enough for a band of some pixels.
        val count = ((end - start) / 1200).roundToInt()
        (0 until count).count { sunPosition(start + it * 1200.0, observer).altitudeDeg > -0.83 } /
            count.toFloat()
    }
}

/** The band of the year: wide in summer and thin in winter, with the names of the months. */
internal fun DrawScope.drawYearBand(
    lengths: FloatArray,
    months: List<Pair<Float, String>>,
    color: Color,
    textPx: Float,
) {
    val middle = size.height / 2
    val band = Path()
    fun half(v: Float) = (0.16f + 0.84f * v) * (middle - 4.dp.toPx())
    lengths.forEachIndexed { i, v ->
        val x = size.width * i / (lengths.size - 1)
        if (i == 0) band.moveTo(x, middle - half(v)) else band.lineTo(x, middle - half(v))
    }
    for (i in lengths.indices.reversed()) {
        band.lineTo(size.width * i / (lengths.size - 1), middle + half(lengths[i]))
    }
    band.close()
    drawPath(band, color.copy(alpha = 0.55f))
    val paint = labelPaint(textPx, bold = true)
    for ((x, name) in months) {
        val half = paint.measureText(name) / 2
        drawContext.canvas.nativeCanvas.drawText(
            name,
            (x * size.width).coerceIn(half + 2.dp.toPx(), size.width - half - 2.dp.toPx()),
            middle + textPx * 0.36f,
            paint,
        )
    }
}
