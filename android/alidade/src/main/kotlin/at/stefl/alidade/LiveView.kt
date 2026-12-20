package at.stefl.alidade

import android.Manifest
import android.content.res.Configuration
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.HeadingEstimate
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.ScreenRotation
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.bodyPosition
import at.stefl.almucantar.core.cameraFromFov
import at.stefl.almucantar.core.horizonLine
import at.stefl.almucantar.core.projectLine
import at.stefl.almucantar.core.unproject
import at.stefl.almucantar.shared.AimText
import at.stefl.almucantar.shared.CameraPreview
import at.stefl.almucantar.shared.CompassButton
import at.stefl.almucantar.shared.Dock
import at.stefl.almucantar.shared.FixedHeading
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LineUp
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.Note
import at.stefl.almucantar.shared.OnPermissionRead
import at.stefl.almucantar.shared.OrientationFrame
import at.stefl.almucantar.shared.Place
import at.stefl.almucantar.shared.PlaceSource
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.TerrainLines
import at.stefl.almucantar.shared.ViewCamera
import at.stefl.almucantar.shared.drawArrow
import at.stefl.almucantar.shared.drawPolylines
import at.stefl.almucantar.shared.drawUprightText
import at.stefl.almucantar.shared.edgeIndicator
import at.stefl.almucantar.shared.errorText
import at.stefl.almucantar.shared.fillRings
import at.stefl.almucantar.shared.labelPaint
import at.stefl.almucantar.shared.onSky
import at.stefl.almucantar.shared.rememberCompassAsks
import at.stefl.almucantar.shared.rememberDisplayRotation
import at.stefl.almucantar.shared.rememberHeadingTracker
import at.stefl.almucantar.shared.rememberLensStore
import at.stefl.almucantar.shared.rememberPermission
import at.stefl.almucantar.shared.screenPoint
import at.stefl.almucantar.shared.upAt
import at.stefl.almucantar.shared.upright
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlinx.coroutines.delay

// The live view of a shot: the real sky behind the plan. The phone shows the terrain of the spot,
// the path of the subject with the full hours, the subject at the time of the strip, and the place
// of the shot with the time until then. An arrow leads to it. Without the camera, the same overlay
// lies on a drawn sky. The view is true at the spot; the dock says how far away the phone is.

/** The horizontal field of view without the camera, in portrait and landscape. */
private const val FOV_PORTRAIT_DEG = 60.0
private const val FOV_LANDSCAPE_DEG = 90.0

/** The radius of the disc of the sun and the moon, in degrees. */
private const val DISC_RADIUS_DEG = 0.265

private val PATH_COLOR = Color(0xFFFFE2C0)
private val TERRAIN_COLOR = Color(0xB3FFF3E0)
private val SUN_COLOR = Color(0xFFFFE08A)
private val MOON_COLOR = Color(0xFFFFF6E0)

private const val PREFERENCES = "alidade"

/** The fixed direction of the live view in the demo mode. */
class LiveDemo(val azimuthDeg: Double, val pitchDeg: Double, val headingSigmaDeg: Double = 1.0)

/**
 * The live view of [shot]. It opens at the time [startUtc] that the user chose. In the demo mode,
 * [demo] fixes the direction.
 */
