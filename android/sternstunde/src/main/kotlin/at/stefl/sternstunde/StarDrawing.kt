package at.stefl.sternstunde

import android.graphics.Paint
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PointMode
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import at.stefl.almucantar.core.HorizonProfile
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.horizonLine
import at.stefl.almucantar.core.projectLine
import at.stefl.almucantar.core.projectPoints
import at.stefl.almucantar.core.unproject
import at.stefl.almucantar.shared.MilkyWay
import at.stefl.almucantar.shared.MoonAt
import at.stefl.almucantar.shared.MoonPhase
import at.stefl.almucantar.shared.TerrainLines
import at.stefl.almucantar.shared.dashed
import at.stefl.almucantar.shared.drawArrow
import at.stefl.almucantar.shared.drawPolylines
import at.stefl.almucantar.shared.drawUprightText
import at.stefl.almucantar.shared.edgeIndicator
import at.stefl.almucantar.shared.fillRings
import at.stefl.almucantar.shared.labelPaint
import at.stefl.almucantar.shared.screenPoint
import at.stefl.almucantar.shared.upAt
import kotlin.math.hypot

/** An object on the screen, for a tap. A brighter object wins a tap between two. */
class Hit(val target: Target, val at: Offset, val mag: Double)

/** The object nearest to [at] within [radius] pixels; a brighter object wins a near tie. */
fun nearest(hits: List<Hit>, at: Offset, radius: Float): Hit? =
    hits
        .filter { (it.at - at).getDistance() <= radius }
        .minByOrNull { (it.at - at).getDistance() + 3 * it.mag.toFloat() }

/** The color of the sky without the camera, from the altitude of the sun. */
private fun skyColor(sunAltitudeDeg: Double): Color {
    val stops =
        listOf(
            -18.0 to Color(5, 9, 22),
            -12.0 to Color(10, 18, 42),
            -6.0 to Color(24, 40, 82),
            0.0 to Color(44, 74, 130),
            10.0 to Color(52, 104, 170),
        )
    val a = sunAltitudeDeg.coerceIn(-18.0, 10.0)
    for (i in 1 until stops.size) {
        val (a1, c1) = stops[i]
        if (a <= a1) {
            val (a0, c0) = stops[i - 1]
            val t = ((a - a0) / (a1 - a0)).toFloat()
            return Color(
                c0.red + (c1.red - c0.red) * t,
                c0.green + (c1.green - c0.green) * t,
                c0.blue + (c1.blue - c0.blue) * t,
            )
        }
    }
    return stops.last().second
}

/** An object of this magnitude or fainter shows its name only in the ring. */
private const val OBJECT_NAME_MAG = 4.5

private val constellationColor = Color(0x617FAAFF)
private val brightConstellationColor = Color(0xE69DB8FF)
private val objectColor = Color(200, 215, 255)
private val selectionColor = Color(0xFF7FD8FF)

/** The stars fade out to the limit of the sky. */
private fun fade(limit: Double, mag: Double): Float =
    (0.35 + (limit - mag) / 1.5).coerceIn(0.0, 1.0).toFloat()

/** A copy of the shared label paint with another color. */
private fun tintedPaint(sizePx: Float, bold: Boolean, color: Color): Paint =
    Paint(labelPaint(sizePx, bold)).apply { this.color = color.toArgb() }

/**
 * Draws the sky: the Milky Way, the constellation lines, the galaxies and the clusters, the stars,
 * the names, the path of the selected body, the planets, the moon, the sun, the horizon, the
 * terrain, and the selection. Objects below the horizon or behind the terrain are dim, so the user
 * can still find them. Each drawn object goes into [hits].
 */
