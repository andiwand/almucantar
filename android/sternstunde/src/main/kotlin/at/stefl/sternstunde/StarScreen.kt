package at.stefl.sternstunde

import android.Manifest
import android.content.res.Configuration
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.ScreenRotation
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.cameraFromFov
import at.stefl.almucantar.shared.AIM_RIVAL_MAG
import at.stefl.almucantar.shared.CameraPreview
import at.stefl.almucantar.shared.CompassButton
import at.stefl.almucantar.shared.Dock
import at.stefl.almucantar.shared.FirstStart
import at.stefl.almucantar.shared.FixedHeading
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LensScreen
import at.stefl.almucantar.shared.LineUp
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.MilkyWay
import at.stefl.almucantar.shared.MoonPhase
import at.stefl.almucantar.shared.NightObject
import at.stefl.almucantar.shared.Note
import at.stefl.almucantar.shared.OrientationFrame
import at.stefl.almucantar.shared.PlacePanel
import at.stefl.almucantar.shared.PlacePill
import at.stefl.almucantar.shared.PlaceSheet
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.SheetSwitch
import at.stefl.almucantar.shared.Skin
import at.stefl.almucantar.shared.Strip
import at.stefl.almucantar.shared.StripStep
import at.stefl.almucantar.shared.TappedObject
import at.stefl.almucantar.shared.TerrainLines
import at.stefl.almucantar.shared.ViewCamera
import at.stefl.almucantar.shared.WideButton
import at.stefl.almucantar.shared.centerDirection
import at.stefl.almucantar.shared.corrected
import at.stefl.almucantar.shared.drawHill
import at.stefl.almucantar.shared.drawStripLabel
import at.stefl.almucantar.shared.errorText
import at.stefl.almucantar.shared.onSky
import at.stefl.almucantar.shared.rememberCompassAsks
import at.stefl.almucantar.shared.rememberDisplayRotation
import at.stefl.almucantar.shared.rememberHeadingTracker
import at.stefl.almucantar.shared.rememberLensStore
import at.stefl.almucantar.shared.rememberLocationPermission
import at.stefl.almucantar.shared.rememberPermission
import at.stefl.almucantar.shared.rememberPlace
import at.stefl.almucantar.shared.rememberTerrain
import at.stefl.almucantar.shared.rememberTimeZone
import at.stefl.almucantar.shared.shortPlaceName
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.atan
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The horizontal field of view of the sky view without the camera, in portrait and landscape. */
private const val FOV_PORTRAIT_DEG = 70.0
private const val FOV_LANDSCAPE_DEG = 100.0

/** The field of view of a pinch in the sky view, in degrees. */
private const val MIN_FOV_DEG = 10.0
private const val MAX_FOV_DEG = 120.0

/** The error of a tap on a star in the camera image, in degrees. */
private const val STAR_TAP_SIGMA_DEG = 0.3

/** A message goes away after this time, so it does not cover the sky. */
private const val MESSAGE_MS = 8000L

/** The app offers the red light when the sky is fully dark. */
private const val RED_LIGHT_SUN_DEG = -18.0

/** The dates of the strip of the year, from today. */
private val YEAR_DAYS = -60..365
private const val YEAR_STEP_DAYS = 5

/** The colors of the controls of sternstunde. */
val StarSkin =
    Skin(
        glass = Color(0xD90C1428),
        sheet = Color(0xFF0E1730),
        accent = Color(0xFFA9C1FF),
        onAccent = Color(0xFF0B1430),
    )

/** What lies over the sky. */
enum class Over {
    PLACE,
    MAP,
    MORE,
    FIND,
    LINE_UP,
    LENS,
    /** The old alignment: a tap on a star. */
    TAP,
}

/**
 * The sky view of sternstunde: the stars, the constellations, the planets, the moon, and the Milky
 * Way in the direction of the phone, over the terrain of the place. With the camera, the same
 * overlay lies on the camera image. The thing in the ring at the center has its name in the dock,
 * and the strip there is its height over the night. A tap or the search holds another thing, with
 * an arrow that leads to it.
 *
 * With a [scene] (the demo mode of the store screenshots), the view, the heading, the place, the
 * time, the selection, and the settings are fixed, and the app uses no sensors and no network.
 */