@Composable
fun LiveScreen(model: Model, shot: Shot, startUtc: Double?, here: Here, demo: LiveDemo?) {
    val tracker =
        rememberHeadingTracker(
            demo?.let {
                FixedHeading(
                    upright(it.azimuthDeg, it.pitchDeg),
                    HeadingEstimate(0.0, it.headingSigmaDeg * it.headingSigmaDeg),
                )
            }
        )
    val look = rememberWhereabouts(shot, here)
    val away =
        if (demo == null) look.at
        else Whereabouts(Place(shot.spot, PlaceSource.DEVICE, accuracyM = 10.0), 0.0)
    val near = away?.atSpot == true
    // Without a location, only the magnetic declination comes from the spot. The alignment asks for
    // the location.
    SideEffect { tracker.observer = away?.place?.observer ?: shot.spot }
    val displayRotation = rememberDisplayRotation()
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    val zone = model.zoneAt(shot.spot)
    val s = subjectOf(shot.subject)
    val horizon = rememberHorizon(model, shot.spot)
    val terrain = remember(horizon) { horizon?.let { TerrainLines(it.skyline) } }
    val track = remember(shot, zone) { trackOf(shot, zone) }

    var now by remember { mutableDoubleStateOf(model.now()) }
    LaunchedEffect(Unit) {
        while (demo == null) {
            delay(1000)
            now = model.now()
        }
    }
    // The time of the strip, or null for now. Long before the shot, the view shows its time.
    var chosen by rememberSaveable { mutableStateOf(startUtc) }
    val inRange = now in shot.pathStartUtc..shot.pathEndUtc
    val t = chosen ?: if (inRange) now else shot.unixUtc
    val body = remember(t) { bodyPosition(s.body, t, shot.spot) }

    var cameraOn by rememberSaveable { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    val askForCamera =
        rememberPermission(Manifest.permission.CAMERA) {
            cameraOn = it
            message =
                if (it) null else "Allow the camera in the Android settings to see the real sky."
        }
    // The saved state can have the camera on after the user took the permission back.
    OnPermissionRead(Manifest.permission.CAMERA) {
        if (!it && cameraOn) {
            cameraOn = false
            message = "Allow the camera in the Android settings to see the real sky."
        }
    }
    var viewCamera by remember { mutableStateOf<ViewCamera?>(null) }
    var liningUp by remember { mutableStateOf(false) }
    val lens = rememberLensStore(PREFERENCES, demo != null)

    // It keeps its state while the alignment covers the sky.
    val compassAsks = rememberCompassAsks(tracker)

    if (liningUp) {
        // The phone can be away from the spot, so the app never takes the spot for its place.
        val place =
            away?.place?.copy(zone = zone) ?: Place(shot.spot, PlaceSource.DEFAULT, zone = zone)
        val observer = place.observer
        LineUp(
            tracker,
            place,
            // The terrain is the one of the spot, so it helps only there.
            horizon?.skyline?.takeIf { near },
            terrain?.takeIf { near },
            lens,
            onPlace = here.ask,
            onClose = { liningUp = false },
            noPlace =
                AimText(
                    "Where are you?",
                    noLocationText(here.allowed, here.refused, look.searching),
                ),
            placeButton = "Use my location",
        ) { view, at, _ ->
            drawLive(
                view,
                shot,
                s,
                bodyPosition(s.body, at, observer),
                track,
                terrain.takeIf { near },
                cameraOn = true,
                sunDeg = 0.0,
                mark = null,
            )
        }
        return
    }

    var size by remember { mutableStateOf(IntSize.Zero) }
    val q = tracker.deviceToFrame
    val view =
        if (q == null || size.width == 0) null
        else
            View(
                deviceToEnu = q,
                screenRotation = ScreenRotation.entries[if (demo != null) 0 else displayRotation],
                headingOffsetDeg = tracker.shownOffsetDeg,
                camera =
                    viewCamera?.camera?.takeIf { cameraOn }
                        ?: cameraFromFov(
                            size.width.toDouble(),
                            size.height.toDouble(),
                            if (size.width < size.height) FOV_PORTRAIT_DEG else FOV_LANDSCAPE_DEG,
                        ),
            )
    // The place of the shot in the sky.
    val mark =
        shot.target?.direction ?: remember(shot) { bodyPosition(s.body, shot.unixUtc, shot.spot) }
    val sunDeg = remember(t) { light(t, shot.spot).sunDeg }
    var dockTop by remember { mutableFloatStateOf(0f) }
    var dockRight by remember { mutableFloatStateOf(0f) }
    val density = LocalDensity.current.density
    // The part of the screen without controls: the mark and its bubble stay in it.
    val free =
        if (landscape)
            Rect(
                dockRight + 20 * density,
                80 * density,
                size.width - 24 * density,
                size.height - 24 * density,
            )
        else Rect(24 * density, 170 * density, size.width - 24 * density, dockTop - 30 * density)

    Box(Modifier.fillMaxSize().background(Color(0xFF0B0F1E)).onSizeChanged { size = it }) {
        if (cameraOn)
            CameraPreview(
                Modifier.fillMaxSize(),
                displayRotation,
                detectSun = false,
                onBlobs = {},
            ) {
                viewCamera = it
            }
        if (view != null && !free.isEmpty) {
            Canvas(Modifier.fillMaxSize()) {
                drawLive(view, shot, s, body, track, terrain, cameraOn, sunDeg, mark, free)
            }
            val at = screenPoint(view, mark)?.takeIf { free.contains(it) }
            Countdown(shot, now, at ?: free.center, free, size.width)
        }
        Box(Modifier.fillMaxSize().onSky()) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                RoundButton(GlyphKind.BACK, "Back", { model.back() })
                if (tracker.frame != OrientationFrame.NONE)
                    CompassButton(
                        compassAsks,
                        errorText(sqrt(tracker.estimate.varianceDeg2), null),
                        { liningUp = true },
                    )
            }
            val note =
                message
                    ?: "This phone has no motion sensor"
                        .takeIf { tracker.frame == OrientationFrame.NONE }
            if (note != null)
                Note(note, null, Modifier.align(Alignment.TopCenter).padding(top = 60.dp))
            Dock(
                Modifier.align(if (landscape) Alignment.BottomStart else Alignment.BottomCenter)
                    .then(if (landscape) Modifier.width(340.dp) else Modifier)
                    .onGloballyPositioned {
                        dockTop = it.boundsInRoot().top
                        dockRight = it.boundsInRoot().right
                    }
            ) {
                TimeRow(
                    t,
                    zone,
                    whereText(away),
                    withDate = !inRange && demo == null,
                ) {
                    if (chosen != null && inRange) Chip("Now", true) { chosen = null }
                    RoundButton(
                        GlyphKind.CAMERA,
                        if (cameraOn) "Camera off" else "Camera on",
                        { if (cameraOn) cameraOn = false else askForCamera() },
                        filled = cameraOn,
                        onSky = false,
                    )
                }
                LightStrip(shot, t, zone) { chosen = it }
            }
        }
    }
}

