package at.stefl.sonnseite

import android.Manifest
import android.content.res.Configuration
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.AzimuthCrossing
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenRotation
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.cameraFromFov
import at.stefl.almucantar.core.findAzimuthTimes
import at.stefl.almucantar.core.findDates
import at.stefl.almucantar.core.moonIlluminatedFraction
import at.stefl.almucantar.core.moonPosition
import at.stefl.almucantar.core.sunPosition
import at.stefl.almucantar.core.terrainAltitudeDeg
import at.stefl.almucantar.shared.CalibrationSource
import at.stefl.almucantar.shared.CameraPreview
import at.stefl.almucantar.shared.CompassButton
import at.stefl.almucantar.shared.Dock
import at.stefl.almucantar.shared.FirstStart
import at.stefl.almucantar.shared.FixedHeading
import at.stefl.almucantar.shared.Glyph
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LensScreen
import at.stefl.almucantar.shared.LineUp
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.MoonAt
import at.stefl.almucantar.shared.Note
import at.stefl.almucantar.shared.NowButton
import at.stefl.almucantar.shared.OrientationFrame
import at.stefl.almucantar.shared.PlacePanel
import at.stefl.almucantar.shared.PlaceSheet
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.SkyColors
import at.stefl.almucantar.shared.SlotText
import at.stefl.almucantar.shared.Strip
import at.stefl.almucantar.shared.StripStep
import at.stefl.almucantar.shared.TappedObject
import at.stefl.almucantar.shared.TerrainLines
import at.stefl.almucantar.shared.TopBar
import at.stefl.almucantar.shared.ViewCamera
import at.stefl.almucantar.shared.centerDirection
import at.stefl.almucantar.shared.corrected
import at.stefl.almucantar.shared.dayBounds
import at.stefl.almucantar.shared.drawHill
import at.stefl.almucantar.shared.drawStripLabel
import at.stefl.almucantar.shared.errorText
import at.stefl.almucantar.shared.isDockCramped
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
import at.stefl.almucantar.shared.sideDockWidth
import at.stefl.almucantar.shared.sunMinutesPerDegree
import at.stefl.almucantar.shared.wallClockTime
import at.stefl.almucantar.shared.windowSize
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sqrt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** The horizontal field of view of the virtual camera, in portrait and in landscape. */
private const val FOV_PORTRAIT_DEG = 60.0
private const val FOV_LANDSCAPE_DEG = 90.0

/** Above this altitude of the mark, the azimuth is badly defined (the phone is flat). */
private const val MAX_MARK_ALTITUDE_DEG = 75.0

/** The error of a tap on the sun or the moon in the lens check (both are 0.5° wide). */
private const val BODY_TAP_SIGMA_DEG = 0.5

/** A tap more than this far from the altitude of the body is not the body. */
private const val BODY_TAP_MAX_ALTITUDE_ERROR_DEG = 5.0

/** The moon must be at least this bright to be found in the camera image. */
private const val MIN_MOON_FRACTION = 0.1

/** The band of the path is not wider than this, because more covers the whole sky. */
private const val MAX_BAND_DEG = 25.0

/** A message goes away after this time, so it does not cover the sky. */
private const val MESSAGE_MS = 8000L

private const val YEAR_BAND_STEP_DAYS = 5

/** What lies over the sky. */
enum class Over {
    PLACE,
    MAP,
    SETTINGS,
    YEAR,
    LINE_UP,
    LENS,
    /** The old alignment: a tap on the sun or the moon. */
    TAP,
}

/**
 * The sky view: the path of the sun on the selected day over the camera image or over a drawn sky,
 * and the time when the sun is above the mark in the center. The dock has the day as a strip; a
 * pull on it shows the year. The place (top left) and the compass (top right) open everything else.
 */
