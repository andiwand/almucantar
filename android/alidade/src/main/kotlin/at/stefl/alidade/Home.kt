package at.stefl.alidade

import android.content.res.Configuration
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.SightOptions
import at.stefl.almucantar.core.lineOfSight
import at.stefl.almucantar.core.sight
import at.stefl.almucantar.shared.AboutGroup
import at.stefl.almucantar.shared.FirstStart
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.TERRAIN_SOURCE
import at.stefl.almucantar.shared.WideButton
import at.stefl.almucantar.shared.onSky
import at.stefl.almucantar.shared.wallClockTime
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.min
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The start page: the plan as one sentence, and under it what the search found. The sheets of the
// words are in Words.kt.

/** The first start: one question, and no permission before its answer. */
@Composable
fun StartScreen(model: Model, here: Here) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    Box(Modifier.fillMaxSize()) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(
                Brush.verticalGradient(
                    0f to Color(0xFF241A45),
                    0.45f to Color(0xFF75506F),
                    0.75f to Color(0xFFE9A98C),
                )
            )
            val (w, h) = size
            val moon = Offset(w * 0.62f, h * 0.3f)
            val r = min(w, h) * 0.06f
            drawCircle(
                Brush.radialGradient(listOf(Color(0x66FFF3D6), Color.Transparent), moon, r * 4),
                r * 4,
                moon,
            )
            drawCircle(Shade.cream, r, moon)
            fun hill(color: Color, vararg points: Pair<Float, Float>) {
                val path = Path()
                path.moveTo(0f, h)
                for ((x, y) in points) path.lineTo(x * w, y * h)
                path.lineTo(w, h)
                path.close()
                drawPath(path, color)
            }
            hill(
                Color(0xFF6B4A6E),
                0f to 0.5f,
                0.2f to 0.45f,
                0.34f to 0.49f,
                0.62f to 0.34f,
                0.8f to 0.47f,
                1f to 0.43f,
            )
            hill(Color(0xFF33244A), 0f to 0.6f, 0.3f to 0.53f, 0.55f to 0.6f, 1f to 0.52f)
        }
        FirstStart(
            "Alidade shows what rises over the mountains of your place, and when.",
            model.locating,
            here.message,
            here.use,
            { model.go(Screen.Spot) },
            Modifier.onSky()
                .align(if (landscape) Alignment.BottomStart else Alignment.BottomCenter),
        )
    }
}

@Composable
fun HomeScreen(model: Model, here: Here) {
    val config = LocalConfiguration.current
    val landscape = config.orientation == Configuration.ORIENTATION_LANDSCAPE
    val found = rememberFound(model)
    val zone =
        model.zoneAt(if (model.plan.wherever) model.landmark?.observer else model.spot?.observer)
    val insets = WindowInsets.safeDrawing.asPaddingValues()
    val direction = LocalLayoutDirection.current
    val padding =
        PaddingValues(
            start = insets.calculateStartPadding(direction) + 18.dp,
            end = insets.calculateEndPadding(direction) + 18.dp,
            top = insets.calculateTopPadding() + 10.dp,
            bottom = insets.calculateBottomPadding() + 24.dp,
        )
    var settings by remember { mutableStateOf(false) }
    val buttons: @Composable () -> Unit = {
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
        ) {
            RoundButton(
                GlyphKind.BOOKMARK,
                "Your kept shots and places",
                { model.go(Screen.Kept) },
                onSky = false,
            )
            RoundButton(GlyphKind.GEAR, "Settings", { settings = true }, onSky = false)
        }
    }
    val head: @Composable () -> Unit = {
        Column(Modifier.padding(bottom = 6.dp)) {
            if (!landscape) buttons()
            Sentence(
                sentence(model.plan, model.landmarkWord, model.spotWord, daysWord(model)),
                Modifier.padding(start = 6.dp, end = 6.dp, top = 2.dp, bottom = 8.dp),
            ) {
                model.word = it
            }
            // The user can close the sheet during the search.
            val status = if (model.locating) LOOKING else here.message
            if (status != null)
                Muted(
                    status,
                    Modifier.padding(start = 6.dp, end = 6.dp, bottom = 8.dp).semantics {
                        liveRegion = LiveRegionMode.Polite
                    },
                )
        }
    }
    if (landscape) {
        Row(Modifier.fillMaxSize()) {
            Column(
                Modifier.weight(0.46f)
                    .fillMaxHeight()
                    .verticalScroll(rememberScrollState())
                    .padding(
                        start = padding.calculateStartPadding(direction),
                        end = 8.dp,
                        top = padding.calculateTopPadding(),
                        bottom = padding.calculateBottomPadding(),
                    )
            ) {
                head()
            }
            LazyColumn(
                Modifier.weight(0.54f).fillMaxHeight(),
                contentPadding =
                    PaddingValues(
                        start = 8.dp,
                        end = padding.calculateEndPadding(direction),
                        top = padding.calculateTopPadding(),
                        bottom = padding.calculateBottomPadding(),
                    ),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                // The buttons are at the top right of the screen.
                item(key = "buttons") { buttons() }
                foundItems(model, found, zone)
            }
        }
    } else {
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = padding,
            verticalArrangement = Arrangement.spacedBy(12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            item(key = "sentence") { Box(Modifier.widthIn(max = 640.dp)) { head() } }
            foundItems(model, found, zone)
        }
    }
    model.word?.let { WordSheet(model, it, here) { model.word = null } }
    if (settings) SettingsSheet(model) { settings = false }
}