@Composable
fun StarScreen(stars: StarData, locationAllowed: Boolean, scene: ScreenshotScene? = null) {
    val storedSettings = rememberSettings()
    val settings = remember(scene) { scene?.let { demoSettings(it) } ?: storedSettings }
    val red = settings.red.value
    // The red light: everything turns red, so the eyes stay adapted to the dark. It covers all
    // screens, because the sheets are a part of this view and not dialogs.
    val redLight = Modifier.drawWithContent {
        drawContent()
        if (red) drawRect(Color(0xFFFF2010), blendMode = BlendMode.Multiply)
    }
    CompositionLocalProvider(LocalSkin provides StarSkin) {
        MaterialTheme(darkColorScheme(primary = StarSkin.accent, surface = StarSkin.sheet)) {
            Box(Modifier.fillMaxSize().then(redLight)) {
                StarView(stars, settings, locationAllowed, scene)
            }
        }
    }
}

@Composable
private fun StarView(
    stars: StarData,
    settings: Settings,
    locationAllowed: Boolean,
    scene: ScreenshotScene?,
) {
    val tracker = rememberHeadingTracker(scene?.let { FixedHeading(it.deviceToEnu, it.estimate) })
    val deviceZone = rememberTimeZone()
    var message by remember { mutableStateOf<String?>(null) }
    // The answer to "Use my location": the sheet and the map of the place also show it.
    var placeMessage by remember { mutableStateOf<String?>(null) }
    var allowed by remember { mutableStateOf(locationAllowed) }
    // The demo mode does not read or write the last place.
    val placeState =
        rememberPlace(allowed && scene == null, deviceZone, persistent = scene == null) {
            placeMessage = it
        }
    val place = scene?.place ?: placeState.place
    val zone = scene?.zone ?: place.zone ?: deviceZone
    SideEffect { tracker.observer = place.observer }
    var over by remember { mutableStateOf(scene?.over) }

    var now by remember {
        mutableDoubleStateOf(scene?.unixUtc ?: (System.currentTimeMillis() / 1000.0))
    }
    LaunchedEffect(scene) {
        while (scene == null) {
            delay(1000)
            now = System.currentTimeMillis() / 1000.0
        }
    }
    // The selected time, or null for the live time.
    var chosen by remember { mutableStateOf<Double?>(null) }
    val time = chosen ?: now

    // The sky changes slowly: the stars move 0.004° in a second, so it is calculated once per
    // second (a few milliseconds), and each frame only projects it.
    val milkyWay = remember { MilkyWay.create() }
    val labels = remember(stars) { SkyAt.labelCatalog(stars) }
    fun skyAt(t: Double) = SkyAt.compute(stars, milkyWay, labels, t, place.observer)
    val sky = remember(time.toLong(), place.observer) { skyAt(time) }
    val tonight =
        remember((now / 60).toLong(), place.observer, zone) {
            Night.at(now, place.observer, zone).first
        }
    val date =
        if (chosen == null) tonight
        else
            remember((time / 60).toLong(), place.observer, zone) {
                Night.at(time, place.observer, zone).first
            }
    val night = remember(date, place.observer, zone) { Night.of(date, place.observer, zone) }

    // The demo mode downloads nothing and shows no terrain.
    val terrain by
        rememberTerrain(
            place.observer.takeIf { place.isKnown && scene == null },
            settings.terrain.value && scene == null,
        )
    val profile = terrain.profile?.takeIf { settings.terrain.value }
    val terrainLines = remember(profile) { profile?.let { TerrainLines(it) } }

    val displayRotation = rememberDisplayRotation()
    var cameraOn by remember { mutableStateOf(false) }
    var viewCamera by remember { mutableStateOf<ViewCamera?>(null) }
    var expanded by remember { mutableStateOf(scene?.expanded ?: false) }
    val lens = rememberLensStore(PREFERENCES, demo = scene != null)
    // A tapped or found thing stays in the dock until the user lets it go.
    var held by remember { mutableStateOf(scene?.target(stars)) }
    LaunchedEffect(message) {
        if (message != null) {
            delay(MESSAGE_MS)
            message = null
        }
    }
    LaunchedEffect(placeMessage) {
        if (placeMessage != null) {
            delay(MESSAGE_MS)
            placeMessage = null
        }
    }
    val askForCamera =
        rememberPermission(Manifest.permission.CAMERA) {
            cameraOn = it
            if (!it) message = "Allow the camera in the Android settings to see the stars on it."
        }
    val useDeviceLocation = rememberLocationPermission {
        if (it) {
            allowed = true
            placeState.useDevice()
            if (over == Over.PLACE || over == Over.MAP) over = null
        } else placeMessage = "No access to the location. Choose a place instead."
    }

    // The states of the sky stay here, before the pages that cover it, so they are not lost.
    // The zoom of the sky view: a pinch changes it, a double tap resets it. The camera view has the
    // field of view of the lens, so the zoom does not change it.
    var zoom by remember { mutableDoubleStateOf(1.0) }
    var inRing by remember { mutableStateOf<Target?>(null) }
    val compassAsks = rememberCompassAsks(tracker)

    when (over) {
        Over.MAP -> {
            PlacePanel(
                place,
                deviceZone,
                offline = true,
                onDrop = { at, name, placeZone -> placeState.drop(at, name, placeZone) },
                onUseDevice = useDeviceLocation,
                onClose = { over = null },
                message = placeMessage,
            )
            return
        }
        Over.FIND -> {
            FindPage(stars, sky, night, profile, { over = null }) {
                held = it
                over = null
            }
            return
        }
        Over.LINE_UP -> {
            // The alignment compares with the sky now, also if the app shows another time.
            val skyNow = remember(now.toLong(), place.observer) { skyAt(now) }
            LineUp(
                tracker,
                place,
                profile,
                terrainLines,
                lens,
                onPlace = { over = Over.PLACE },
                onClose = { over = null },
                stars = { t -> alignStars(stars, t, place.observer) },
                clock = { scene?.unixUtc ?: (System.currentTimeMillis() / 1000.0) },
                demo = scene?.lineUp,
                backdrop = { view, star ->
                    if (scene != null)
                        Canvas(Modifier.fillMaxSize()) {
                            drawStarSky(
                                view,
                                skyNow,
                                stars,
                                milkyWay,
                                null,
                                null,
                                cameraOn = false,
                                settings.lines.value,
                                null,
                                null,
                                mutableListOf(),
                                marks = false,
                                unnamed = star,
                            )
                        }
                },
            ) { view, _, star ->
                // The backdrop of the demo mode is the sky already.
                if (scene != null) return@LineUp
                drawStarSky(
                    view,
                    skyNow,
                    stars,
                    milkyWay,
                    terrainLines,
                    profile,
                    cameraOn = true,
                    settings.lines.value,
                    null,
                    null,
                    mutableListOf(),
                    marks = false,
                    unnamed = star,
                )
            }
            return
        }
        Over.LENS,
        Over.TAP -> {
            val skyNow = remember(now.toLong(), place.observer) { skyAt(now) }
            LensScreen(
                tracker,
                lens,
                targets =
                    if (skyNow.sun.altitudeDeg > 0) "the sun or the moon"
                    else "a bright star, a planet, or the moon",
                STAR_TAP_SIGMA_DEG,
                detectSun = false,
                identify = { tap, sigma ->
                    val pick =
                        pickAlignTarget(
                            tap,
                            sigma,
                            alignCandidates(skyNow, stars),
                            alignSelected(held, skyNow),
                        )
                    (pick as? AlignPick.Found)?.let {
                        TappedObject(it.target.name(stars), it.direction)
                    }
                },
                onClose = {
                    over = null
                    message = it
                },
                once = over == Over.TAP,
            ) { view ->
                drawStarSky(
                    view,
                    skyNow,
                    stars,
                    milkyWay,
                    terrainLines,
                    profile,
                    cameraOn = true,
                    settings.lines.value,
                    held,
                    null,
                    mutableListOf(),
                    marks = held != null,
                )
            }
            return
        }
        else -> {}
    }

    var size by remember { mutableStateOf(IntSize.Zero) }
    val q = tracker.deviceToFrame
    val fullFov = if (size.width < size.height) FOV_PORTRAIT_DEG else FOV_LANDSCAPE_DEG
    val fov = (fullFov / zoom).coerceIn(MIN_FOV_DEG, MAX_FOV_DEG)
    val view =
        if (q == null || size.width == 0) {
            null
        } else {
            val base =
                View(
                    deviceToEnu = q,
                    // The scene of the demo mode is a device held upright in portrait, also on a
                    // tablet whose natural orientation is landscape.
                    screenRotation =
                        if (scene != null) ScreenRotation.ROTATION_0
                        else ScreenRotation.entries[displayRotation],
                    headingOffsetDeg = tracker.shownOffsetDeg,
                    camera =
                        viewCamera?.camera?.takeIf { cameraOn }
                            ?: cameraFromFov(size.width.toDouble(), size.height.toDouble(), fov),
                )
            // The lens correction belongs to the lens, so the sky view without the camera has none.
            if (cameraOn && viewCamera != null) base.corrected(lens.correction) else base
        }

    // The thing in the ring. The name has a hysteresis, so it needs the last one.
    val center = view?.centerDirection()
    val things = remember(sky, profile) { ringThings(sky, stars, profile) }
    val centerKey = center?.let { (it.azimuthDeg * 5).roundToInt() to (it.altitudeDeg * 5).toInt() }
    val ringDeg =
        view?.camera?.let {
            val half = minOf(size.width / it.fx, size.height / it.fy) / 2
            ringRadiusDeg(2 * Math.toDegrees(atan(half)))
        } ?: 0.0
    // The camera changes its focal length a little with each focus.
    LaunchedEffect(centerKey, things, (ringDeg * 20).roundToInt()) {
        inRing = center?.takeIf { ringDeg > 0 }?.let { pickInRing(inRing, things, it, ringDeg) }
    }
    val shown = held ?: inRing

    // The height of the thing over the night, and its rise and set, in the background.
    val thingNight by
        produceState<ThingNight?>(null, shown, night, profile) {
            value = shown?.let {
                withContext(Dispatchers.Default) { it.over(night, stars, place.observer, profile) }
            }
        }
    val step = (time / 600).toLong()
    val riseSet by
        produceState<Pair<Target, RiseSet>?>(null, shown, place.observer, step, profile) {
            value = shown?.let {
                withContext(Dispatchers.Default) {
                    it to it.riseAndSet(stars, step * 600.0, place.observer, profile)
                }
            }
        }
    val path by
        produceState<BodyPath?>(null, shown, place.observer, step, profile, zone) {
            value =
                shown
                    ?.takeIf { it.hasPath }
                    ?.let { target ->
                        withContext(Dispatchers.Default) {
                            target.path(stars, step * 600.0, place.observer, profile, zone)
                        }
                    }
        }

    // True if the last gesture had more than one finger, so its end is not a tap.
    var pinched by remember { mutableStateOf(false) }
    // The objects of the last frame, for a tap.
    val hits = remember { mutableListOf<Hit>() }
    val density = LocalDensity.current.density
    val onTap = { at: Offset -> if (!pinched) held = nearest(hits, at, 32 * density)?.target }
    val currentOnTap by rememberUpdatedState(onTap)
    val currentFullFov by rememberUpdatedState(fullFov)

    val firstStart = scene?.firstStart ?: !place.isKnown
    Box(Modifier.fillMaxSize().background(Color(0xFF050916)).onSizeChanged { size = it }) {
        if (cameraOn) {
            CameraPreview(
                Modifier.fillMaxSize(),
                displayRotation,
                detectSun = false,
                onBlobs = {},
                // The red light must also tint the camera image.
                tintable = true,
            ) {
                viewCamera = it
            }
        }
        if (view != null) {
            Canvas(
                Modifier.fillMaxSize()
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false, PointerEventPass.Initial)
                            pinched = false
                            do {
                                val event = awaitPointerEvent(PointerEventPass.Initial)
                                if (event.changes.count { it.pressed } > 1) pinched = true
                            } while (event.changes.any { it.pressed })
                        }
                    }
                    .pointerInput(Unit) {
                        detectTapGestures(
                            onDoubleTap = { if (!pinched) zoom = 1.0 },
                            onTap = { currentOnTap(it) },
                        )
                    }
                    .pointerInput(cameraOn) {
                        if (!cameraOn) {
                            detectTransformGestures { _, _, scale, _ ->
                                zoom =
                                    (zoom * scale).coerceIn(
                                        currentFullFov / MAX_FOV_DEG,
                                        currentFullFov / MIN_FOV_DEG,
                                    )
                            }
                        }
                    }
            ) {
                hits.clear()
                drawStarSky(
                    view,
                    sky,
                    stars,
                    milkyWay,
                    terrainLines,
                    profile,
                    cameraOn,
                    settings.lines.value,
                    shown,
                    path?.takeIf { it.target == shown },
                    hits,
                    bright = shown?.constellation(stars),
                    marks = !firstStart,
                )
            }
        }

        val landscape =
            LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
        Box(Modifier.fillMaxSize().onSky()) {
            if (firstStart) {
                FirstStart(
                    "Every place has its own sky.",
                    placeState.locating,
                    placeMessage,
                    useDeviceLocation,
                    { over = Over.MAP },
                    Modifier.align(Alignment.BottomCenter),
                )
                return@Box
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.weight(1f)) {
                    PlacePill(shortPlaceName(place), { over = Over.PLACE })
                }
                if (tracker.frame != OrientationFrame.NONE) {
                    val error = errorText(sqrt(tracker.estimate.varianceDeg2), null)
                    CompassButton(compassAsks, error, { over = Over.LINE_UP })
                }
            }
            val note =
                message
                    ?: placeMessage
                    ?: "This phone has no motion sensor"
                        .takeIf { tracker.frame == OrientationFrame.NONE }
            if (note != null) {
                Note(note, null, Modifier.align(Alignment.TopCenter).padding(top = 60.dp))
            } else if (
                // The offer of the red light, once, when the real sky is fully dark.
                !settings.red.value &&
                    !settings.redOffered.value &&
                    chosen == null &&
                    !landscape &&
                    sky.sun.altitudeDeg < RED_LIGHT_SUN_DEG
            ) {
                RedOffer(
                    Modifier.align(Alignment.TopCenter).padding(top = 60.dp),
                    onYes = {
                        settings.redOffered.value = true
                        settings.red.value = true
                    },
                    onNo = { settings.redOffered.value = true },
                )
            }
            Dock(
                Modifier.align(if (landscape) Alignment.BottomStart else Alignment.BottomCenter)
                    .then(if (landscape) Modifier.widthIn(max = 340.dp) else Modifier),
                expandLabel = "show more",
                onExpand = { expanded = it },
                expanded = expanded,
            ) {
                DockHeader(
                    shown,
                    held != null,
                    riseSet?.takeIf { it.first == shown }?.second,
                    stars,
                    sky,
                    zone,
                    cameraOn,
                    onRelease = { held = null },
                    onFind = { over = Over.FIND },
                    onCamera = { if (cameraOn) cameraOn = false else askForCamera() },
                )
                if (chosen != null) {
                    ChosenTime(time, zone) { chosen = null }
                }
                val over1 = thingNight?.takeIf { it.target == shown }
                NightStrip(night, over1, time, zone) { chosen = it }
                if (expanded) {
                    Column(
                        Modifier.heightIn(max = if (landscape) 120.dp else 420.dp)
                            .verticalScroll(rememberScrollState())
                    ) {
                        Details(
                            shown,
                            over1,
                            riseSet?.takeIf { it.first == shown }?.second,
                            stars,
                            sky,
                            profile != null,
                            zone,
                        ) {
                            chosen = it
                        }
                        DateStrip(shown, stars, sky, tonight, date, zone) { day ->
                            chosen =
                                timeOnNight(
                                    time,
                                    date,
                                    day,
                                    zone,
                                    { Night.at(it, place.observer, zone).first },
                                    { Night.of(it, place.observer, zone).endUtc },
                                )
                        }
                    }
                }
            }
        }

        when (over) {
            Over.PLACE -> {
                val dark = sky.sun.altitudeDeg < 0
                val redSwitch: @Composable () -> Unit = {
                    SheetSwitch(
                        "Red light",
                        settings.red.value,
                        { settings.red.value = it },
                        "Keeps your eyes used to the dark",
                    )
                }
                PlaceSheet(
                    place,
                    deviceZone,
                    listOfNotNull(
                        if (night.hasDusk)
                            "Dusk ${localTime(night.startUtc, zone)} · " +
                                "dawn ${localTime(night.endUtc, zone)}"
                        else null,
                        zone
                            .takeIf { scene == null && it != deviceZone }
                            ?.let { "Times in ${it.id}" },
                        terrain.status,
                    ),
                    offline = scene == null,
                    onDrop = { at, name, placeZone -> placeState.drop(at, name, placeZone) },
                    onUseDevice = useDeviceLocation,
                    onMap = { over = Over.MAP },
                    onMore = { over = Over.MORE },
                    moreText = "Camera lens, privacy, sources",
                    onClose = { over = null },
                    message = placeMessage,
                    first = { if (dark) redSwitch() },
                ) {
                    SheetSwitch(
                        "Constellation lines",
                        settings.lines.value,
                        { settings.lines.value = it },
                    )
                    SheetSwitch(
                        "Mountains on the horizon",
                        settings.terrain.value,
                        { settings.terrain.value = it },
                        "Loads 2–5 MB of elevation data for each 1° area",
                    )
                    if (!dark) redSwitch()
                }
            }
            Over.MORE ->
                MoreSheet(lens, stars.attribution, { over = Over.LENS }, { over = Over.TAP }) {
                    over = null
                }
            else -> {}
        }
    }
}