fun DrawScope.drawStarSky(
    view: View,
    sky: SkyAt,
    stars: StarData,
    milkyWay: MilkyWay,
    terrainLines: TerrainLines?,
    profile: HorizonProfile?,
    cameraOn: Boolean,
    linesOn: Boolean,
    selected: Target?,
    path: BodyPath?,
    hits: MutableList<Hit>,
    /** The constellation that is brighter than the others, or null. */
    bright: Int? = null,
    /** False during an alignment: the camera image is enough for the bodies. */
    marks: Boolean = true,
    /** A star or a planet that has its name already, as the target of an alignment. */
    unnamed: String? = null,
) {
    val dp = density
    if (!cameraOn) drawRect(skyColor(sky.sun.altitudeDeg))
    val limit = StarLook.limitingMagnitude(sky.sun.altitudeDeg)
    val hidden = { d: Horizontal -> d.altitudeDeg < horizonAt(profile, d.azimuthDeg) }

    // The Milky Way: soft clouds and fine grains, added on top of each other, only in a dark sky.
    // The air near the horizon dims it.
    val milky = ((limit - 3.5) / 2.5).coerceIn(0.0, 1.0).toFloat()
    if (milky > 0.01f) {
        val points = projectPoints(view, sky.dust)
        // A cloud is about 2.8° across, so its size follows the zoom of the view.
        val radius = (view.camera.fx * Math.toRadians(1.4)).toFloat()
        val grains = ArrayList<Offset>()
        for (i in milkyWay.weight.indices) {
            val x = points[2 * i]
            if (x.isNaN()) continue
            val alt = sky.dust[2 * i + 1]
            if (alt < 0) continue
            val fade = (alt / 14).coerceIn(0.0, 1.0).toFloat()
            val alpha = milky * milkyWay.weight[i] * fade
            val at = Offset(x.toFloat(), points[2 * i + 1].toFloat())
            if (milkyWay.cloud[i]) {
                drawCircle(
                    Color(0xFFD6DCFF).copy(alpha = 0.05f * alpha),
                    radius = radius,
                    center = at,
                    blendMode = BlendMode.Plus,
                )
            } else if (alpha > 0.15f) {
                grains += at
            }
        }
        drawPoints(grains, PointMode.Points, Color(0x66E1E6FF), strokeWidth = 1.2f * dp)
    }

    val points = projectPoints(view, sky.stars)
    // The constellation lines between projected stars. A segment needs both ends on the screen.
    if (linesOn && limit > 1) {
        val rest = Path()
        val one = Path()
        stars.constellations.forEachIndexed { index, c ->
            val path = if (index == bright) one else rest
            for (line in c.lines) {
                for (k in 1 until line.size) {
                    val a = line[k - 1]
                    val b = line[k]
                    if (points[2 * a].isNaN() || points[2 * b].isNaN()) continue
                    path.moveTo(points[2 * a].toFloat(), points[2 * a + 1].toFloat())
                    path.lineTo(points[2 * b].toFloat(), points[2 * b + 1].toFloat())
                }
            }
        }
        drawPath(
            rest,
            if (bright == null) constellationColor else constellationColor.copy(alpha = 0.22f),
            style = Stroke(width = 1 * dp),
        )
        drawPath(one, brightConstellationColor, style = Stroke(width = 1.8f * dp))
    }

    // The galaxies, nebulae, and clusters: a soft glow as wide as the real one, behind the stars.
    stars.objects.forEachIndexed { i, o ->
        if (o.mag > limit) return@forEachIndexed
        val d = sky.skyObject(i)
        val at = screenPoint(view, d) ?: return@forEachIndexed
        val alpha = 0.35f * fade(limit, o.mag) * (if (hidden(d)) 0.22f else 1f)
        val r = (view.camera.fx * Math.toRadians(o.sizeDeg / 2)).toFloat().coerceIn(7 * dp, 60 * dp)
        drawCircle(
            Brush.radialGradient(
                listOf(objectColor.copy(alpha = alpha), objectColor.copy(alpha = 0f)),
                center = at,
                radius = r,
            ),
            radius = r,
            center = at,
        )
        hits += Hit(Target.ObjectTarget(i), at, o.mag)
    }

    // The stars, the faintest first.
    var count = 0
    while (count < stars.size && stars.mag[count] <= limit) count++
    for (i in count - 1 downTo 0) {
        val x = points[2 * i]
        if (x.isNaN()) continue
        val at = Offset(x.toFloat(), points[2 * i + 1].toFloat())
        val mag = stars.mag[i]
        val full = fade(limit, mag.toDouble())
        val alpha = if (hidden(sky.star(i))) 0.22f * full else full
        val color = StarLook.color(stars.bv[i])
        val r = StarLook.radiusDp(mag) * dp
        if (mag < 1.5f)
            drawCircle(color.copy(alpha = 0.18f * alpha), radius = r * 2.6f, center = at)
        drawCircle(color.copy(alpha = alpha), radius = r, center = at)
        hits += Hit(Target.Star(i), at, mag.toDouble())
    }

    // The names of the brightest stars, of the objects, and of the constellations.
    val starPaint = tintedPaint(12 * dp, false, Color(0xD9DCE4FF))
    val starPaintDim = tintedPaint(12 * dp, false, Color(0x4DDCE4FF))
    for (i in 0 until count) {
        if (stars.mag[i] > minOf(limit - 1, 1.6)) break
        val name = stars.names[i]?.takeIf { it != unnamed } ?: continue
        val d = sky.star(i)
        val at = screenPoint(view, d) ?: continue
        drawUprightText(
            name,
            at,
            upAt(view, d, at),
            8 * dp,
            if (hidden(d)) starPaintDim else starPaint,
        )
    }
    stars.objects.forEachIndexed { i, o ->
        val shown = selected == Target.ObjectTarget(i)
        if (!shown && (o.mag >= OBJECT_NAME_MAG || o.mag > limit - 1)) return@forEachIndexed
        val d = sky.skyObject(i)
        val at = screenPoint(view, d) ?: return@forEachIndexed
        val paint = if (hidden(d)) starPaintDim else starPaint
        // Below the object: the names of the stars beside it are above them.
        drawUprightText(o.name, at, upAt(view, d, at), -20 * dp, paint)
    }
    if (linesOn && limit > 1) {
        val paint = tintedPaint(12 * dp, false, Color(0xBF7FAAFF)).apply { textSkewX = -0.2f }
        stars.constellations.forEachIndexed { i, c ->
            val d = sky.label(i)
            val at = screenPoint(view, d) ?: return@forEachIndexed
            drawUprightText(c.name, at, upAt(view, d, at), 0f, paint)
            hits += Hit(Target.ConstellationTarget(i), at, 7.0)
        }
    }
    if (milky > 0.3f) {
        screenPoint(view, sky.galacticCenter)?.let {
            drawUprightText(
                "Milky Way center",
                it,
                upAt(view, sky.galacticCenter, it),
                6 * dp,
                tintedPaint(12 * dp, false, Color(0x99C8D2F0)),
            )
            hits += Hit(Target.GalacticCenter, it, 6.5)
        }
    }

    // The path of the selected body, under the bodies.
    path?.let { drawBodyPath(view, it, pathColor(it.target, sky)) }

    // The planets that the eye sees now.
    val planetPaint = tintedPaint(13 * dp, true, Color(0xFFFFDCA0))
    for (planet in sky.planets) {
        if (planet.mag > limit + 0.5) continue
        val at = screenPoint(view, planet.direction) ?: continue
        val alpha = if (hidden(planet.direction)) 0.3f else 1f
        drawCircle(
            planet.color.copy(alpha = alpha),
            radius = (StarLook.radiusDp(planet.mag.toFloat()) + 1) * dp,
            center = at,
        )
        if (planet.name != unnamed)
            drawUprightText(planet.name, at, upAt(view, planet.direction, at), 9 * dp, planetPaint)
        hits += Hit(Target.PlanetTarget(planet.planet), at, planet.mag - 1)
    }

    // The moon with its phase, and the sun.
    if (sky.moon.fraction >= 0.01) {
        screenPoint(view, sky.moon.direction)?.let {
            drawMoon(view, sky.moon, sky.sun, it, 11 * dp)
            drawUprightText(
                "Moon",
                it,
                upAt(view, sky.moon.direction, it),
                16 * dp,
                labelPaint(12 * dp, false),
            )
            hits += Hit(Target.Moon, it, -12.0)
        }
    }
    screenPoint(view, sky.sun)?.let {
        drawCircle(Color(0xFFFFE08A), radius = 13 * dp, center = it)
        drawUprightText("Sun", it, upAt(view, sky.sun, it), 18 * dp, labelPaint(12 * dp, false))
        hits += Hit(Target.Sun, it, -26.0)
    }

    // The horizon, the terrain, and the cardinal points.
    drawPolylines(
        horizonLine(view),
        if (profile != null) Color(0x4DFFFFFF) else Color(0xB3FFFFFF),
        Stroke(width = 1 * dp),
    )
    terrainLines?.let { t ->
        if (!cameraOn) fillRings(view, t.fill, Color(0xB80E1614))
        for (line in t.lines) {
            drawPolylines(projectLine(view, line), Color(0xD9AAD2A0), Stroke(width = 1.5f * dp))
        }
    }
    val cardinal = labelPaint(14 * dp)
    for ((az, label) in listOf(0.0 to "N", 90.0 to "E", 180.0 to "S", 270.0 to "W")) {
        val d = Horizontal(az, 0.0)
        val at = screenPoint(view, d) ?: continue
        drawUprightText(label, at, upAt(view, d, at), 12 * dp, cardinal)
    }

    if (!marks) return
    if (selected == null) {
        // The ring waits for something.
        drawCircle(
            Color(0x66FFFFFF),
            24 * dp,
            Offset(size.width / 2, size.height / 2),
            style = Stroke(1.5f * dp),
        )
    }
    // The selected object: a ring, or an arrow at the border of the screen that leads to it.
    selected?.let { target ->
        val d = target.direction(sky)
        val bounds = Rect(28 * dp, 28 * dp, size.width - 28 * dp, size.height - 28 * dp)
        val center = unproject(view, ScreenPoint(view.camera.width / 2, view.camera.height / 2))
        val edge = edgeIndicator(view, center, d, bounds)
        if (edge == null) {
            screenPoint(view, d)?.let {
                drawCircle(selectionColor, radius = 24 * dp, center = it, style = Stroke(2.4f * dp))
            }
        } else {
            drawArrow(edge.first, edge.second, 14 * dp, selectionColor)
        }
    }
}