/** The settings: the privacy policy and the sources of the data. */
@Composable
private fun SettingsSheet(model: Model, onClose: () -> Unit) {
    Sheet("Settings", onClose) {
        SheetTitle("Settings")
        AboutGroup(
            listOfNotNull(
                "Maps: © OpenStreetMap contributors, Natural Earth (public domain)",
                TERRAIN_SOURCE.attribution,
                model.sky?.stars?.attribution,
            )
        )
    }
}

/** The plan as a sentence. Each word of the plan has a dotted line and opens its choices. */
@Composable
private fun Sentence(parts: List<Part>, modifier: Modifier, onWord: (Word) -> Unit) {
    val text =
        remember(parts) {
            buildAnnotatedString {
                for (part in parts) {
                    val word = part.word
                    if (word == null) append(part.text)
                    else {
                        val link =
                            LinkAnnotation.Clickable(
                                word.name,
                                TextLinkStyles(
                                    SpanStyle(color = Shade.accent),
                                    pressedStyle = SpanStyle(color = Shade.ink),
                                ),
                            ) {
                                onWord(word)
                            }
                        withLink(link) { append(part.text) }
                    }
                }
            }
        }
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    // The sentence is large already, so a very large font of the system grows it only a little.
    val scale = LocalDensity.current.fontScale
    val size = 32 * min(scale, 1.35f) / scale
    Text(
        text,
        modifier
            .semantics { heading() }
            .drawBehind {
                val l =
                    layout?.takeIf { it.layoutInput.text.text == text.text } ?: return@drawBehind
                val dots = PathEffect.dashPathEffect(floatArrayOf(0.1f, 5.dp.toPx()))
                var start = 0
                for (part in parts) {
                    val end = start + part.text.length
                    if (part.word != null && end > start) {
                        for (line in l.getLineForOffset(start)..l.getLineForOffset(end - 1)) {
                            val from = maxOf(start, l.getLineStart(line))
                            val to = minOf(end, l.getLineEnd(line, visibleEnd = true)) - 1
                            if (to < from) continue
                            val y = l.getLineBaseline(line) + 7.dp.toPx()
                            drawLine(
                                Shade.accent,
                                Offset(l.getBoundingBox(from).left, y),
                                Offset(l.getBoundingBox(to).right, y),
                                2.dp.toPx(),
                                StrokeCap.Round,
                                dots,
                            )
                        }
                    }
                    start = end
                }
            },
        fontFamily = Serif,
        fontSize = size.sp,
        lineHeight = (size * 1.36f).sp,
        color = Shade.ink,
        onTextLayout = { layout = it },
    )
}

private fun dayFormat() = DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault())

/** The days of the plan in the sentence. */
fun daysWord(model: Model): String {
    val from = model.fromDay
    return when {
        from == null -> "the next ${model.days} days"
        model.days == 1 -> "the night of ${dayFormat().format(from)}"
        else -> "${model.days} days from ${dayFormat().format(from)}"
    }
}

