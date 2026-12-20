package at.stefl.alidade

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.SunOptions
import at.stefl.almucantar.core.bodyPosition
import at.stefl.almucantar.core.moonIlluminatedFraction
import at.stefl.almucantar.core.sunPosition
import at.stefl.almucantar.shared.MoonPhase
import java.time.ZoneId
import kotlin.math.cos
import kotlin.math.sin
import kotlinx.coroutines.CancellationException

// The parts that the pages share: the pictures of the subjects, the horizon of a place, and a shot
// as a photo or as a row.

/** A small picture of a subject; null is an eclipse of the sun. */
@Composable
fun SubjectArt(
    id: SubjectId?,
    modifier: Modifier = Modifier,
    side: Dp = 44.dp,
    color: Color = Shade.night,
) {
    Box(modifier.size(side).clip(RoundedCornerShape(12.dp)).background(color)) {
        Canvas(Modifier.fillMaxSize()) {
            val u = size.minDimension / 40f
            val c = Offset(size.width / 2, size.height / 2)
            when (id) {
                null -> {
                    drawCircle(Color(0x40F0F2FF), 15 * u, c)
                    drawCircle(Color(0xFFFFFAF0), 10 * u, c)
                    drawCircle(Shade.night, 10 * u, c + Offset(2.5f * u, -1 * u))
                }
                SubjectId.MOON -> {
                    drawCircle(Shade.cream, 11 * u, c)
                    drawCircle(Color(0xFFE9DCC0), 2.5f * u, c + Offset(-4 * u, -3 * u))
                    drawCircle(Color(0xFFE9DCC0), 3 * u, c + Offset(3 * u, 3 * u))
                }
                SubjectId.MILKY_WAY -> {
                    drawLine(
                        Color(0x73E7DCF2),
                        c + Offset(-16 * u, 10 * u),
                        c + Offset(16 * u, -12 * u),
                        7 * u,
                        StrokeCap.Round,
                    )
                    for ((x, y, r) in
                        listOf(
                            Triple(-10f, 6f, 1.2f),
                            Triple(-2f, 0f, 1.6f),
                            Triple(5f, -4f, 1f),
                            Triple(11f, -9f, 1.3f),
                            Triple(-6f, -6f, 0.9f),
                            Triple(8f, 5f, 0.9f),
                        )) {
                        drawCircle(Shade.cream, r * u, c + Offset(x * u, y * u))
                    }
                }
                SubjectId.SUN -> {
                    val sun = Color(0xFFFFD9A0)
                    drawCircle(sun, 8 * u, c)
                    for (k in 0 until 8) {
                        val a = Math.toRadians(45.0 * k)
                        val d = Offset(cos(a).toFloat(), sin(a).toFloat())
                        drawLine(sun, c + d * 12f * u, c + d * 16f * u, 2 * u, StrokeCap.Round)
                    }
                }
                SubjectId.SATURN -> {
                    val color = Color(0xFFF6DCB0)
                    drawCircle(color, 7 * u, c)
                    rotate(-18f, c) {
                        drawOval(
                            color,
                            c + Offset(-15 * u, -4.5f * u),
                            Size(30 * u, 9 * u),
                            style = Stroke(1.6f * u),
                        )
                    }
                }
                else -> {
                    val color =
                        when (id) {
                            SubjectId.VENUS -> Color(0xFFFFFCEC)
                            SubjectId.JUPITER -> Color(0xFFFFF0D6)
                            else -> Color(0xFFFFAA78)
                        }
                    drawCircle(color.copy(alpha = 0.18f), 12 * u, c)
                    drawCircle(color, 6 * u, c)
                }
            }
        }
    }
}

/** The status of the calculation of a horizon: the bands that are ready. */
@Composable
fun HorizonStatus(model: Model, at: Observer, what: String) {
    val done = model.progressOf(at)
    Developing("$what ${if (done < BANDS.size) "${done + 1} of ${BANDS.size}" else ""}".trim())
}

/** The horizon of a place, or null while it is in work or if it failed. */
@Composable
fun rememberHorizon(model: Model, at: Observer?): Horizon? {
    // A calculated horizon is there in the first frame, so a list that needs it keeps its scroll
    // position on "back". A new place must not show the horizon of the last place.
    val state = remember(at) { mutableStateOf(at?.let(model::horizonIfReady)) }
    LaunchedEffect(at) {
        if (at == null || state.value != null) return@LaunchedEffect
        state.value =
            try {
                model.horizon(at)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                null
            }
    }
    return state.value
}