/** The bright stars as targets of the alignment. */
private fun alignStars(
    stars: StarData,
    unixUtc: Double,
    observer: at.stefl.almucantar.core.Observer,
): List<NightObject> =
    (0 until stars.size)
        .takeWhile { stars.mag[it] <= AIM_RIVAL_MAG }
        .map { i ->
            val target = Target.Star(i)
            NightObject(
                target.name(stars),
                stars.mag[i].toDouble(),
                target.directionAt(stars, unixUtc, observer),
            ) {
                target.directionAt(stars, it, observer)
            }
        }

private fun clockFormat() = DateTimeFormatter.ofPattern("HH:mm", Locale.getDefault())

private fun dateFormat() = DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault())

private fun monthFormat() = DateTimeFormatter.ofPattern("MMM", Locale.getDefault())

internal fun localTime(unixUtc: Double, zone: ZoneId): String =
    clockFormat().format(Instant.ofEpochSecond(unixUtc.toLong()).atZone(zone))

/** The offer of the red light. The app makes it once. */
@Composable
private fun RedOffer(modifier: Modifier, onYes: () -> Unit, onNo: () -> Unit) {
    val skin = LocalSkin.current
    Column(
        modifier
            .widthIn(max = 420.dp)
            .fillMaxWidth()
            .background(skin.glass, RoundedCornerShape(24.dp))
            .padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp)
            .semantics { liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    "It is fully dark",
                    color = skin.ink,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                )
                Text(
                    "Red light keeps your eyes used to the dark",
                    color = skin.soft,
                    fontSize = 14.5.sp,
                )
            }
            RoundButton(GlyphKind.CLEAR, "No red light", onNo, onSky = false)
        }
        WideButton("Red light", onYes, Modifier.fillMaxWidth())
    }
}