/** "Tue 24 November, 17:08". */
fun longDate(unixUtc: Double, zone: ZoneId): String =
    DateTimeFormatter.ofPattern("EEE d MMMM, HH:mm", Locale.getDefault())
        .format(java.time.Instant.ofEpochSecond(nearestMinute(unixUtc)).atZone(zone))

// --- What the search found -------------------------------------------------------------------

/** A group of shots under a title. */
private class Group(val title: String?, val shots: List<Shot>)

private sealed interface Found {
    /** The plan misses something. [action] asks for it. */
    class Ask(val text: String, val button: String, val action: () -> Unit) : Found

    class Working(val text: String) : Found

    /** The horizon of the spot is in work. */
    data object Terrain : Found

    class Nothing(val text: String) : Found

    class Shots(
        val note: String,
        val horizon: Horizon,
        val groups: List<Group>,
        /** Each shot names its subject. */
        val named: Boolean,
        /** The other nights of a subject that shows only its first one. */
        val more: Map<SubjectId, Int> = emptyMap(),
    ) : Found

    class Moments(val list: List<Moment>) : Found

    class Eclipses(val list: List<Eclipse>, val locals: Map<Eclipse, LocalEclipse?>) : Found
}

@Composable
private fun rememberFound(model: Model): Found {
    val scope = rememberCoroutineScope()
    val plan = model.plan
    val landmark = model.landmark
    val spot = model.spot
    if (plan.what == What.ECLIPSE) return rememberEclipses(model)
    if (plan.behindLandmark && landmark == null)
        return Found.Ask("Which summit or tower?", "Choose a landmark") {
            model.go(Screen.Landmark)
        }
    val missing =
        (plan.behindLandmark && landmark?.groundM == null) ||
            (!plan.wherever && spot?.groundM == null)
    if (missing)
        return if (model.groundsFailed)
            Found.Ask(
                "The terrain did not load. The app needs the network for a new place.",
                "Try again",
            ) {
                scope.launch { model.loadGrounds() }
            }
        else Found.Working("Loading the terrain…")
    return when {
        plan.wherever -> rememberMoments(model, landmark!!)
        plan.behindLandmark -> rememberDates(model, spot!!, landmark!!)
        else -> rememberSky(model, spot!!)
    }
}

/** The dates of a subject behind the landmark, from the spot. */
@Composable
private fun rememberDates(model: Model, spot: Point, landmark: Point): Found {
    val eye = spot.site(EYE_HEIGHT_M)!!
    val top = landmark.site(model.extraM.toDouble())!!
    val subject = model.plan.subject
    val view = remember(eye, top) { sight(eye, top) }
    val name = model.landmarkTitle
    val shots =
        rememberCached(model.results, listOf("dates", subject, eye, top, name)) {
            datesFor(subject, eye, top, name, model.now())
        }
    val context = LocalContext.current
    val clear =
        rememberCached(model.results, listOf("clear", eye, top)) {
            if (view.distanceM > 40_000) "too far away to check the view"
            else
                withContext(Dispatchers.IO) {
                    val grids = gridsAlong(context, spot.observer, landmark.observer)
                    if (grids.isEmpty()) "no terrain data to check the view"
                    else {
                        val v =
                            lineOfSight(
                                eye,
                                top,
                                grids,
                                SightOptions(targetMarginM = targetMarginM(view.distanceM)),
                            )
                        if (v.visible) "the view is clear" else "the terrain blocks the view"
                    }
                }
        } ?: "checking the view…"
    val horizon = rememberHorizon(model, spot.observer)
    if (shots == null) return Found.Working("Searching the next 12 months…")
    if (shots.isEmpty()) {
        val reason =
            rememberCached(
                model.results,
                listOf("reason", subject, view.direction, spot.observer),
            ) {
                noMatchReason(subject, view.direction, spot.observer, model.now())
            }
        return Found.Nothing(reason ?: "…")
    }
    if (horizon == null) return Found.Terrain
    val rest = shots.drop(1)
    return Found.Shots(
        "${km(view.distanceM)} away, $clear",
        horizon,
        listOfNotNull(
            Group(null, shots.take(1)),
            rest
                .takeIf { it.isNotEmpty() }
                ?.let { Group("${it.size} more in the next 12 months", it) },
        ),
        named = false,
    )
}

/** The shots from a place: its sky, and the shots behind its peaks. */
private class PlaceShots(val sky: List<Shot>, val behind: List<Shot>)

