package at.stefl.alidade

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.AlignmentLine
import at.stefl.almucantar.core.AlignmentLineOptions
import at.stefl.almucantar.core.EclipseKind
import at.stefl.almucantar.core.ElevationGrid
import at.stefl.almucantar.core.LinePoint
import at.stefl.almucantar.core.MoonOptions
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.SightOptions
import at.stefl.almucantar.core.Site
import at.stefl.almucantar.core.alignmentLine
import at.stefl.almucantar.core.bodyPosition
import at.stefl.almucantar.core.eclipseCentralLine
import at.stefl.almucantar.core.lineOfSight
import at.stefl.almucantar.core.moonPosition
import at.stefl.almucantar.core.sight
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.SearchField
import at.stefl.almucantar.shared.WideButton
import at.stefl.almucantar.shared.onSky
import java.util.Locale
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The screens of alidade on the map: the landmark, the spot or the place, the line of the spots,
// the map of a shot, and the path of an eclipse on the map of the Earth.

private const val LINE_DISTANCE_M = 30_000.0
private val ORANGE = Shade.apricot.copy(alpha = 0.95f)

/**
 * The map with the way back and the search of places at the top, and a card at the bottom. In
 * landscape they are on the left, so the map stays free.
 */
@Composable
fun MapPage(
    model: Model,
    marks: MapMarks,
    onTap: (Observer, androidx.compose.ui.geometry.Offset) -> Unit = { _, _ -> },
    card: @Composable ColumnScope.() -> Unit,
) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    Box(Modifier.fillMaxSize()) {
        ShotMap(model.map, marks, onTap = onTap)
        // The map is light and the icons of the status bar are light too.
        Box(
            Modifier.fillMaxWidth()
                .windowInsetsTopHeight(WindowInsets.statusBars)
                .background(Brush.verticalGradient(listOf(Color(0xB31C1530), Color(0x661C1530))))
        )
        Column(
            Modifier.onSky()
                .fillMaxHeight()
                .then(if (landscape) Modifier.width(360.dp) else Modifier.fillMaxWidth())
        ) {
            PlaceSearch(model)
            Spacer(Modifier.weight(1f).heightIn(min = 8.dp))
            Credit(Modifier.align(if (landscape) Alignment.Start else Alignment.End))
            Print(
                Modifier.fillMaxWidth().heightIn(max = if (landscape) 250.dp else 400.dp),
                padding = 0.dp,
            ) {
                Column(
                    Modifier.verticalScroll(rememberScrollState()).padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    content = card,
                )
            }
        }
    }
}

@Composable
private fun Credit(modifier: Modifier) {
    Text(
        "© OpenStreetMap contributors",
        modifier.background(Color(0xCCFFFFFF)).padding(horizontal = 4.dp),
        fontSize = 10.sp,
        color = Shade.night,
    )
}

