package at.stefl.alidade

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.RectF
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.lifecycle.compose.LifecycleResumeEffect
import at.stefl.almucantar.core.bodyPosition
import at.stefl.almucantar.core.moonIlluminatedFraction
import at.stefl.almucantar.shared.Dock
import at.stefl.almucantar.shared.Geo
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.Place
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetGroup
import at.stefl.almucantar.shared.SheetRow
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.Strip
import at.stefl.almucantar.shared.StripStep
import at.stefl.almucantar.shared.WideButton
import at.stefl.almucantar.shared.deviceLocation
import at.stefl.almucantar.shared.drawStripLabel
import at.stefl.almucantar.shared.onSky
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

// The shot: the photo from the spot in first person fills the screen. The dock has a dial for the
// focal length, a strip for the light, and the next step of the plan. A drag turns the view, a
// pinch zooms it, and a double tap aims it again.

/** The title of a shot: what is where. */
fun shotTitle(shot: Shot): String {
    val s = subjectOf(shot.subject)
    return when {
        shot.eclipse != null -> eclipseName(shot.eclipse.first, shot.eclipse.second.kind)
        shot.target != null -> "${s.name} behind ${inSentence(shot.target.name)}"
        else -> "${s.name} over the horizon"
    }
}

/** "3,798 m, 7.35 km away", or where the subject is. */
private fun shotPlace(shot: Shot): String {
    val target =
        shot.target ?: return "${deg(shot.body.altitudeDeg)} up, ${compass(shot.body.azimuthDeg)}"
    val height = target.elevationM?.let { "%,d m, ".format(Locale.getDefault(), it.roundToInt()) }
    return "${height ?: ""}${km(target.distanceM)} away"
}

/** Opens the spot in the map app of the phone. */
fun navigate(context: Context, shot: Shot) {
    val lat = "%.5f".format(Locale.ROOT, shot.spot.latitudeDeg)
    val lon = "%.5f".format(Locale.ROOT, shot.spot.longitudeDeg)
    // A geo URI opens the map app of the phone; it has the place, not more.
    val intent = Intent(Intent.ACTION_VIEW, "geo:$lat,$lon?q=$lat,$lon".toUri())
    try {
        context.startActivity(intent)
    } catch (_: ActivityNotFoundException) {
        context.startActivity(
            Intent(
                Intent.ACTION_VIEW,
                "https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=15/$lat/$lon".toUri(),
            )
        )
    }
}

/** The place of the phone, with its real accuracy, and its distance from a spot in metres. */
class Whereabouts(val place: Place, val distanceM: Double) {
    val atSpot = atSpot(distanceM, place.accuracyM)
}

/** A location of the phone can be this old, in seconds: the user goes to the spot. */
internal const val MAX_LOCATION_AGE_S = 60.0

/** The last look for the phone: where it is, or null if the app does not know it. */
class Look(val at: Whereabouts?, val searching: Boolean)

/**
 * Where the phone is. It looks again each time the app comes back to the front, because the user
 * goes to the spot between two looks.
 */
@Composable
fun rememberWhereabouts(shot: Shot, here: Here): Look {
    val context = LocalContext.current
    var looks by remember { mutableIntStateOf(0) }
    LifecycleResumeEffect(Unit) {
        looks++
        onPauseOrDispose {}
    }
    val found by
        produceState(Look(null, here.allowed), here.allowed, here.asked, looks, shot.spot) {
            if (!here.allowed) value = Look(null, searching = false)
            else if (looks > 0) {
                value = Look(value.at, searching = true)
                // The last known location at once, then a new one: that can take 30 s.
                for (age in listOf(Double.MAX_VALUE, MAX_LOCATION_AGE_S)) {
                    val place = deviceLocation(context, age) ?: break
                    val distanceM = Geo.distanceM(place.observer, shot.spot)
                    value = Look(Whereabouts(place, distanceM), searching = true)
                }
                value = Look(value.at, searching = false)
            }
        }
    return found
}