@Composable
private fun rememberSky(model: Model, spot: Point): Found {
    val at = spot.observer
    val zone = model.zoneAt(at)
    val horizon = rememberHorizon(model, at)
    // From noon of the first day, so its night counts.
    val firstDay = model.fromDay
    val shots =
        rememberCached(
            model.results,
            listOf("place", at, firstDay, model.days),
            ready = horizon != null,
        ) {
            val h = horizon!!
            val start = firstDay?.let { wallClockTime(it, 12 * 60, zone) } ?: model.now()
            val end = start + model.days * 86_400.0
            PlaceShots(
                skyFromPlace(h, start, end),
                shotsFromPlace(h, peakTargets(h), start, end),
            )
        }
    if (horizon == null) return Found.Terrain
    if (shots == null) return Found.Working("Searching the sky of this place…")
    val only = model.plan.subject.takeIf { model.plan.what == What.SUBJECT }
    val keep = { s: Shot -> only == null || s.subject == only }
    // With all subjects, the sky has the first night of each one; the others are a tap away.
    val sky =
        shots.sky.filter(keep).let { s -> if (only == null) s.distinctBy { it.subject } else s }
    val behind = shots.behind.filter(keep)
    if (sky.isEmpty() && behind.isEmpty())
        return Found.Nothing("Nothing in these days. Try more days, or another subject.")
    return Found.Shots(
        "${horizon.groundM.toInt()} m, over the real horizon",
        horizon,
        listOfNotNull(
            Group(null, sky).takeIf { sky.isNotEmpty() },
            Group("Behind a peak of this horizon", behind).takeIf { behind.isNotEmpty() },
        ),
        named = only == null,
        more =
            if (only != null) emptyMap()
            else
                shots.sky
                    .groupingBy { it.subject }
                    .eachCount()
                    .mapValues { it.value - 1 }
                    .filter {
                        it.value > 0
                    },
    )
}

@Composable
private fun rememberMoments(model: Model, landmark: Point): Found {
    val at = landmark.observer
    val subject = model.plan.subject
    val moments =
        rememberCached(model.results, listOf("moments", subject, at)) {
            momentsFor(subject, at, model.now())
        }
    return moments?.let { Found.Moments(it) } ?: Found.Working("Searching the next months…")
}

@Composable
private fun rememberEclipses(model: Model): Found {
    val at = model.spot?.observer
    val events = rememberCached(model.results, listOf("eclipses")) { upcomingEclipses(model.now()) }
    val locals =
        rememberCached(model.results, listOf("eclipses at", events, at), ready = events != null) {
            if (at == null) emptyMap() else events!!.associateWith { localEclipse(it, at) }
        }
    return events?.let { Found.Eclipses(it, locals ?: emptyMap()) }
        ?: Found.Working("Searching the next eclipses…")
}

private val Wide = Modifier.widthIn(max = 640.dp).fillMaxWidth()

private fun LazyListScope.foundItems(model: Model, found: Found, zone: ZoneId) {
    when (found) {
        is Found.Ask ->
            item {
                Column(Wide, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Muted(found.text)
                    WideButton(found.button, found.action, Modifier.fillMaxWidth())
                }
            }
        is Found.Working -> item { Box(Wide) { Developing(found.text) } }
        Found.Terrain ->
            item {
                Box(Wide) {
                    model.spot?.let { HorizonStatus(model, it.observer, "Reading the horizon…") }
                }
            }
        is Found.Nothing -> item { Box(Wide) { Muted(found.text) } }
        is Found.Shots -> shotItems(model, found, zone)
        is Found.Moments -> momentItems(model, found.list, zone)
        is Found.Eclipses -> eclipseItems(model, found, zone)
    }
}