/** Where the phone is. */
private fun whereText(away: Whereabouts?): String =
    when {
        away == null -> "The view is true at the spot"
        away.atSpot -> "You are at the spot"
        // Far away, a decimal of a kilometre tells nothing.
        away.distanceM >= 100_000 ->
            "You are ${(away.distanceM / 1000).roundToInt()} km from the spot"
        else -> "You are ${km(away.distanceM)} from the spot"
    }

/** The time until the shot, above its place in the sky at [at]. */
@Composable
private fun Countdown(shot: Shot, now: Double, at: Offset, free: Rect, width: Int) {
    val skin = LocalSkin.current
    val seconds = shot.unixUtc - now
    val shape = RoundedCornerShape(20.dp)
    Column(
        Modifier.layout { measurable, constraints ->
                val p =
                    measurable.measure(
                        constraints.copy(
                            minWidth = 0,
                            maxWidth =
                                (width - free.left.coerceAtLeast(12.dp.toPx()) - 12.dp.toPx())
                                    .roundToInt()
                                    .coerceAtLeast(0),
                            minHeight = 0,
                        )
                    )
                layout(constraints.maxWidth, constraints.maxHeight) {
                    val most = (width - p.width - 12.dp.toPx()).coerceAtLeast(0f)
                    val x = (at.x - p.width / 2).coerceIn(min(free.left, most), most)
                    p.place(x.roundToInt(), (at.y - MARK_LINE_DP.dp.toPx() - p.height).roundToInt())
                }
            }
            .background(skin.glass, shape)
            .border(1.dp, Color(0x1FFFFFFF), shape)
            .padding(horizontal = 18.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            untilText(seconds).replaceFirstChar { it.uppercase() },
            color = skin.ink,
            fontSize = 25.sp,
            fontWeight = FontWeight.Bold,
        )
        val what =
            when {
                shot.eclipse != null -> "the eclipse"
                shot.target != null ->
                    "${theSubject(shot.subject)} meets ${inSentence(shot.target.name)}"
                else -> "the shot"
            }
        Text(
            if (seconds >= 60) "until $what" else what,
            color = skin.soft,
            fontSize = 14.sp,
            textAlign = TextAlign.Center,
        )
    }
}