/** Back, and the search of the places of the base map: a tap on a result moves the map there. */
@Composable
private fun PlaceSearch(model: Model) {
    var text by remember { mutableStateOf("") }
    val found = remember(text, model.baseMap) { model.baseMap?.search(text, 5).orEmpty() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        RoundButton(GlyphKind.BACK, "Back", { model.back() })
        SearchField(
            text,
            { text = it },
            "Search a place",
            Modifier.weight(1f).background(LocalSkin.current.glass, CircleShape),
        )
    }
    if (found.isNotEmpty()) {
        Column(
            Modifier.padding(top = 6.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(Shade.print)
        ) {
            for (p in found) {
                Text(
                    "${p.name}  ${p.country}",
                    Modifier.fillMaxWidth()
                        .clickable(role = Role.Button) {
                            model.map.center(p.observer, 11.0)
                            text = ""
                        }
                        .padding(horizontal = 20.dp, vertical = 14.dp),
                    color = Shade.ink,
                    fontSize = 16.sp,
                )
            }
        }
    }
}

@Composable
fun LandmarkScreen(model: Model) {
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { model.landmark?.let { model.map.center(it.observer) } }
    val l = model.landmark
    MapPage(
        model,
        MapMarks(landmark = l?.observer),
        onTap = { at, _ ->
            // At a large zoom the radius is small, so the user can tap a tower in a valley.
            val radius = min(300.0, 14 * model.map.metersPerPixel())
            scope.launch {
                val top = model.summit(at, radius) ?: at
                model.setLandmark(top, model.nameNear(at))
            }
        },
    ) {
        Title(if (l == null) "Tap the landmark" else model.landmarkTitle, size = 23)
        if (l == null) {
            Muted("A summit, a tower, a church. A tap snaps to the highest point nearby.")
        } else {
            Muted(heightText(l, model.groundsFailed))
            NameField(l.label ?: "", "Its name") { name ->
                model.landmark = model.landmark?.copy(label = name.trim().ifEmpty { null })
                model.save()
            }
            BuildingRow(model)
            WideButton(
                "Use this landmark",
                {
                    model.change(Word.BEHIND, model.plan.copy(behindLandmark = true))
                    model.home()
                },
                Modifier.fillMaxWidth(),
                enabled = l.groundM != null,
            )
        }
    }
}

private fun heightText(p: Point, failed: Boolean): String {
    val place = "%.4f°, %.4f°".format(Locale.ROOT, p.latitudeDeg, p.longitudeDeg)
    val height =
        p.groundM?.let { "${it.roundToInt()} m" }
            ?: if (failed) "no height without the network" else "…"
    return "$height · $place"
}

/** The name of a landmark. The map has no names of the summits, so the user can give one. */
@Composable
private fun NameField(name: String, hint: String, onName: (String) -> Unit) {
    BasicTextField(
        name,
        onName,
        Modifier.fillMaxWidth().semantics { contentDescription = hint },
        singleLine = true,
        textStyle = TextStyle(color = Shade.ink, fontSize = 17.sp),
        cursorBrush = SolidColor(Shade.ink),
        decorationBox = { field ->
            Box(
                Modifier.fillMaxWidth()
                    .background(Color(0x14FFFFFF), RoundedCornerShape(14.dp))
                    .padding(horizontal = 14.dp, vertical = 13.dp)
            ) {
                if (name.isEmpty()) Text(hint, color = Shade.muted, fontSize = 17.sp)
                field()
            }
        },
    )
}

@Composable
fun SpotScreen(model: Model, here: Here) {
    LaunchedEffect(Unit) { model.spot?.let { model.map.center(it.observer) } }
    val s = model.spot
    MapPage(
        model,
        MapMarks(
            landmark = model.landmark?.observer.takeIf { model.plan.behindLandmark },
            spot = s?.observer,
        ),
        onTap = { at, _ -> model.setSpot(at, model.nameNear(at)) },
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Title(
                when {
                    s == null -> "Tap your place"
                    model.spotIsHere -> "Where you are"
                    s.name.isNotEmpty() -> "Near ${s.name}"
                    else -> "Your spot"
                },
                Modifier.weight(1f),
                size = 23,
            )
            if (s != null) KeepButton(model.isFavorite(s), "place") { model.toggleFavorite(s) }
        }
        Muted(
            here.message
                ?: if (s == null) "Where you are, or where you will be."
                else heightText(s, model.groundsFailed)
        )
        // The kept places: a tap makes one the spot.
        if (model.favoritePlaces.isNotEmpty()) {
            ChipRow {
                for (p in model.favoritePlaces) {
                    Chip(p.name.ifEmpty { "A place" }, s != null && placeKey(p) == placeKey(s)) {
                        model.setSpot(p.observer, p.name)
                        model.map.center(p.observer, max(model.map.zoom, 12.0))
                    }
                }
            }
        }
        WideButton(
            if (model.locating) "Looking …" else "Use my location",
            here.use,
            Modifier.fillMaxWidth(),
            primary = false,
            glyph = GlyphKind.LOCATE,
        )
        WideButton(
            "Use this place",
            { model.home() },
            Modifier.fillMaxWidth(),
            enabled = s != null,
        )
    }
}

@Composable
private fun ShotButton(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    WideButton(text, onClick, Modifier.fillMaxWidth(), enabled = enabled)
}

/** The line of spots at a time, and which spots have a clear view of the landmark. */
private class Spots(val line: AlignmentLine?, val clear: Map<LinePoint, Boolean>)

@Composable
fun SpotsScreen(model: Model, moment: Double?) {
    val landmark = model.landmark ?: return
    val at = landmark.observer
    val subject = model.plan.subject
    // Without a moment, the next good one: the same list as on the start page.
    val moments =
        rememberCached(
            model.results,
            listOf("moments", subject, at),
            ready = moment == null,
        ) {
            momentsFor(subject, at, model.now())
        }
    val start = moment ?: moments?.firstOrNull()?.unixUtc
    if (start == null) {
        LaunchedEffect(Unit) { model.map.center(at, max(model.map.zoom, 11.0)) }
        MapPage(model, MapMarks(landmark = at)) {
            if (moments == null) Developing("Searching the next good moment…")
            else Muted("No good moment in the next months.")
        }
    } else SpotsAt(model, landmark, start)
}