private fun LazyListScope.shotItems(model: Model, found: Found.Shots, zone: ZoneId) {
    for ((g, group) in found.groups.withIndex()) {
        if (group.title != null)
            item(key = "title $g") {
                Text(group.title, Wide.padding(start = 6.dp, top = 6.dp), color = Shade.muted)
            }
        // The first shot of the page is large.
        val large = if (g == 0) group.shots.first() else null
        if (large != null)
            item(key = "large") {
                Column(Wide, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    PhotoCard(
                        model,
                        large,
                        found.horizon,
                        zone,
                        longDate(large.unixUtc, zone),
                        shotDetail(large, found.named),
                    )
                    MoreNights(model, found, large)
                    Text(
                        found.note,
                        Modifier.padding(start = 6.dp),
                        color = Shade.muted,
                        fontSize = 14.sp,
                    )
                }
            }
        items(group.shots.filter { it !== large }, key = { "$g ${shotKey(it)}" }) { shot ->
            Column(Wide, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                PictureRow(
                    longDate(shot.unixUtc, zone),
                    remember(shot) { shotDetail(shot, found.named) },
                    { model.go(Screen.ShotView(shot)) },
                ) {
                    RowPhoto(model, shot, found.horizon, zone)
                }
                if (g == 0) MoreNights(model, found, shot)
            }
        }
    }
}

/** The other nights of the subject of [shot]: they change the first word of the sentence. */
@Composable
private fun MoreNights(model: Model, found: Found.Shots, shot: Shot) {
    val count = found.more[shot.subject] ?: return
    Chip(
        "$count more ${if (count == 1) "date" else "dates"} with ${theSubject(shot.subject)}",
        false,
    ) {
        model.change(Word.WHAT, model.plan.copy(what = What.SUBJECT, subject = shot.subject))
    }
}

private fun LazyListScope.momentItems(model: Model, list: List<Moment>, zone: ZoneId) {
    val subject = model.plan.subject
    item {
        Muted(
            "The next times when ${theSubject(subject)} is low, so a landmark can stand in front " +
                "of it. Tap one for the spots on the map.",
            Wide.padding(horizontal = 6.dp),
        )
    }
    if (list.isEmpty()) item { Muted("No good moment in the next months.", Wide) }
    items(list, key = { it.unixUtc }) { m ->
        Box(Wide) {
            PictureRow(
                longDate(m.unixUtc, zone),
                listOfNotNull(
                        if (m.rising) "After the rise" else "Before the set",
                        m.fraction?.let { moonWord(it) },
                        model.landmark
                            ?.takeIf { m.fraction == null }
                            ?.let { lightWord(m.unixUtc, it.observer).lowercase() },
                    )
                    .joinToString(", "),
                { model.go(Screen.Spots(m.unixUtc)) },
            ) {
                SubjectArt(subject, side = 56.dp)
            }
        }
    }
    item(key = "custom") {
        Box(Wide) { CustomMoment(zone, model.today(zone)) { model.go(Screen.Spots(it)) } }
    }
}

/** Another time for the line of spots: a day and a time of the place, from [today]. */
@Composable
private fun CustomMoment(zone: ZoneId, today: LocalDate, onPick: (Double) -> Unit) {
    var day by remember { mutableStateOf(today) }
    var minutes by remember { mutableStateOf(20 * 60) }
    Print(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Another time", style = Section)
            StepRow(
                dayFormat().format(day),
                "The day before",
                "The next day",
                { day = day.minusDays(1) },
                { day = day.plusDays(1) },
            )
            StepRow(
                "%02d:%02d".format(Locale.ROOT, minutes / 60, minutes % 60),
                "15 minutes earlier",
                "15 minutes later",
                { minutes = (minutes - 15 + 1440) % 1440 },
                { minutes = (minutes + 15) % 1440 },
            )
            WideButton(
                "Show the spots",
                { onPick(wallClockTime(day, minutes, zone)) },
                Modifier.fillMaxWidth(),
                primary = false,
            )
        }
    }
}

private fun LazyListScope.eclipseItems(model: Model, found: Found.Eclipses, zone: ZoneId) {
    items(found.list, key = { it.peakUtc }) { e ->
        val local = found.locals[e]
        val here =
            when {
                !found.locals.containsKey(e) -> "…"
                local == null -> "not visible here"
                !local.visible -> if (e.solar) "the sun is down here" else "the moon is down here"
                e.solar -> "${percent(local.coverage)} of the sun here"
                else -> "${ECLIPSE_NAMES[local.kind]!!.lowercase()} here"
            }
        Box(Wide) {
            PictureRow(
                date(e.peakUtc, zone),
                "${eclipseName(e)}, $here",
                { model.go(Screen.EclipseMap(e)) },
            ) {
                SubjectArt(if (e.solar) null else SubjectId.MOON, side = 56.dp)
            }
        }
    }
}