/** The name of the thing, what it is, and until when it is up. */
@Composable
private fun DockHeader(
    target: Target?,
    held: Boolean,
    riseSet: RiseSet?,
    stars: StarData,
    sky: SkyAt,
    zone: ZoneId,
    cameraOn: Boolean,
    onRelease: () -> Unit,
    onFind: () -> Unit,
    onCamera: () -> Unit,
) {
    val skin = LocalSkin.current
    Row(
        Modifier.fillMaxWidth().padding(start = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                target?.name(stars) ?: if (sky.sun.altitudeDeg > 0) "Day" else "Night",
                color = skin.ink,
                fontSize = 24.sp,
                lineHeight = 28.sp,
                fontWeight = FontWeight.Bold,
            )
            val detail =
                if (target == null) {
                    val moon =
                        if (sky.moon.direction.altitudeDeg > 0)
                            "The moon is up, ${MoonPhase.litText(sky.moon.fraction)}"
                        else "The moon is down"
                    if (sky.sun.altitudeDeg > 0) "Drag the strip to the night" else moon
                } else {
                    val up = target.direction(sky).altitudeDeg > 0
                    listOfNotNull(
                            target.kind(stars, sky),
                            riseSet?.text(up) { localTime(it, zone) },
                        )
                        .joinToString(", ")
                }
            Text(detail, color = skin.soft, fontSize = 14.5.sp, lineHeight = 19.sp)
        }
        if (held) RoundButton(GlyphKind.CLEAR, "Back to the ring", onRelease, onSky = false)
        RoundButton(GlyphKind.SEARCH, "Find", onFind, onSky = false)
        RoundButton(
            GlyphKind.CAMERA,
            "Camera",
            onCamera,
            Modifier.semantics { stateDescription = if (cameraOn) "on" else "off" },
            filled = cameraOn,
            onSky = false,
        )
    }
}