/** The small photo of a shot, or the empty sky until the [horizon] is there. */
@Composable
fun Thumbnail(
    model: Model,
    shot: Shot,
    horizon: Horizon?,
    zone: ZoneId,
    modifier: Modifier = Modifier,
    /** Moves the photo up by this part of its height, so a text below it covers only terrain. */
    lift: Float = 0f,
) {
    val density = LocalDensity.current.density
    val painter = remember { PhotoPainter(density) }
    val sky = model.sky
    // A list has many photos, so their frames are calculated in the background, and kept for
    // "back" from a shot.
    val frame =
        rememberCached(
            model.frames,
            listOf(shot, horizon?.observer, zone, sky != null),
            ready = horizon != null,
        ) {
            frameOf(
                shot,
                horizon!!,
                shot.unixUtc,
                if (shot.target != null) 200 else 35,
                true,
                zone,
                sky,
            )
        }
    Canvas(modifier.background(Shade.night)) {
        val f = frame ?: return@Canvas
        drawIntoCanvas { c ->
            val r = android.graphics.RectF(0f, -2 * lift * size.height, size.width, size.height)
            c.nativeCanvas.save()
            c.nativeCanvas.clipRect(0f, 0f, size.width, size.height)
            painter.draw(c.nativeCanvas, r, f)
            c.nativeCanvas.restore()
        }
    }
}

/** A shot as a large photo with its [title] and [detail] on it. */
@Composable
fun PhotoCard(
    model: Model,
    shot: Shot,
    horizon: Horizon?,
    zone: ZoneId,
    title: String,
    detail: String,
) {
    Box(
        Modifier.fillMaxWidth().heightIn(min = 180.dp).clip(CardShape).clickable(
            role = Role.Button
        ) {
            model.go(Screen.ShotView(shot))
        }
    ) {
        Thumbnail(model, shot, horizon, zone, Modifier.matchParentSize(), lift = 0.17f)
        Box(Modifier.fillMaxWidth().aspectRatio(1.45f))
        Column(
            Modifier.align(Alignment.BottomStart)
                .fillMaxWidth()
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0xCC1A1228))))
                .padding(start = 18.dp, end = 18.dp, top = 28.dp, bottom = 14.dp)
        ) {
            Text(title, color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            Text(detail, color = Shade.inkSoft, fontSize = 15.sp)
            if (horizon == null) HorizonStatus(model, shot.spot, "Loading the terrain…")
        }
    }
}

/** A row of a list: a picture, a title, and a detail. [trailing] is at the end of the row. */
@Composable
fun PictureRow(
    title: String,
    detail: String,
    onClick: () -> Unit,
    trailing: @Composable () -> Unit = {},
    picture: @Composable () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .clickable(role = Role.Button, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        picture()
        Column(Modifier.weight(1f)) {
            Text(title, color = Shade.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            Text(detail, color = Shade.muted, fontSize = 14.5.sp)
        }
        trailing()
    }
}

/** The small photo of a row. */
@Composable
fun RowPhoto(model: Model, shot: Shot, horizon: Horizon?, zone: ZoneId) {
    Thumbnail(
        model,
        shot,
        horizon,
        zone,
        Modifier.size(width = 88.dp, height = 64.dp).clip(RoundedCornerShape(14.dp)),
    )
}

/** The light at a time in one word: "Dusk". */
fun lightWord(unixUtc: Double, at: Observer): String {
    val airless = SunOptions(refraction = false)
    val now = sunPosition(unixUtc, at, airless).altitudeDeg
    return lightWord(now, sinks = sunPosition(unixUtc + 300, at, airless).altitudeDeg < now)
}

/** The light, the moon, and what is special. A [named] detail starts with the subject. */
fun shotDetail(shot: Shot, named: Boolean): String {
    val word = lightWord(shot.unixUtc, shot.spot)
    return buildList {
            if (named) add(subjectOf(shot.subject).name)
            add(if (named) word.lowercase() else word)
            if (shot.subject == SubjectId.MOON) add(moonWord(moonIlluminatedFraction(shot.unixUtc)))
            if (shot.target != null && named) add("behind ${inSentence(shot.target.name)}")
            if (shot.target == null && shot.riseUtc != null) add("rises over the terrain")
        }
        .joinToString(", ")
}

/** "78% lit", and a name for the full moon and the thin crescent. */
fun moonWord(fraction: Double): String =
    when {
        fraction >= 0.97 -> "full moon"
        fraction < 0.1 -> "thin crescent"
        else -> MoonPhase.litText(fraction)
    }

/** True if the subject of a phase is over the terrain of the horizon. */
fun overTerrain(horizon: Horizon, subject: SubjectId, t: Double): Boolean {
    val d = bodyPosition(subjectOf(subject).body, t, horizon.observer)
    val ground = profileAltitude(horizon.skyline, d.azimuthDeg)
    return d.altitudeDeg > (if (ground.isFinite()) ground else 0.0)
}