@Composable
fun SkyScreen(locationAllowed: Boolean, scene: ScreenshotScene? = null) {
    // The demo mode of the store screenshots fixes the view, the heading, the place, and the time.
    val tracker = rememberHeadingTracker(scene?.let { FixedHeading(it.deviceToEnu, it.estimate) })
    val deviceZone = rememberTimeZone()
    var message by remember { mutableStateOf<String?>(null) }
    // The answer to "Use my location": the sheet and the map of the place also show it.
    var placeMessage by remember { mutableStateOf<String?>(null) }
    var allowed by remember { mutableStateOf(locationAllowed) }
    // The demo mode does not read or write the last place.
    val placeState =
        rememberPlace(allowed && scene == null, deviceZone, scene == null) { placeMessage = it }
    val place = scene?.place ?: placeState.place
    // All days and times are in the time zone of the place: a dropped place can be in another
    // time zone than the device.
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

    var chosen by remember { mutableStateOf(ChosenTime()) }
    var yearOpen by remember { mutableStateOf(scene?.yearOpen ?: false) }
    val nowLocal = Instant.ofEpochSecond(now.toLong()).atZone(zone)
    val today = nowLocal.toLocalDate()
    val date = chosen.dateOn(today)
    val live = chosen.live
    val time =
        if (live) now
        else wallClockTime(date, chosen.minute ?: (nowLocal.hour * 60 + nowLocal.minute), zone)
    val goTo = { t: Double ->
        val at = Instant.ofEpochSecond(t.roundToLong()).atZone(zone)
        chosen = ChosenTime(at.toLocalDate(), at.hour * 60 + at.minute)
    }
    val goToNow = { chosen = ChosenTime() }

    val day =
        remember(place.observer, date, zone) {
            val (start, end) = dayBounds(date, zone)
            SkyDay(place.observer, start, end, zone)
        }
    // The terrain horizon needs a place that the user is at or chose: the city of the time zone
    // can be far away. The demo mode downloads nothing and shows no terrain.
    val settings = rememberSettings()
    val terrain by
        rememberTerrain(
            place.observer.takeIf { place.isKnown && scene == null },
            settings.terrain.value && scene == null,
        )
    val terrainProfile = terrain.profile
    val terrainLines = remember(terrainProfile) { terrainProfile?.let { TerrainLines(it) } }
    val terrainDayState =
        produceState<TerrainDay?>(null, day, terrainProfile, zone) {
            value = terrainProfile?.let {
                withContext(Dispatchers.Default) { TerrainDay(day, it, zone) }
            }
        }
    // A terrain day of the day before stays until the new one is ready; it is not used.
    val terrainDay = terrainDayState.value?.takeIf { it.day === day && terrainProfile != null }
    val guides =
        remember(place.observer, date.year, zone) {
            solsticeGuides(place.observer, date.year, zone)
        }

    val displayRotation = rememberDisplayRotation()
    var cameraOn by remember { mutableStateOf(false) }
    var viewCamera by remember { mutableStateOf<ViewCamera?>(null) }
    val lens = rememberLensStore(PREFERENCES, demo = scene != null)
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
            if (!it) message = "Allow the camera in the Android settings to see the path on it."
        }
    val useDeviceLocation = rememberLocationPermission {
        if (it) {
            allowed = true
            placeState.useDevice()
            if (over == Over.PLACE || over == Over.MAP) over = null
        } else placeMessage = "No access to the location. Choose a place instead."
    }

    var size by remember { mutableStateOf(IntSize.Zero) }
    val q = tracker.deviceToFrame
    val view =
        if (q == null || size.width == 0) {
            null
        } else {
            val fov =
                scene?.fovDeg
                    ?: if (size.width < size.height) FOV_PORTRAIT_DEG else FOV_LANDSCAPE_DEG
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
            // The lens correction belongs to the lens, so the drawn sky has none.
            if (cameraOn && viewCamera != null) base.corrected(lens.correction) else base
        }
    val sun = remember(time, day.observer) { sunPosition(time, day.observer) }
    val moon =
        remember(time, day.observer) {
            val fraction = moonIlluminatedFraction(time)
            if (fraction >= 0.02) MoonAt(moonPosition(time, day.observer), fraction) else null
        }
    val center = view?.centerDirection()
    val mark = center?.takeIf { abs(it.altitudeDeg) <= MAX_MARK_ALTITUDE_DEG }
    // The search runs again only if the azimuth changes by 0.05° (about 12 s on the path).
    val azimuthKey = mark?.let { (it.azimuthDeg * 20).roundToInt() }
    val crossing =
        remember(azimuthKey, day) {
            azimuthKey?.let {
                findAzimuthTimes(day.observer, it / 20.0, day.startUtc, day.endUtc).firstOrNull()
            }
        }

    // The compass: the error of the heading in minutes of the sun.
    val asks = rememberCompassAsks(tracker)
    val errorDeg = sqrt(tracker.estimate.varianceDeg2)
    val minuteKey = (time / 60).toLong()
    val minutesPerDegree =
        remember(minuteKey, place.observer) { sunMinutesPerDegree(time, place.observer) }
    val error = errorText(errorDeg, minutesPerDegree)

    // The mark of the year sheet: it stays while the sheet is open, also when the phone moves.
    var yearMark by remember { mutableStateOf<Horizontal?>(null) }
    val fixedMark = yearMark ?: mark?.takeIf { over == Over.YEAR }
    val yearAnswer by
        produceState<YearAnswer?>(null, fixedMark, place.observer, today, zone) {
            val at = fixedMark
            value = null
            if (at == null) return@produceState
            val dates =
                if (at.altitudeDeg < 0) emptyList()
                else
                    withContext(Dispatchers.Default) {
                        val start = today.atStartOfDay(zone).toEpochSecond().toDouble()
                        findDates(place.observer, at, start, start + 365 * 86400.0)
                    }
            value = YearAnswer(at, dates)
        }

    MaterialTheme(
        colorScheme =
            darkColorScheme(primary = LocalSkin.current.accent, surface = LocalSkin.current.sheet)
    ) {
        when (over) {
            Over.MAP -> {
                PlacePanel(
                    place,
                    deviceZone,
                    // The demo mode downloads nothing.
                    offline = scene == null,
                    onDrop = { at, name, placeZone -> placeState.drop(at, name, placeZone) },
                    onUseDevice = useDeviceLocation,
                    onClose = { over = null },
                    message = placeMessage,
                )
                return@MaterialTheme
            }
            Over.LINE_UP -> {
                // The alignment shows the path of now, also if the app shows another time.
                val todaySky =
                    remember(place.observer, today, zone) {
                        val (start, end) = dayBounds(today, zone)
                        SkyDay(place.observer, start, end, zone)
                    }
                LineUp(
                    tracker,
                    place,
                    terrainProfile,
                    terrainLines,
                    lens,
                    onPlace = { over = Over.PLACE },
                    onClose = { over = null },
                    sunPath = true,
                    clock = { scene?.unixUtc ?: (System.currentTimeMillis() / 1000.0) },
                    demo = scene?.lineUp,
                    backdrop = { v, _ ->
                        if (scene != null) DemoSky(Modifier.fillMaxSize(), v, sun, true)
                    },
                ) { v, at, _ ->
                    val sunNow = sunPosition(at, place.observer)
                    drawSky(
                        v,
                        skyView = false,
                        todaySky,
                        Terrain(terrainLines, null, fill = false),
                        emptyList(),
                        // The alignment draws the target itself.
                        sunNow,
                        null,
                        v.centerDirection(),
                        null,
                        roughDeg = 0.0,
                        mark = false,
                        disc = false,
                    )
                }
                return@MaterialTheme
            }
            Over.LENS,
            Over.TAP -> {
                val sunNow = remember(now, place.observer) { sunPosition(now, place.observer) }
                val moonNow = remember(now, place.observer) { moonPosition(now, place.observer) }
                val bodies = buildList {
                    if (sunNow.altitudeDeg > 0) add(TappedObject("the sun", sunNow))
                    if (moonNow.altitudeDeg > 0 && moonIlluminatedFraction(now) > MIN_MOON_FRACTION)
                        add(TappedObject("the moon", moonNow))
                }
                LensScreen(
                    tracker,
                    lens,
                    bodies.joinToString(" or ") { it.name }.ifEmpty { null },
                    BODY_TAP_SIGMA_DEG,
                    detectSun = sunNow.altitudeDeg > 0,
                    identify = { tap, _ -> identifyBody(tap, bodies) },
                    onClose = {
                        over = null
                        message = it
                    },
                    once = over == Over.TAP,
                ) { v ->
                    drawSky(
                        v,
                        skyView = false,
                        day,
                        Terrain(terrainLines, null, fill = false),
                        emptyList(),
                        sunNow,
                        MoonAt(moonNow, moonIlluminatedFraction(now)),
                        v.centerDirection(),
                        null,
                        roughDeg = 0.0,
                        mark = false,
                        disc = false,
                    )
                }
                return@MaterialTheme
            }
            else -> {}
        }

        Box(Modifier.fillMaxSize().background(SkyColors.sky).onSizeChanged { size = it }) {
            if (scene != null && view != null) {
                // The drawn sky of the demo mode, in place of the camera image.
                DemoSky(Modifier.fillMaxSize(), view, sun)
            }
            if (cameraOn) {
                CameraPreview(
                    Modifier.fillMaxSize(),
                    displayRotation,
                    detectSun = false,
                    onBlobs = {},
                ) {
                    viewCamera = it
                }
            }
            if (view != null && center != null) {
                Canvas(Modifier.fillMaxSize()) {
                    drawSky(
                        view,
                        // The drawn sky of the demo mode stands in for the camera image.
                        skyView = !cameraOn && scene == null,
                        day,
                        Terrain(terrainLines, terrainDay, fill = !cameraOn),
                        if (settings.guides.value) guides else emptyList(),
                        sun,
                        moon,
                        center,
                        crossing?.sun,
                        roughDeg = if (asks) errorDeg.coerceAtMost(MAX_BAND_DEG) else 0.0,
                    )
                }
            }

            val firstStart = scene?.firstStart ?: !place.isKnown
            val landscape =
                LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
            // In landscape, the controls are in the corner at the left, so the mark is free. They
            // stay there, also if the sun is on that side.
            val sideWidth = if (landscape) sideDockWidth(windowSize().width) else null
            Box(Modifier.fillMaxSize().onSky()) {
                if (firstStart) {
                    FirstStart(
                        "The sun takes a different path in every place.",
                        placeState.locating,
                        placeMessage,
                        useDeviceLocation,
                        { over = Over.MAP },
                        Modifier.align(Alignment.BottomCenter),
                    )
                    return@Box
                }
                val compass: (@Composable (Modifier) -> Unit)? =
                    if (tracker.frame == OrientationFrame.NONE) null
                    else
                        { modifier ->
                            CompassButton(asks, error, { over = Over.LINE_UP }, modifier)
                        }
                TopBar(
                    shortPlaceName(place),
                    { over = Over.PLACE },
                    { over = Over.SETTINGS },
                    compass,
                )
                val note =
                    message
                        ?: placeMessage
                        ?: "This phone has no motion sensor"
                            .takeIf { tracker.frame == OrientationFrame.NONE }
                if (note != null)
                    Note(note, null, Modifier.align(Alignment.TopCenter).padding(top = 60.dp))
                Column(
                    // Below the controls at the top.
                    Modifier.align(if (landscape) Alignment.BottomStart else Alignment.BottomCenter)
                        .padding(top = 56.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (tracker.frame != OrientationFrame.NONE) {
                        val hidden =
                            remember(crossing, terrainProfile) {
                                val sunThere = crossing?.sun
                                if (sunThere == null || terrainProfile == null) false
                                else
                                    sunThere.altitudeDeg <
                                        terrainAltitudeDeg(terrainProfile, sunThere.azimuthDeg)
                            }
                        MarkBar(
                            barText(
                                crossing,
                                mark,
                                hidden,
                                zone,
                                errorDeg.takeIf { asks },
                                minutesPerDegree,
                            ),
                            enabled = mark != null,
                            Modifier.widthIn(max = sideWidth ?: 480.dp),
                        ) {
                            yearMark = mark
                            over = Over.YEAR
                        }
                    }
                    Dock(
                        Modifier.weight(1f, fill = false),
                        expandLabel = "show the year",
                        onExpand = { yearOpen = it },
                        expanded = yearOpen,
                        sideWidth = sideWidth,
                        more = {
                            YearStrip(place.observer, today, date, zone) {
                                chosen = chosen.withDate(it, today)
                            }
                            SunLine(day.summary, Modifier.padding(top = 6.dp))
                            // The line keeps its space while the app loads or calculates it.
                            if (settings.terrain.value && scene == null)
                                SunLine(
                                    terrainDay?.summary ?: if (terrainProfile == null) "" else "…"
                                )
                        },
                    ) {
                        DayPanel(
                            time,
                            day,
                            zone,
                            live,
                            cameraOn || scene?.over != null,
                            onMinute = { chosen = chosen.withMinute(it, today) },
                            onNow = goToNow,
                            onCamera = { if (cameraOn) cameraOn = false else askForCamera() },
                        )
                    }
                }
            }

            when (over) {
                Over.PLACE ->
                    PlaceSheet(
                        place,
                        deviceZone,
                        listOfNotNull(
                            day.summary,
                            (terrainDay?.summary ?: "").takeIf {
                                scene == null && settings.terrain.value
                            },
                            zone
                                .takeIf { scene == null && it != deviceZone }
                                ?.let { "Times in ${it.id}" },
                            (terrain.status ?: "").takeIf {
                                scene == null && settings.terrain.value
                            },
                            "Less exact near the edges of the camera image"
                                .takeIf {
                                    cameraOn && viewCamera?.source == CalibrationSource.FOCAL_LENGTH
                                },
                        ),
                        offline = scene == null,
                        onDrop = { at, name, placeZone -> placeState.drop(at, name, placeZone) },
                        onUseDevice = useDeviceLocation,
                        onMap = { over = Over.MAP },
                        onClose = { over = null },
                        message = placeMessage,
                    )
                Over.SETTINGS ->
                    SettingsSheet(
                        settings,
                        lens,
                        onLens = { over = Over.LENS },
                        onTap = { over = Over.TAP },
                        onClose = { over = null },
                    )
                Over.YEAR ->
                    fixedMark?.let { at ->
                        YearSheet(
                            at,
                            place.observer,
                            today,
                            zone,
                            yearAnswer.datesFor(at),
                            onShow = {
                                goTo(it)
                                over = null
                                yearMark = null
                            },
                            onClose = {
                                over = null
                                yearMark = null
                            },
                        )
                    }
                else -> {}
            }
        }
    }
}