/** The chosen time, and the way back to now. */
@Composable
private fun ChosenTime(time: Double, zone: ZoneId, onNow: () -> Unit) {
    val skin = LocalSkin.current
    Row(
        Modifier.fillMaxWidth().padding(start = 4.dp, top = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val at = Instant.ofEpochSecond(time.toLong()).atZone(zone)
        Text(
            "${dateFormat().format(at)}, ${localTime(time, zone)}",
            Modifier.weight(1f),
            color = skin.ink,
            fontSize = 17.sp,
            fontWeight = FontWeight.SemiBold,
        )
        Text(
            "Now",
            Modifier.clip(RoundedCornerShape(20.dp))
                .background(skin.accent)
                .clickable(role = Role.Button, onClickLabel = "go back to now") { onNow() }
                .padding(horizontal = 16.dp, vertical = 10.dp),
            color = skin.onAccent,
            fontSize = 15.sp,
            fontWeight = FontWeight.Bold,
        )
    }
}

/** The height of the thing over the night. The day is brighter, because the stars are gone. */
@Composable
private fun NightStrip(
    night: Night,
    thing: ThingNight?,
    time: Double,
    zone: ZoneId,
    onTime: (Double) -> Unit,
) {
    val skin = LocalSkin.current
    val span = night.endUtc - night.startUtc
    val value = night.part(time)
    val text = with(LocalDensity.current) { 12.5.sp.toDp() }
    Strip(
        value,
        { v ->
            // Whole minutes, so the shown time is the time of the sky.
            onTime(((night.startUtc + v * span) / 60).roundToInt() * 60.0)
        },
        "Time of the night",
        localTime(time, zone),
        step = (300 / span).toFloat(),
        Modifier.padding(top = 4.dp).height(64.dp + text),
        steps =
            listOf(
                StripStep("One hour later", (3600 / span).toFloat()),
                StripStep("One hour earlier", (-3600 / span).toFloat()),
                StripStep("One minute later", (60 / span).toFloat()),
                StripStep("One minute earlier", (-60 / span).toFloat()),
            ),
        handleEnd = 60.dp,
    ) {
        val base = 50.dp.toPx()
        val heights = thing?.heights ?: FloatArray(2)
        drawHill(
            heights,
            maxOf(60f, heights.max() * 1.08f),
            it,
            skin.accent,
            skin.accent.copy(0.32f),
            base,
        )
        val px = 12.5.sp.toPx()
        if (night.hasDusk) {
            drawStripLabel(0f, "dusk", px)
            drawStripLabel(1f, "dawn", px)
        }
        val middle = night.part(midnight(night, zone))
        if (middle in 0.16f..0.84f) drawStripLabel(middle, "midnight", px)
    }
}

private fun midnight(night: Night, zone: ZoneId): Double =
    nightDate(night.startUtc + 3600, zone).plusDays(1).atStartOfDay(zone).toEpochSecond().toDouble()

/** Where, when, and until when: the answers of the pulled up dock. */
@Composable
private fun Details(
    target: Target?,
    thing: ThingNight?,
    riseSet: RiseSet?,
    stars: StarData,
    sky: SkyAt,
    terrain: Boolean,
    zone: ZoneId,
    onTime: (Double) -> Unit,
) {
    if (target == null) return
    val d = target.direction(sky)
    val up = d.altitudeDeg > 0
    Column(Modifier.padding(horizontal = 4.dp)) {
        Answer(
            "Where",
            whereText(d),
            "%.0f° high, azimuth %.0f°".format(d.altitudeDeg, d.azimuthDeg),
        )
        val best = thing?.bestUtc
        Answer(
            "Best",
            if (best == null) if (thing == null) "…" else "Not in this night"
            else "${localTime(best, zone)}, %.0f° high".format(thing.bestDeg),
        )
        riseSet?.let {
            val over = if (terrain) "Over the mountains of this place" else null
            Answer(
                if (up) "Until" else "From",
                when {
                    it.always == true -> "It never sets here"
                    it.always == false -> "It does not rise today"
                    up -> it.set?.let { t -> "${localTime(t, zone)}, then it sets" } ?: "…"
                    else -> it.rise?.let { t -> "${localTime(t, zone)}, then it rises" } ?: "…"
                },
                over,
            )
        }
        target.magnitude(stars, sky)?.let { Answer("Brightness", "Magnitude %.1f".format(it)) }
        if (best != null) {
            WideButton(
                "Go to its best time",
                { onTime(best) },
                Modifier.padding(top = 12.dp).fillMaxWidth(),
                primary = false,
            )
        }
    }
}

@Composable
private fun Answer(label: String, text: String, detail: String? = null) {
    val skin = LocalSkin.current
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        Row(
            Modifier.fillMaxWidth().padding(vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(label, Modifier.widthIn(min = 76.dp), color = skin.soft, fontSize = 15.sp)
            Column(Modifier.weight(1f)) {
                Text(text, color = skin.ink, fontSize = 16.sp, fontWeight = FontWeight.Medium)
                if (detail != null) Text(detail, color = skin.soft, fontSize = 13.5.sp)
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(skin.line))
    }
}

/** The year: the height of the thing at the shown time of the day, so the season is visible. */
@Composable
private fun DateStrip(
    target: Target?,
    stars: StarData,
    sky: SkyAt,
    tonight: LocalDate,
    date: LocalDate,
    zone: ZoneId,
    onDate: (LocalDate) -> Unit,
) {
    val skin = LocalSkin.current
    val offset = ChronoUnit.DAYS.between(tonight, date).toInt()
    val span = (YEAR_DAYS.last - YEAR_DAYS.first).toFloat()
    val clock = Instant.ofEpochSecond(sky.unixUtc.toLong()).atZone(zone)
    val minuteKey = clock.hour * 6 + clock.minute / 10
    val heights by
        produceState<FloatArray?>(null, target, tonight, minuteKey, sky.observer, zone) {
            value = target?.let {
                withContext(Dispatchers.Default) {
                    val days = (YEAR_DAYS.first..YEAR_DAYS.last step YEAR_STEP_DAYS).toList()
                    FloatArray(days.size) { i ->
                        val t = clock.plusDays(days[i].toLong() - offset).toEpochSecond().toDouble()
                        it.directionAt(stars, t, sky.observer).altitudeDeg.toFloat()
                    }
                }
            }
        }
    val months =
        remember(tonight) {
            YEAR_DAYS.filter { tonight.plusDays(it.toLong()).dayOfMonth == 15 }
                .map { (it - YEAR_DAYS.first) / span to tonight.plusDays(it.toLong()) }
                .filter { it.second.monthValue % 2 == 1 }
                .map { it.first to monthFormat().format(it.second) }
        }
    val text = with(LocalDensity.current) { 12.5.sp.toDp() }
    Text(
        "At ${localTime(sky.unixUtc, zone)} over the year",
        Modifier.padding(top = 14.dp, start = 4.dp),
        color = skin.soft,
        fontSize = 14.sp,
    )
    Strip(
        ((offset - YEAR_DAYS.first) / span).coerceIn(0f, 1f),
        { onDate(tonight.plusDays((it * span).roundToInt().toLong() + YEAR_DAYS.first)) },
        "Date",
        dateFormat().format(date),
        step = 1 / span,
        Modifier.padding(top = 4.dp).height(54.dp + text),
        steps =
            listOf(
                StripStep("One month later", 30 / span),
                StripStep("One month earlier", -30 / span),
            ),
        handleEnd = 50.dp,
    ) {
        val color = skin.accent.copy(alpha = 0.6f)
        drawHill(heights ?: FloatArray(2), 90f, it, color, color, 40.dp.toPx(), whole = true)
        for ((x, name) in months) drawStripLabel(x, name, 12.5.sp.toPx())
    }
}
