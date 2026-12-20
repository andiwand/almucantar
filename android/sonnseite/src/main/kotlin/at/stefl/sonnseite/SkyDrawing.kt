package at.stefl.sonnseite

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import at.stefl.almucantar.core.DirectionLine
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.horizonLine
import at.stefl.almucantar.core.projectLine
import at.stefl.almucantar.shared.MoonAt
import at.stefl.almucantar.shared.MoonPhase
import at.stefl.almucantar.shared.SkyColors
import at.stefl.almucantar.shared.TerrainLines
import at.stefl.almucantar.shared.dashed
import at.stefl.almucantar.shared.drawArrow
import at.stefl.almucantar.shared.drawPolylines
import at.stefl.almucantar.shared.drawUprightText
import at.stefl.almucantar.shared.edgeIndicator
import at.stefl.almucantar.shared.fillRings
import at.stefl.almucantar.shared.screenPoint
import at.stefl.almucantar.shared.upAt
import kotlin.math.abs

/** The dark edge of the path in the day. */
private val PATH_EDGE = Color(180, 95, 6, (0.35f * 255).toInt())

/** The disc of the sun and its glow. */
private val SUN_DISC = Color(0xFFFFF4D2)
private val SUN_GLOW = Color(255, 190, 60, (0.95f * 255).toInt())

/** The terrain of the drawing. [fill] fills the area below the terrain line (sky view only). */
class Terrain(val lines: TerrainLines?, val day: TerrainDay?, val fill: Boolean)

fun DrawScope.drawSky(
    view: View,
    /** True in the sky view without the camera image. */
    skyView: Boolean,
    day: SkyDay,
    terrain: Terrain,
    guides: List<DirectionLine>,
    sun: Horizontal,
    moon: MoonAt?,
    center: Horizontal,
    /** Where the sun crosses the azimuth of the mark, or null. */
    crossing: Horizontal?,
    /** The error of the heading if the compass is rough, else 0: the path is then a soft band. */
    roughDeg: Double,
    /** False during an alignment, which has its own ring. */
    mark: Boolean = true,
    /** False during an alignment, because the camera image shows the sun itself. */
    disc: Boolean = true,
) {
    val px = density
    if (skyView) drawSkyView(view, sun)
    // The sky view is bright by day, so the labels and the helpers are dark; on the camera image
    // they are light.
    val bright = skyView && sun.altitudeDeg > BRIGHT_SUN_ALTITUDE_DEG
    val ink = if (bright) Look.ink else Color.White
    val labels = skyLabelPaint(14 * px, bold = true, bright)
    val small = skyLabelPaint(12 * px, bold = false, bright)

    // The terrain: a light fill below the terrain line in the sky view, and the line.
    val terrainLines = terrain.lines
    if (terrainLines != null) {
        if (terrain.fill) fillRings(view, terrainLines.fill, SkyColors.terrainFill)
        for (line in terrainLines.lines) {
            drawPolylines(projectLine(view, line), SkyColors.terrain, Stroke(2 * px))
        }
    }

    // The horizon with a tick every 15°, and the cardinal points upright above it. It is fainter
    // when the terrain line exists.
    val horizonColor = if (terrainLines != null) SkyColors.horizonFaint else SkyColors.horizon
    drawPolylines(horizonLine(view), horizonColor, Stroke(1.5f * px))
    for (azimuth in 0 until 360 step 15) {
        val direction = Horizontal(azimuth.toDouble(), 0.0)
        val at = screenPoint(view, direction) ?: continue
        val up = upAt(view, direction, at)
        val length = if (azimuth % 90 == 0) 10 * px else 5 * px
        drawLine(horizonColor, at, at + up * length, strokeWidth = 1.5f * px)
        val label =
            when (azimuth) {
                0 -> "N"
                90 -> "E"
                180 -> "S"
                270 -> "W"
                else -> null
            }
        if (label != null) drawUprightText(label, at, up, 16 * px, labels)
    }

    // The paths of the solstices: the band that the sun can reach in a year.
    for (guide in guides) drawPolylines(
        projectLine(view, guide),
        SkyColors.guide,
        dashed(1.5f * px, 4 * px),
    )

    // The path: dashed below the horizon, bright with a glow above.
    drawPolylines(projectLine(view, day.fullPath), SkyColors.nightPath, dashed(2 * px, 8 * px))
    // With the terrain, the parts behind the terrain are dim and dashed.
    val terrainDay = terrain.day
    for (segment in terrainDay?.visibleSegments ?: day.daySegments) {
        if (roughDeg > 0) {
            drawRoughPath(view, segment, roughDeg)
            continue
        }
        val lines = projectLine(view, segment)
        // A dark edge, a glow, and the line, so the path is easy to see on a bright sky.
        drawPolylines(lines, PATH_EDGE, Stroke(6 * px))
        drawPolylines(lines, SkyColors.glow, Stroke(12 * px))
        drawPolylines(lines, SkyColors.dayPath, Stroke(3.5f * px))
    }
    terrainDay?.hiddenSegments?.forEach {
        drawPolylines(projectLine(view, it), SkyColors.hiddenPath, dashed(3 * px, 6 * px))
    }
    for (mark in day.hourMarks) {
        val at = screenPoint(view, mark.direction) ?: continue
        drawCircle(SkyColors.dayPath, radius = 4 * px, center = at)
        drawUprightText(mark.label, at, upAt(view, mark.direction, at), 10 * px, labels)
    }
    for (mark in day.horizonMarks) {
        val at = screenPoint(view, mark.direction) ?: continue
        drawCircle(Color.White, radius = 3 * px, center = at)
        drawUprightText(mark.label, at, upAt(view, mark.direction, at), -22 * px, small)
    }
    // The visible sunrise and sunset over the terrain.
    terrainDay?.marks?.forEach { mark ->
        val at = screenPoint(view, mark.direction) ?: return@forEach
        drawCircle(SkyColors.terrain, radius = 3 * px, center = at)
        drawUprightText(mark.label, at, upAt(view, mark.direction, at), -22 * px, small)
    }

    // The line from the mark to the path (constant azimuth).
    if (crossing != null) {
        val from = center.altitudeDeg
        val steps = maxOf(2, abs(crossing.altitudeDeg - from).toInt() + 1)
        val vertical =
            (0..steps).map {
                Horizontal(center.azimuthDeg, from + (crossing.altitudeDeg - from) * it / steps)
            }
        drawPolylines(
            projectLine(view, DirectionLine.of(vertical)),
            ink,
            dashed(1.6f * px, 4 * px),
        )
        screenPoint(view, crossing)?.let {
            drawCircle(ink, radius = 9 * px, center = it, style = Stroke(2.6f * px))
        }
    }

    // The moon with its phase. The faint disc shows the dark part.
    moon?.let { m ->
        screenPoint(view, m.direction)?.let {
            drawMoon(view, m, sun, it, 11 * px)
            drawUprightText("moon", it, upAt(view, m.direction, it), 16 * px, small)
        }
    }

    if (!disc) return
    // The sun, or an arrow at the border of the screen that points to it.
    val bounds = Rect(0f, 0f, size.width, size.height).deflate(28 * px)
    val indicator = edgeIndicator(view, center, sun, bounds)
    if (indicator == null) {
        screenPoint(view, sun)?.let {
            // A soft yellow glow around the disc, as the blurred shadow of the web app.
            drawCircle(
                Brush.radialGradient(
                    0f to SUN_GLOW,
                    0.35f to SUN_GLOW.copy(alpha = 0.7f),
                    1f to SUN_GLOW.copy(alpha = 0f),
                    center = it,
                    radius = 40 * px,
                ),
                radius = 40 * px,
                center = it,
            )
            drawCircle(SUN_DISC, radius = 14 * px, center = it)
        }
    } else {
        val (at, direction) = indicator
        drawArrow(at, direction, 18 * px, SkyColors.sun)
        drawCircle(SkyColors.sun, radius = 6 * px, center = at - direction * 26f * px)
    }

    // The mark in the center, with an edge, so it is clear on a bright and on a dark sky.
    val c = Offset(size.width / 2, size.height / 2)
    if (mark) {
        val edge = if (bright) Color.White else Color.Black
        drawCircle(edge.copy(alpha = 0.35f), 20 * px, c, style = Stroke(5 * px))
        drawCircle(ink, 20 * px, c, style = Stroke(2 * px))
        drawCircle(ink, 2.6f * px, c)
    }
}