private fun Double.roundToLong() = Math.round(this)

/** The sun or the moon at the height of a tap, the nearer one in azimuth if both are there. */
internal fun identifyBody(tap: Horizontal, bodies: List<TappedObject>): TappedObject? =
    bodies
        .filter {
            abs(it.truth.altitudeDeg - tap.altitudeDeg) <= BODY_TAP_MAX_ALTITUDE_ERROR_DEG
        }
        .minByOrNull { abs((it.truth.azimuthDeg - tap.azimuthDeg + 540).mod(360.0) - 180) }

/** The time at the mark: exact, or "about" to 5 minutes while the compass is rough. */
internal fun markTime(unixUtc: Double, zone: ZoneId, rough: Boolean): String {
    if (!rough) return SkyDay.formatTime(unixUtc, zone)
    val rounded = Math.round(unixUtc / 300) * 300.0
    return "about " + SkyDay.formatTime(rounded, zone)
}

/**
 * Where the sun is at the mark, or "on this day" (after "No sun here") if it is not there. [rough]
 * is the error of the compass while it is rough.
 */
internal fun markDetail(
    sunDeg: Double?,
    markDeg: Double,
    hidden: Boolean,
    rough: String?,
): String =
    when {
        sunDeg == null -> "on this day"
        sunDeg < 0 -> "sun below the horizon"
        hidden -> "sun behind the mountains"
        rough != null -> rough
        abs(sunDeg - markDeg) <= 0.5 -> "sun at your mark"
        sunDeg > markDeg -> "sun above your mark"
        else -> "sun below your mark"
    }