@Composable
private fun SpotsAt(model: Model, landmark: Point, moment: Double) {
    val at = landmark.observer
    val target = landmark.site(model.extraM.toDouble()) ?: return
    val s = subjectOf(model.plan.subject)
    val zone = model.zoneAt(at)
    val context = LocalContext.current
    var shift by remember { mutableFloatStateOf(0f) }
    var t by remember { mutableStateOf(moment) }
    var selected by remember { mutableStateOf<LinePoint?>(null) }
    val density = androidx.compose.ui.platform.LocalDensity.current.density
    LaunchedEffect(Unit) { model.map.center(at, max(model.map.zoom, 11.0)) }
    val grids by
        produceState<List<ElevationGrid>?>(null) {
            value =
                withContext(Dispatchers.IO) {
                    Grids.around(context, at, LINE_DISTANCE_M, fine = true)
                }
        }
    val spots by
        produceState<Spots?>(null, t, grids) {
            val g = grids ?: return@produceState
            value = null
            selected = null
            value =
                withContext(Dispatchers.Default) {
                    val body = bodyPosition(s.body, t, at)
                    if (body.altitudeDeg < -0.5) return@withContext Spots(null, emptyMap())
                    try {
                        val line =
                            alignmentLine(
                                s.body,
                                target,
                                t,
                                g,
                                AlignmentLineOptions(
                                    maxDistanceM = LINE_DISTANCE_M,
                                    stepM = 50.0,
                                    eyeHeightM = EYE_HEIGHT_M,
                                ),
                            )
                        val clear =
                            line.spots.associateWith { p ->
                                val eye =
                                    Site(
                                        p.place.latitudeDeg,
                                        p.place.longitudeDeg,
                                        p.groundElevationM + EYE_HEIGHT_M,
                                    )
                                g.isNotEmpty() &&
                                    lineOfSight(
                                            eye,
                                            target,
                                            g,
                                            SightOptions(
                                                targetMarginM = targetMarginM(p.distanceM)
                                            ),
                                        )
                                        .visible
                            }
                        Spots(line, clear)
                    } catch (_: IllegalArgumentException) {
                        Spots(null, emptyMap())
                    }
                }
        }
    val line = spots?.line
    // The first line of a moment must be on the screen: its spots can be far from the landmark.
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(spots) {
        val found = spots?.takeIf { it.line != null } ?: return@LaunchedEffect
        if (shown) return@LaunchedEffect
        shown = true
        val spot =
            found.line!!.spots.firstOrNull { found.clear[it] == true }
                ?: found.line.spots.firstOrNull()
        if (spot != null) model.map.fit(spot.place, at)
    }
    val toward = line?.points?.firstOrNull()?.body?.azimuthDeg
    val marks =
        MapMarks(
            landmark = at,
            lines =
                buildList {
                    if (line != null)
                        add(
                            MapLine(
                                line.points.map { it.place },
                                Shade.rose.copy(alpha = 0.8f),
                                dash = true,
                            )
                        )
                    if (toward != null)
                        add(MapLine(listOf(at, destination(at, toward, 4000.0)), ORANGE))
                },
            dots =
                line
                    ?.spots
                    ?.map { MapDot(it.place, spots?.clear?.get(it) == true, it == selected) }
                    .orEmpty(),
        )
    MapPage(
        model,
        marks,
        onTap = { _, point ->
            val l = line ?: return@MapPage
            var best: LinePoint? = null
            var bestPx = 28 * density
            for (p in l.spots) {
                val q = model.map.screen(p.place)
                val d = hypot(q.x - point.x, q.y - point.y)
                if (d < bestPx) {
                    best = p
                    bestPx = d
                }
            }
            selected = best
        },
    ) {
        val body = bodyPosition(s.body, t, at)
        val clear = spots?.clear?.values?.count { it } ?: 0
        val summary =
            when {
                spots == null -> "Searching the spots…"
                line == null ->
                    if (body.altitudeDeg < -0.5) "It is below the horizon." else "No spots."
                else ->
                    "$clear ${if (clear == 1) "spot" else "spots"} with a clear view, ${line.spots.size - clear} blocked."
            }
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                clock(t, zone),
                color = Shade.ink,
                fontSize = 28.sp,
                fontWeight = FontWeight.Bold,
            )
            Text(
                "  ${date(t, zone)}",
                Modifier.padding(bottom = 4.dp),
                color = Shade.inkSoft,
                fontSize = 15.sp,
            )
        }
        Slider(
            shift,
            { shift = it },
            Modifier.semantics {
                contentDescription = "Time"
                stateDescription = clock(moment + shift.roundToInt() * 60.0, zone)
            },
            valueRange = -120f..120f,
            steps = 119,
            onValueChangeFinished = { t = moment + shift.roundToInt() * 60.0 },
            colors = sliderColors(),
        )
        Muted("${s.name} ${deg(body.altitudeDeg)} up in the ${compass(body.azimuthDeg)}. $summary")
        val p = selected
        if (p == null) Muted("A full dot has a clear view. Tap one to stand there.")
        else {
            Text(
                "A spot ${km(p.distanceM)} from the landmark",
                fontWeight = FontWeight.SemiBold,
                color = Shade.ink,
            )
            Muted(
                "${p.groundElevationM.roundToInt()} m · " +
                    if (spots?.clear?.get(p) == true) "clear view"
                    else "the terrain blocks the view"
            )
            ShotButton("See the shot") {
                val eye =
                    Site(
                        p.place.latitudeDeg,
                        p.place.longitudeDeg,
                        p.groundElevationM + EYE_HEIGHT_M,
                    )
                val view = sight(eye, target)
                val tg =
                    Target(
                        view.direction,
                        model.landmarkTitle,
                        view.distanceM,
                        target.elevationM,
                        at,
                    )
                model.go(
                    Screen.ShotView(Shot(s.id, t, p.place, tg, 0.0, p.body, t - 3600, t + 3600))
                )
            }
        }
    }
}