/**
 * Draws the moon at [at] with the lit part toward the sun. The direction of the sun on the screen
 * comes from a point 1° from the moon toward the sun, see [MoonPhase.towardSun].
 */
private fun DrawScope.drawMoon(
    view: View,
    moon: MoonAt,
    sun: Horizontal,
    at: Offset,
    radius: Float,
) {
    val toSun = screenPoint(view, MoonPhase.towardSun(moon.direction, sun))?.minus(at)
    val length = toSun?.getDistance() ?: 0f
    val u = if (toSun != null && length > 1e-3f) toSun / length else Offset(0f, -1f)
    val v = Offset(-u.y, u.x)
    drawCircle(SkyColors.moon.copy(alpha = 0.22f), radius = radius, center = at)
    val path = Path()
    MoonPhase.litOutline(moon.fraction).forEachIndexed { i, (x, y) ->
        val p = at + (u * x.toFloat() + v * y.toFloat()) * radius
        if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y)
    }
    path.close()
    drawPath(path, SkyColors.moon)
}

/** The path while the compass is rough: a soft band as wide as the error of the heading. */
private fun DrawScope.drawRoughPath(view: View, segment: DirectionLine, roughDeg: Double) {
    val px = density
    val step = roughDeg / BAND_LINES
    val width = (view.camera.fx * Math.toRadians(step)).toFloat() * 1.5f
    for (i in -BAND_LINES..BAND_LINES) {
        val moved = view.copy(headingOffsetDeg = view.headingOffsetDeg + i * step)
        val alpha = 0.16f * (1 - abs(i).toFloat() / (BAND_LINES + 1))
        drawPolylines(
            projectLine(moved, segment),
            SkyColors.dayPath.copy(alpha = alpha),
            Stroke(width),
        )
    }
    drawPolylines(projectLine(view, segment), SkyColors.dayPath, dashed(2.5f * px, 7 * px))
}

/** The lines of the soft band on each side of the path. */
private const val BAND_LINES = 6