/** The distance from the mark of the shot to the bubble above it. */
private const val MARK_LINE_DP = 52

private fun DrawScope.drawLive(
    view: View,
    shot: Shot,
    s: Subject,
    body: Horizontal,
    track: PhotoTrack,
    terrain: TerrainLines?,
    cameraOn: Boolean,
    sunDeg: Double,
    /** The place of the shot in the sky, or null without it. */
    mark: Horizontal?,
    part: Rect = Rect.Zero,
) {
    val dp = density
    if (!cameraOn) drawRect(Brush.verticalGradient(listOf(zenithColor(sunDeg), stripColor(sunDeg))))
    // The horizon, the terrain of the spot, and the cardinal points.
    drawPolylines(
        horizonLine(view),
        Color.White.copy(alpha = if (terrain != null) 0.3f else 0.7f),
        Stroke(width = 1 * dp),
    )
    terrain?.let { t ->
        if (!cameraOn) fillRings(view, t.fill, Color(0xFF33294A))
        for (line in t.lines) {
            drawPolylines(projectLine(view, line), TERRAIN_COLOR, Stroke(width = 1.5f * dp))
        }
    }
    val cardinal = labelPaint(14 * dp)
    for ((az, label) in listOf(0.0 to "N", 90.0 to "E", 180.0 to "S", 270.0 to "W")) {
        val d = Horizontal(az, 0.0)
        val at = screenPoint(view, d) ?: continue
        drawUprightText(label, at, upAt(view, d, at), 12 * dp, cardinal)
    }

    // The path of the subject, with a mark and the time at each full hour.
    val path =
        Stroke(
            2.5f * dp,
            cap = StrokeCap.Round,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(0.1f, 8 * dp)),
        )
    for (part in projectLine(view, track.points)) {
        if (part.size < 2) continue
        drawPath(part.toPath(), PATH_COLOR, style = path)
    }
    val small = labelPaint(11 * dp, bold = false)
    // The ring of the shot has no room for a label.
    val ring = mark?.let { screenPoint(view, it) }
    fun free(at: Offset) = ring == null || (at - ring).getDistance() > 44 * dp
    for ((h, label) in track.ticks) {
        val at = screenPoint(view, h) ?: continue
        drawCircle(PATH_COLOR, radius = 3 * dp, center = at)
        if (!free(at)) continue
        drawUprightText(label, at, upAt(view, h, at), 8 * dp, small)
    }

    // The subject at the time of the strip: the disc at its true size, at least a dot.
    val color =
        when (s.id) {
            SubjectId.SUN -> SUN_COLOR
            SubjectId.MOON -> MOON_COLOR
            else -> Color.White
        }
    val radius = max(6 * dp, (view.camera.fx * Math.toRadians(DISC_RADIUS_DEG)).toFloat())
    val at = screenPoint(view, body)
    if (at != null) {
        drawCircle(color.copy(alpha = 0.25f), radius = radius * 2.2f, center = at)
        drawCircle(color, radius = radius, center = at)
        if (free(at))
            drawUprightText(s.name, at, upAt(view, body, at), radius + 10 * dp, labelPaint(13 * dp))
    }

    // The place of the shot: a ring, with a line to the bubble. Outside, an arrow leads to it.
    if (mark == null) return
    val inside = screenPoint(view, mark)?.takeIf { part.contains(it) }
    if (inside != null) {
        drawCircle(Color.White, 20 * dp, inside, style = Stroke(2.5f * dp))
        drawLine(
            Color.White,
            inside - Offset(0f, 20 * dp),
            inside - Offset(0f, MARK_LINE_DP * dp),
            1.5f * dp,
        )
        return
    }
    val center = unproject(view, ScreenPoint(view.camera.width / 2, view.camera.height / 2))
    edgeIndicator(view, center, mark, part)?.let { (edge, direction) ->
        drawArrow(edge, direction, 20 * dp, Color.White)
    }
}

private fun List<ScreenPoint>.toPath(): Path =
    Path().apply {
        forEachIndexed { i, p ->
            val o = Offset(p.x.toFloat(), p.y.toFloat())
            if (i == 0) moveTo(o.x, o.y) else lineTo(o.x, o.y)
        }
    }