@Composable
fun ShotMapScreen(model: Model, shot: Shot) {
    val s = subjectOf(shot.subject)
    val body = remember(shot) { bodyPosition(s.body, shot.unixUtc, shot.spot) }
    LaunchedEffect(Unit) {
        val target = shot.target
        // The fit needs the size of the map, so it waits for the first layout.
        snapshotFlow { model.map.size }.first { it != IntSize.Zero }
        if (target != null) model.map.fit(shot.spot, target.place)
        else model.map.center(shot.spot, 12.0)
    }
    val zone = model.zoneAt(shot.spot)
    MapPage(
        model,
        MapMarks(
            spot = shot.spot,
            landmark = shot.target?.place,
            lines =
                listOf(
                    MapLine(
                        listOf(
                            shot.spot,
                            destination(
                                shot.spot,
                                body.azimuthDeg,
                                (shot.target?.distanceM ?: 5000.0) + 3000,
                            ),
                        ),
                        ORANGE,
                    )
                ),
        ),
    ) {
        Title("${s.name} at ${clock(shot.unixUtc, zone)}", size = 22)
        Muted(
            "The line goes from your spot${if (shot.target != null) " over the landmark" else ""} to the " +
                "${s.name.lowercase()}, at the azimuth ${deg(body.azimuthDeg)}."
        )
        WideButton("Back to the shot", { model.back() }, Modifier.fillMaxWidth(), primary = false)
    }
}

/** The point under the moon at a time: the moon is up within 90° of it. */
private fun subLunarPoint(t: Double): Observer {
    var best = Observer(0.0, 0.0)
    var high = Double.NEGATIVE_INFINITY
    val airless = MoonOptions(refraction = false)
    fun search(lat0: Double, lon0: Double, span: Double, step: Double) {
        var lat = max(-89.0, lat0 - span)
        while (lat <= min(89.0, lat0 + span)) {
            var lon = lon0 - span
            while (lon <= lon0 + span) {
                val at = Observer(lat, ((lon + 180) % 360 + 360) % 360 - 180)
                val a = moonPosition(t, at, airless).altitudeDeg
                if (a > high) {
                    high = a
                    best = at
                }
                lon += step
            }
            lat += step
        }
    }
    search(0.0, 0.0, 180.0, 10.0)
    search(best.latitudeDeg, best.longitudeDeg, 10.0, 1.0)
    return best
}

/** The marks of an eclipse on the map of the Earth, and the center of the view. */
private class EclipseMarks(val lines: List<MapLine>, val dots: List<MapDot>, val center: Observer)