@Composable
fun ShotScreen(model: Model, shot: Shot, here: Here) {
    val context = LocalContext.current
    val skin = LocalSkin.current
    val zone = model.zoneAt(shot.spot)
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    // The lens and the time are saved with the screen, so they stay after the live view.
    var focal by rememberSaveable {
        mutableIntStateOf(if (shot.eclipse != null) 600 else if (shot.target != null) 300 else 24)
    }
    var t by rememberSaveable { mutableDoubleStateOf(shot.unixUtc) }
    var pan by remember { mutableStateOf(Pan()) }
    var more by remember { mutableStateOf(false) }
    val horizon = rememberHorizon(model, shot.spot)
    val scope = rememberCoroutineScope()
    var sharing by remember { mutableStateOf(false) }
    val kept = model.isFavorite(shot)
    val step = nextStep(kept, rememberWhereabouts(shot, here).at?.atSpot == true)
    val live = { model.go(Screen.Live(shot, t)) }

    var screen by remember { mutableStateOf(IntSize.Zero) }
    // The part of the screen that the dock leaves free: the frame of the lens is in its center.
    var dock by remember { mutableStateOf(Rect.Zero) }
    var bar by remember { mutableStateOf(Rect.Zero) }
    val free =
        if (dock == Rect.Zero || screen == IntSize.Zero) null
        else if (landscape) Rect(dock.right, 0f, screen.width.toFloat(), screen.height.toFloat())
        else Rect(0f, bar.bottom, screen.width.toFloat(), dock.top)
    Box(Modifier.fillMaxSize().background(Shade.night).onSizeChanged { screen = it }) {
        if (horizon != null && free != null)
            Photo(shot, horizon, t, focal, zone, model.sky, pan, free) { pan = it }
        Box(Modifier.fillMaxSize().onSky()) {
            Row(
                Modifier.fillMaxWidth().onGloballyPositioned { bar = it.boundsInRoot() },
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                RoundButton(GlyphKind.BACK, "Back", { model.back() })
                RoundButton(GlyphKind.MORE, "Share, map, and details", { more = true })
            }
            if (horizon == null)
                Box(Modifier.align(Alignment.Center)) {
                    HorizonStatus(model, shot.spot, "Developing the shot…")
                }
            Column(
                Modifier.align(if (landscape) Alignment.BottomStart else Alignment.BottomCenter)
                    .then(if (landscape) Modifier.width(350.dp) else Modifier)
                    .onGloballyPositioned { dock = it.boundsInRoot() },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (!landscape)
                    Column(
                        Modifier.padding(horizontal = 12.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Text(
                            shotTitle(shot),
                            color = skin.ink,
                            fontFamily = Serif,
                            fontSize = 24.sp,
                            textAlign = TextAlign.Center,
                        )
                        Text(shotPlace(shot), color = skin.soft, fontSize = 15.sp)
                    }
                Dock {
                    Column(
                        Modifier.heightIn(max = if (landscape) 290.dp else 420.dp)
                            .verticalScroll(rememberScrollState())
                    ) {
                        FocalDial(focal) {
                            focal = it
                            // A new lens aims the view again: the pan of another lens can turn
                            // the subject out of a narrow view.
                            pan = Pan()
                        }
                        Spacer(Modifier.height(6.dp))
                        TimeRow(t, zone, lightWord(t, shot.spot).lowercase())
                        LightStrip(shot, t, zone) { t = it }
                        Spacer(Modifier.height(10.dp))
                        when (step) {
                            NextStep.KEEP ->
                                WideButton(
                                    "Keep this shot",
                                    { model.toggleFavorite(shot) },
                                    Modifier.fillMaxWidth(),
                                    glyph = GlyphKind.BOOKMARK,
                                )
                            NextStep.NAVIGATE ->
                                WideButton(
                                    "Navigate",
                                    { navigate(context, shot) },
                                    Modifier.fillMaxWidth(),
                                    glyph = GlyphKind.NAVIGATE,
                                )
                            NextStep.LIVE ->
                                WideButton(
                                    "Live view",
                                    live,
                                    Modifier.fillMaxWidth(),
                                    glyph = GlyphKind.CAMERA,
                                )
                        }
                    }
                }
            }
        }
        if (more)
            Sheet(shotTitle(shot), { more = false }) {
                SheetTitle(shotTitle(shot), shotPlace(shot))
                SheetRow(
                    if (sharing) "Sharing…" else "Share",
                    GlyphKind.SHARE,
                    if (horizon == null) "When the photo is ready" else null,
                ) {
                    val h = horizon
                    if (h != null && !sharing) {
                        sharing = true
                        scope.launch {
                            try {
                                shareShot(
                                    context,
                                    ShareCard(shot, h, t, focal, pan, zone, model.sky),
                                )
                            } finally {
                                sharing = false
                            }
                        }
                    }
                }
                SheetRow("On the map", GlyphKind.MAP) {
                    more = false
                    model.go(Screen.ShotMapView(shot))
                }
                if (step != NextStep.LIVE) SheetRow("Live view", GlyphKind.CAMERA) { live() }
                if (step != NextStep.NAVIGATE)
                    SheetRow("Navigate to the spot", GlyphKind.NAVIGATE) {
                        navigate(context, shot)
                    }
                if (kept)
                    SheetRow("Don't keep this shot", GlyphKind.BOOKMARK_FILLED, trailing = null) {
                        model.toggleFavorite(shot)
                    }
                SheetGroup("Details")
                Exif(shotRows(shot, t, focal, zone, horizon))
            }
    }
}

/** The dial of the focal length, with the usual lenses as marks. */
@Composable
private fun FocalDial(focal: Int, onFocal: (Int) -> Unit) {
    val skin = LocalSkin.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Strip(
            dialPosition(focal),
            { onFocal(focalAt(it)) },
            "Focal length",
            "$focal millimetres",
            0.02f,
            Modifier.weight(1f).height(30.dp + labelHeight()),
            steps = listOf(StripStep("a wider lens", -0.2f), StripStep("a longer lens", 0.2f)),
            handleEnd = null,
        ) { value ->
            val bottom = 20.dp.toPx()
            for (i in 0..48) {
                val x = size.width * i / 48
                drawLine(
                    Color(0x66FFF3E0),
                    Offset(x, bottom - 8.dp.toPx()),
                    Offset(x, bottom),
                    1.dp.toPx(),
                )
            }
            // With large text, only the labels that have room beside the chosen lens.
            val label = 12.sp.toPx()
            val room = 2.4f * label / size.width
            var last = -1f
            for (mm in LENSES) {
                val at = dialPosition(mm)
                val chosen = mm == focal
                if (
                    !chosen &&
                        (at - last < room ||
                            abs(at - dialPosition(focal)) < room && focal in LENSES)
                )
                    continue
                last = at
                drawStripLabel(at, mm.toString(), label, bold = chosen)
            }
            val x = (value * size.width).coerceIn(2.dp.toPx(), size.width - 2.dp.toPx())
            drawLine(
                skin.accent,
                Offset(x, 2.dp.toPx()),
                Offset(x, bottom + 2.dp.toPx()),
                3.dp.toPx(),
                StrokeCap.Round,
            )
        }
        Text("$focal mm", color = skin.ink, fontSize = 17.sp, fontWeight = FontWeight.Bold)
    }
}