/** The two lines of the bar: when the sun is at the mark, and where it is then. */
internal fun barText(
    crossing: AzimuthCrossing?,
    /** The direction of the mark, or null if the phone points too high. */
    mark: Horizontal?,
    /** True if the mountains hide the sun at the mark. */
    hidden: Boolean,
    zone: ZoneId,
    /** The error of the heading while the compass is rough, else null. */
    roughDeg: Double?,
    minutesPerDegree: Double?,
): Pair<String, String> {
    if (mark == null) return "Aim at the sky" to "to see when the sun gets there"
    val detail =
        markDetail(
            crossing?.sun?.altitudeDeg,
            mark.altitudeDeg,
            hidden,
            roughDeg?.let { errorText(it, minutesPerDegree) },
        )
    return (crossing?.let { markTime(it.unixUtc, zone, roughDeg != null) } ?: "No sun here") to
        detail
}

/**
 * The bar above the dock: the answer at the mark. Its size and its place never change. A tap opens
 * the answer for the whole year.
 */
@Composable
private fun MarkBar(
    text: Pair<String, String>,
    enabled: Boolean,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val skin = LocalSkin.current
    val shape = RoundedCornerShape(24.dp)
    Row(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(skin.glass, shape)
            .border(1.dp, Color(0x1FFFFFFF), shape)
            .clickable(
                enabled = enabled,
                role = Role.Button,
                onClickLabel = "see the whole year",
                onClick = onClick,
            )
            .padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // The symbol of the mark in the center of the screen.
        Canvas(Modifier.size(24.dp)) {
            drawCircle(skin.ink, 10.dp.toPx(), style = Stroke(2.dp.toPx()))
            drawCircle(skin.ink, 2.4f.dp.toPx())
        }
        Column(Modifier.weight(1f)) {
            SlotText(text.first, 18.sp, 23.sp, fontWeight = FontWeight.Bold, smallest = 13.sp)
            SlotText(text.second, 13.5.sp, 18.sp, color = skin.soft, smallest = 11.sp)
        }
        Glyph(GlyphKind.GO, null, tint = skin.soft)
    }
}