@Composable
fun EclipseScreen(model: Model, e: Eclipse) {
    val marks by
        produceState<EclipseMarks?>(null, e) {
            value =
                withContext(Dispatchers.Default) {
                    val lines = mutableListOf<MapLine>()
                    val dots = mutableListOf<MapDot>()
                    var center = model.spot?.observer ?: Observer(30.0, 0.0)
                    if (e.solar && e.peakPlace != null) {
                        val path = eclipseCentralLine(e.peakUtc, 60.0)
                        if (path.size > 1) {
                            val radius = path.sumOf { abs(it.umbraRadiusKm) } / path.size
                            val places = path.map { it.place }
                            val total = e.kind == EclipseKind.TOTAL
                            lines +=
                                MapLine(
                                    places,
                                    if (total) Color(0x521D1426) else Color(0x4D8A4A55),
                                    widthDp = 4f,
                                    widthM = 2 * radius * 1000,
                                )
                            lines += MapLine(places, Shade.night, widthDp = 1.5f)
                        }
                        dots += MapDot(e.peakPlace, true)
                        center = e.peakPlace
                    } else if (!e.solar) {
                        // The moon is up in the half of the Earth around the point under the moon.
                        val under = subLunarPoint(e.peakUtc)
                        val ring =
                            (0..72).map { destination(under, it * 5.0, Math.PI / 2 * 6_371_008.8) }
                        lines +=
                            MapLine(ring, Shade.rose.copy(alpha = 0.75f), widthDp = 2f, dash = true)
                        dots += MapDot(under, true)
                        center = under
                    }
                    EclipseMarks(lines, dots, center)
                }
        }
    LaunchedEffect(marks) {
        marks?.let {
            model.map.center(
                Observer(it.center.latitudeDeg.coerceIn(-60.0, 60.0), it.center.longitudeDeg),
                1.0,
            )
        }
    }
    val spot = model.spot
    val at = spot?.observer
    val zone = model.zoneAt(at)
    val local by
        produceState<LocalEclipse?>(null, at) {
            // A new place must not show the eclipse of the last place.
            value = null
            value = at?.let { withContext(Dispatchers.Default) { localEclipse(e, it) } }
        }
    val horizon = rememberHorizon(model, if (local?.visible == true) at else null)
    MapPage(
        model,
        MapMarks(spot = at, lines = marks?.lines.orEmpty(), dots = marks?.dots.orEmpty()),
        onTap = { p, _ ->
            model.setSpot(p, model.nameNear(p))
        },
    ) {
        Title(eclipseName(e), size = 23)
        Muted(date(e.peakUtc, zone))
        Muted(
            if (e.solar) {
                if (e.peakPlace != null)
                    "The dark line is the center of the shadow, the band its " +
                        "${if (e.kind == EclipseKind.TOTAL) "total" else "annular"} part."
                else "No place sees the sun fully covered."
            } else "The moon is up inside the dashed line at the peak.",
            small = true,
        )
        val l = local
        when {
            at == null -> Muted("Tap the map to choose your place.")
            l == null -> Muted("Your place sees no part of this eclipse.")
            else -> {
                val subject = if (e.solar) SubjectId.SUN else SubjectId.MOON
                val terrain =
                    when {
                        !l.visible -> "below the horizon"
                        horizon == null -> "checking…"
                        else -> {
                            val free = l.phases.count { overTerrain(horizon, subject, it.unixUtc) }
                            when (free) {
                                0 -> "behind the terrain"
                                l.phases.size -> "all phases over it"
                                else -> "$free of ${l.phases.size} phases over it"
                            }
                        }
                    }
                Exif(
                    listOf(
                        "Here" to
                            (ECLIPSE_NAMES[l.kind]!! +
                                if (e.solar) " · ${percent(l.coverage)}" else ""),
                        "Peak" to "${clock(l.peak.unixUtc, zone)} · ${deg(l.peak.altitudeDeg)} up",
                        "Terrain" to terrain,
                    )
                )
                ShotButton("See the shot", enabled = l.visible) {
                    val best =
                        if (l.peak.altitudeDeg > 0) l.peak
                        else l.phases.first { it.altitudeDeg > 0 }
                    model.go(
                        Screen.ShotView(
                            Shot(
                                subject,
                                best.unixUtc,
                                at,
                                null,
                                0.0,
                                bodyPosition(subjectOf(subject).body, best.unixUtc, at),
                                l.phases.first().unixUtc,
                                l.phases.last().unixUtc,
                                eclipse = e to l,
                            )
                        )
                    )
                }
            }
        }
    }
}