/** The color of the path of a body: the color of the planet, of the moon, or of the sun. */
private fun pathColor(target: Target, sky: SkyAt): Color =
    when (target) {
        is Target.PlanetTarget -> sky.planets.first { it.planet == target.planet }.color
        Target.Sun -> Color(0xFFFFE08A)
        else -> Color(0xFFE0E6F0)
    }

/**
 * The path of a body: a line over the horizon or the terrain, a faint dashed line below it, and a
 * dot with the hour at each full hour. Only the hours over the horizon have a label.
 */
private fun DrawScope.drawBodyPath(view: View, path: BodyPath, color: Color) {
    val dp = density
    for (line in path.hidden) {
        drawPolylines(projectLine(view, line), color.copy(alpha = 0.3f), dashed(1.5f * dp, 5 * dp))
    }
    for (line in path.visible) {
        drawPolylines(projectLine(view, line), color.copy(alpha = 0.8f), Stroke(width = 2 * dp))
    }
    val paint = tintedPaint(11 * dp, false, color.copy(alpha = 0.9f))
    for (hour in path.hours) {
        val at = screenPoint(view, hour.direction) ?: continue
        if (hour.hidden) {
            drawCircle(color.copy(alpha = 0.3f), radius = 2 * dp, center = at)
        } else {
            drawCircle(color, radius = 3 * dp, center = at)
            drawUprightText(hour.label, at, upAt(view, hour.direction, at), 7 * dp, paint)
        }
    }
}

/** The moon at [at] with the lit part toward the sun (see [MoonPhase.towardSun]). */
private fun DrawScope.drawMoon(
    view: View,
    moon: MoonAt,
    sun: Horizontal,
    at: Offset,
    radius: Float,
) {
    val toSun = screenPoint(view, MoonPhase.towardSun(moon.direction, sun))?.minus(at)
    val length = toSun?.let { hypot(it.x, it.y) } ?: 0f
    val u = if (toSun != null && length > 1e-3f) toSun / length else Offset(0f, -1f)
    val v = Offset(-u.y, u.x)
    drawCircle(Color(0x38E0E6F0), radius = radius, center = at)
    val path = Path()
    MoonPhase.litOutline(moon.fraction).forEachIndexed { i, (x, y) ->
        val p = at + (u * x.toFloat() + v * y.toFloat()) * radius
        if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y)
    }
    path.close()
    drawPath(path, Color(0xFFE0E6F0))
}