/** A line of the open dock with the times of the sun. */
@Composable
private fun SunLine(text: String, modifier: Modifier = Modifier) {
    SlotText(
        text,
        14.sp,
        19.sp,
        modifier.padding(start = 4.dp).fillMaxWidth(),
        color = LocalSkin.current.soft,
        smallest = 9.sp,
    )
}

private fun dockDate() = DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault())

/** The time, the date, the camera, and the day as a strip. */
@Composable
private fun DayPanel(
    time: Double,
    day: SkyDay,
    zone: ZoneId,
    live: Boolean,
    cameraOn: Boolean,
    onMinute: (Int) -> Unit,
    onNow: () -> Unit,
    onCamera: () -> Unit,
) {
    val skin = LocalSkin.current
    val cramped = isDockCramped()
    val hill = if (cramped) 24.dp else 48.dp
    val at = Instant.ofEpochSecond(time.toLong()).atZone(zone)
    BoxWithConstraints(Modifier.fillMaxWidth().padding(start = 4.dp)) {
        // In a narrow dock or with large text, the date is below the time.
        val narrow = maxWidth / LocalDensity.current.fontScale < 310.dp
        val clock: @Composable (Modifier) -> Unit = {
            SlotText(
                SkyDay.formatTime(time - time % 60, zone),
                30.sp,
                if (cramped) 31.sp else 36.sp,
                it,
                fontWeight = FontWeight.Bold,
            )
        }
        val date: @Composable (Modifier) -> Unit = {
            SlotText(
                dockDate().format(at),
                15.sp,
                19.sp,
                it,
                color = skin.soft,
                smallest = 11.sp,
            )
        }
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (narrow)
                Column(Modifier.weight(1f)) {
                    clock(Modifier)
                    date(Modifier)
                }
            else {
                clock(Modifier)
                date(Modifier.weight(1f))
            }
            NowButton(!live, onNow)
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
    val heights =
        remember(day) { FloatArray(day.path.size) { day.path[it].position.altitudeDeg.toFloat() } }
    val value = ((at.hour * 60 + at.minute) / 1439f).coerceIn(0f, 1f)
    val text = with(LocalDensity.current) { 12.5.sp.toDp() }
    // The highest sun of the year is a full strip, so a winter day looks short and low.
    val top = (113.5f - abs(day.observer.latitudeDeg).toFloat()).coerceIn(25f, 90f)
    // The handle ends at the hill (the height of the sun), with a short line also below the
    // horizon.
    val sun =
        if (heights.size < 2) 0f
        else {
            val f = value * (heights.size - 1)
            val i = f.toInt().coerceAtMost(heights.size - 2)
            heights[i] + (heights[i + 1] - heights[i]) * (f - i)
        }
    val handleTop =
        minOf(hill * (1 - (sun / top).coerceIn(0f, 1f)), hill - 10.dp).coerceAtLeast(1.dp)
    Strip(
        value,
        { onMinute((it * 1439).roundToInt()) },
        "Time of the day",
        SkyDay.formatTime(time - time % 60, zone),
        step = 5f / 1439,
        Modifier.padding(top = if (cramped) 0.dp else 4.dp).height(hill + 14.dp + text),
        steps =
            listOf(
                StripStep("One hour later", 60f / 1439),
                StripStep("One hour earlier", -60f / 1439),
                StripStep("One minute later", 1f / 1439),
                StripStep("One minute earlier", -1f / 1439),
            ),
        handleEnd = hill + 10.dp,
        handleTop = handleTop,
    ) {
        drawHill(heights, top, it, skin.accent, skin.accent.copy(alpha = 0.3f), hill.toPx(), true)
        for (event in day.events) {
            drawStripLabel(
                event.first,
                SkyDay.formatTime(event.second, zone),
                12.5.sp.toPx(),
            )
        }
    }
}

/** The year as a strip. A day of the year is a step for the screen reader. */
@Composable
private fun YearStrip(
    observer: at.stefl.almucantar.core.Observer,
    today: LocalDate,
    date: LocalDate,
    zone: ZoneId,
    onDay: (LocalDate) -> Unit,
) {
    val skin = LocalSkin.current
    val lengths by
        produceState<FloatArray?>(null, observer, today, zone) {
            value =
                withContext(Dispatchers.Default) {
                    dayLengths(observer, today, YEAR_DAYS, YEAR_BAND_STEP_DAYS, zone)
                }
        }
    val monthFormat = monthName()
    val months =
        remember(today) {
            (YEAR_DAYS.first..YEAR_DAYS.last)
                .filter { today.plusDays(it.toLong()).let { d -> d.dayOfMonth == 15 } }
                .map { yearPart(it) to today.plusDays(it.toLong()) }
                .filter { it.second.monthValue % 2 == 1 }
                .map { it.first to monthFormat.format(it.second) }
        }
    Strip(
        yearPart(ChronoUnit.DAYS.between(today, date).toInt()),
        { onDay(today.plusDays(yearDay(it).toLong())) },
        "Day of the year",
        dockDate().format(date),
        step = YEAR_DAY_STEP,
        Modifier.padding(top = 8.dp).height(58.dp),
        steps =
            listOf(
                StripStep("One month later", 30 * YEAR_DAY_STEP),
                StripStep("One month earlier", -30 * YEAR_DAY_STEP),
            ),
    ) {
        lengths?.let { band -> drawYearBand(band, months, skin.accent, 12.5.sp.toPx()) }
        // Today, so the way back is easy to see.
        val x = yearPart(0) * size.width
        drawLine(Color(0x99FFFFFF), Offset(x, 0f), Offset(x, 6.dp.toPx()), 2.dp.toPx())
    }
}