/** The height of the labels of a strip, which grows with the font of the system. */
@Composable private fun labelHeight() = with(LocalDensity.current) { 14.sp.toDp() }

private fun dockDate() = DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault())

/** The time, the day, and [detail]. */
@Composable
fun TimeRow(
    t: Double,
    zone: ZoneId,
    detail: String,
    withDate: Boolean = true,
    trailing: @Composable () -> Unit = {},
) {
    val skin = LocalSkin.current
    val day = dockDate().format(Instant.ofEpochSecond(t.toLong()).atZone(zone))
    Row(
        Modifier.fillMaxWidth().padding(start = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(clock(t, zone), color = skin.ink, fontSize = 29.sp, fontWeight = FontWeight.Bold)
        Text(
            if (withDate) "$day, ${detail.replaceFirstChar { it.lowercase() }}" else detail,
            Modifier.weight(1f),
            color = skin.soft,
            fontSize = 15.sp,
        )
        trailing()
    }
}

/** The strip of the light: the color of the sky from the start to the end of the path. */
@Composable
fun LightStrip(shot: Shot, t: Double, zone: ZoneId, onTime: (Double) -> Unit) {
    val skin = LocalSkin.current
    val span = (shot.pathEndUtc - shot.pathStartUtc).coerceAtLeast(60.0)
    val colors =
        remember(shot) {
            (0..16).map {
                val at = shot.pathStartUtc + span * it / 16
                stripColor(light(at, shot.spot).sunDeg)
            }
        }
    fun position(time: Double) = ((time - shot.pathStartUtc) / span).toFloat().coerceIn(0f, 1f)
    val minute = (60 / span).toFloat()
    Strip(
        position(t),
        {
            // Whole minutes, but the time of the shot stays exact.
            val minutes = (it * span / 60).roundToInt()
            val time = shot.pathStartUtc + minutes * 60.0
            onTime(if (abs(time - shot.unixUtc) < 31) shot.unixUtc else time)
        },
        "Time",
        clock(t, zone),
        minute,
        Modifier.height(44.dp + labelHeight()),
        steps =
            listOf(
                StripStep("10 minutes earlier", -10 * minute),
                StripStep("10 minutes later", 10 * minute),
            ),
        handleEnd = 42.dp,
    ) {
        val top = 10.dp.toPx()
        val bottom = 34.dp.toPx()
        val round = CornerRadius((bottom - top) / 2)
        drawRoundRect(
            Brush.horizontalGradient(colors),
            Offset(0f, top),
            Size(size.width, bottom - top),
            round,
        )
        drawRoundRect(
            Color(0x66FFF3E0),
            Offset(0f, top),
            Size(size.width, bottom - top),
            round,
            style = Stroke(1.dp.toPx()),
        )
        // The time of the shot.
        val x = position(shot.unixUtc) * size.width
        drawLine(
            skin.accent,
            Offset(x, 2.dp.toPx()),
            Offset(x, 8.dp.toPx()),
            3.dp.toPx(),
            StrokeCap.Round,
        )
        drawStripLabel(0f, clock(shot.pathStartUtc, zone), 12.sp.toPx())
        drawStripLabel(1f, clock(shot.pathEndUtc, zone), 12.sp.toPx())
    }
}

/** The rows of data of a shot at the time [t]: on the screen of the shot and on its card. */
fun shotRows(
    shot: Shot,
    t: Double,
    focal: Int,
    zone: ZoneId,
    horizon: Horizon?,
): List<Pair<String, String>> {
    val s = subjectOf(shot.subject)
    val body = bodyPosition(s.body, t, shot.spot)
    val fraction = moonIlluminatedFraction(t)
    return buildList {
        add("When" to dateTime(t, zone))
        add(
            "Light" to
                if (totality(shot, t)) "Totality: the sky is dark" else light(t, shot.spot).label
        )
        add(
            s.name to
                "${deg(body.azimuthDeg)} · ${deg(body.altitudeDeg)} up" +
                    if (s.id == SubjectId.MOON) " · ${percent(fraction)} lit" else ""
        )
        add(
            "From" to
                "%.5f°, %.5f°".format(Locale.ROOT, shot.spot.latitudeDeg, shot.spot.longitudeDeg) +
                    (horizon?.let { " · ${it.groundM.roundToInt()} m" } ?: "")
        )
        shot.target?.let {
            add(
                "Landmark" to
                    "${km(it.distanceM)} · ${deg(it.direction.azimuthDeg)} · ${deg(it.direction.altitudeDeg, 2)} up"
            )
        }
        shot.eclipse?.let { (e, local) ->
            add(
                (if (e.solar) "Covered now" else "In the umbra now") to percent(coveredNow(shot, t))
            )
            for (p in local.phases) add(
                p.label to "${clock(p.unixUtc, zone)} · ${deg(p.altitudeDeg)} up"
            )
        }
        shot.riseUtc?.let { add("Rises" to "${clock(it, zone)} over the terrain") }
        shot.setUtc?.let { add("Sets" to "${clock(it, zone)} behind the terrain") }
        add("Lens" to "$focal mm · ${deg(lensSpanDeg(focal))} wide")
    }
}

/**
 * The photo of a shot on the whole screen, with the gestures of the pan. The frame of the lens is
 * in the center of [free], the part of the screen without controls.
 */
@Composable
private fun Photo(
    shot: Shot,
    horizon: Horizon,
    t: Double,
    focal: Int,
    zone: ZoneId,
    sky: Sky?,
    pan: Pan,
    free: Rect,
    onPan: (Pan) -> Unit,
) {
    val density = LocalDensity.current.density
    val painter = remember { PhotoPainter(density) }
    // The sky changes with the time; a pan changes only the view, so a drag calculates no sky.
    val track = remember(shot, zone) { trackOf(shot, zone) }
    val base =
        remember(shot, horizon, t, focal, zone, sky, track) {
            // The dock has the time and the title has the landmark, so the photo stays free.
            frameOf(shot, horizon, t, focal, false, zone, sky, track = track)
                .copy(hud = null, pin = null)
        }
    val frame = remember(base, pan) { base.withView(viewOf(shot, focal, false, pan)) }
    // The bright stars twinkle: a slow clock for the drawing, only at night.
    var now by remember { mutableLongStateOf(0L) }
    LaunchedEffect(frame.stars != null) {
        while (isActive && frame.stars != null) {
            now = System.currentTimeMillis()
            delay(120)
        }
    }
    // The width of the view of the lens in pixels. The frame must also fit into a low part.
    val width = min(free.width, free.height * 1.75f).coerceAtLeast(1f)
    val current by rememberUpdatedState(pan)
    val currentFocal by rememberUpdatedState(focal)
    val currentWidth by rememberUpdatedState(width)
    Canvas(
        Modifier.fillMaxSize()
            .pointerInput(Unit) {
                detectTransformGestures { _, move, zoom, _ ->
                    val p = current
                    val k = viewSpanDeg(currentFocal, false, p) / currentWidth
                    onPan(
                        p.copy(
                            azimuthDeg = p.azimuthDeg - move.x * k,
                            altitudeDeg = p.altitudeDeg + move.y * k,
                            zoom = (p.zoom * zoom).coerceIn(0.25, 4.0),
                        )
                    )
                }
            }
            .pointerInput(Unit) { detectTapGestures(onDoubleTap = { onPan(Pan()) }) }
            .semantics { contentDescription = "The photo of ${shotTitle(shot)}" }
    ) {
        // A rectangle around the center of the free part that covers the screen. The scale stays
        // the one of the lens.
        val c = free.center
        val hx = max(c.x, size.width - c.x)
        val hy = max(c.y, size.height - c.y)
        val r = RectF(c.x - hx, c.y - hy, c.x + hx, c.y + hy)
        val wide = frame.view.copy(spanDeg = frame.view.spanDeg * 2 * hx / width)
        drawIntoCanvas {
            it.nativeCanvas.save()
            it.nativeCanvas.clipRect(0f, 0f, size.width, size.height)
            painter.draw(it.nativeCanvas, r, frame.copy(view = wide), now)
            it.nativeCanvas.restore()
        }
    }
}
