package at.stefl.sternstunde

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.HorizonProfile
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.SearchField
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.drawHill
import at.stefl.almucantar.shared.onSky
import java.text.Normalizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The list of what is up has the stars to this magnitude. */
private const val UP_STAR_MAG = 1.3f

/** These objects are in the list too: everybody looks for them. */
private val UP_OBJECTS = setOf("M45", "M31", "M42")

/** A thing lower than this is in the haze, so the list does not have it. */
private const val UP_MIN_DEG = 5.0

private val MARKS = Regex("\\p{M}")

/** Without accents and in lower case, so "alnilam" finds "Alnilam". */
private fun fold(text: String) =
    Normalizer.normalize(text, Normalizer.Form.NFD).replace(MARKS, "").lowercase()

/** An entry of the search: the name, the kind, the target, and the folded name. */
internal class FindEntry(
    val name: String,
    val kind: String,
    val target: Target,
    /** The name in a catalogue, for example "M31". */
    val id: String? = null,
) {
    private val key = fold(name)
    private val idKey = id?.let { fold(it).replace(" ", "") }

    /** How well the folded text [q] fits: 0 is the best, and null is not at all. */
    fun rank(q: String): Int? {
        val short = q.replace(" ", "")
        return when {
            idKey == short -> 0
            key.startsWith(q) -> 1
            idKey != null && idKey.startsWith(short) -> 1
            q in key -> 2
            else -> null
        }
    }
}

/** The entries that fit to a text, the best first. */
internal fun findEntries(entries: List<FindEntry>, text: String): List<FindEntry> {
    val q = fold(text.trim())
    return entries
        .mapNotNull { e -> e.rank(q)?.let { it to e } }
        .sortedBy { it.first }
        .map { it.second }
        .take(20)
}

internal fun entries(stars: StarData): List<FindEntry> =
    PLANETS.map { FindEntry(it.second.first, "Planet", Target.PlanetTarget(it.first)) } +
        listOf(
            FindEntry("Moon", "Moon", Target.Moon),
            FindEntry("Sun", "Star", Target.Sun),
            FindEntry("Milky Way center", "Milky Way", Target.GalacticCenter),
        ) +
        stars.objects.mapIndexed { i, o ->
            val kind = if (o.mag >= BINOCULARS_MAG) "${o.kind}, for binoculars" else o.kind
            FindEntry(o.name, kind, Target.ObjectTarget(i), o.id)
        } +
        stars.constellations.mapIndexed { i, c ->
            FindEntry(c.name, "Constellation", Target.ConstellationTarget(i))
        } +
        stars.names.map { (i, name) ->
            FindEntry(name, "Star · %.1f".format(stars.mag[i]), Target.Star(i))
        }

/** A thing of the list "Up now", with its height over the night. */
private class UpThing(val target: Target, val night: ThingNight, val color: Color)

/** The bright things with their heights over the night of [sky], the highest one first. */
private fun upThings(
    stars: StarData,
    sky: SkyAt,
    night: Night,
    profile: HorizonProfile?,
    now: Boolean,
): List<UpThing> {
    val targets = buildList {
        for (p in sky.planets) add(Target.PlanetTarget(p.planet) to p.color)
        if (sky.moon.fraction >= 0.02) add(Target.Moon to Color(0xFFFFF3D0))
        for (i in 0 until stars.size) {
            if (stars.mag[i] > UP_STAR_MAG) break
            if (i in stars.names) add(Target.Star(i) to StarLook.color(stars.bv[i]))
        }
        stars.objects.forEachIndexed { i, o ->
            if (o.mag <= UP_STAR_MAG || o.id in UP_OBJECTS)
                add(Target.ObjectTarget(i) to Color(200, 215, 255))
        }
    }
    return targets
        .filter { (t, _) ->
            val d = t.direction(sky)
            !now || d.altitudeDeg > maxOf(UP_MIN_DEG, horizonAt(profile, d.azimuthDeg))
        }
        .map { (t, color) -> UpThing(t, t.over(night, stars, sky.observer, profile), color) }
        .filter { now || it.night.bestDeg > UP_MIN_DEG }
        .sortedByDescending {
            if (now) it.target.direction(sky).altitudeDeg else it.night.bestDeg.toDouble()
        }
}

/**
 * The search. Without a text, it shows what is up now (or in the coming night, if the sky is
 * bright), each with the shape of its way over the night.
 */
@Composable
fun FindPage(
    stars: StarData,
    sky: SkyAt,
    night: Night,
    profile: HorizonProfile?,
    onClose: () -> Unit,
    onPick: (Target) -> Unit,
) {
    val skin = LocalSkin.current
    val entries = remember(stars) { entries(stars) }
    // The back key closes the search, not the app.
    BackHandler(onBack = onClose)
    var query by remember { mutableStateOf("") }
    val q = fold(query.trim())
    // The list stays the same while the page is open.
    val opened = remember { sky }
    val openedNight = remember { night }
    val dark = opened.sun.altitudeDeg < -4
    val up by
        produceState<List<UpThing>?>(null) {
            value =
                withContext(Dispatchers.Default) {
                    upThings(stars, opened, openedNight, profile, dark)
                }
        }
    Box(Modifier.fillMaxSize().background(Color(0xFF070C1C)).onSky()) {
        Column(
            Modifier.align(Alignment.TopCenter).widthIn(max = 560.dp).fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            SearchField(query, { query = it }, "Star, planet, galaxy") {
                RoundButton(GlyphKind.CLEAR, "Close the search", onClose, onSky = false)
            }
            LazyColumn(Modifier.fillMaxSize()) {
                if (q.isEmpty()) {
                    item {
                        Box(Modifier.padding(top = 14.dp, bottom = 6.dp)) {
                            SheetTitle(if (dark) "Up now" else "Up tonight")
                        }
                    }
                    items(up.orEmpty()) { thing ->
                        UpRow(thing, stars, opened, openedNight, dark) { onPick(thing.target) }
                    }
                    if (up != null) {
                        item {
                            Text(
                                (if (dark) "The line is now. "
                                else "The direction is the one at the best time. ") +
                                    "Each shape shows the height from " +
                                    if (openedNight.hasDusk) "dusk to dawn." else "noon to noon.",
                                Modifier.padding(vertical = 14.dp),
                                color = skin.soft,
                                fontSize = 14.sp,
                            )
                        }
                    }
                } else {
                    val found = findEntries(entries, query)
                    if (found.isEmpty()) {
                        item {
                            Text(
                                "Nothing has this name",
                                Modifier.padding(vertical = 14.dp),
                                color = skin.soft,
                                fontSize = 16.sp,
                            )
                        }
                    }
                    items(found) { entry ->
                        Row(
                            Modifier.fillMaxWidth()
                                .clickable(role = Role.Button) { onPick(entry.target) }
                                .padding(vertical = 14.dp, horizontal = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                entry.name,
                                Modifier.weight(1f),
                                color = skin.ink,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Medium,
                            )
                            Text(
                                entry.kind,
                                Modifier.padding(start = 12.dp),
                                color = skin.soft,
                                fontSize = 14.sp,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun UpRow(
    thing: UpThing,
    stars: StarData,
    sky: SkyAt,
    night: Night,
    now: Boolean,
    onClick: () -> Unit,
) {
    val skin = LocalSkin.current
    Column(Modifier.clickable(role = Role.Button, onClick = onClick)) {
        Row(
            Modifier.fillMaxWidth().padding(vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Canvas(Modifier.padding(top = 4.dp).size(36.dp)) {
                drawCircle(thing.color.copy(alpha = 0.16f), size.width / 2)
                val r = if (thing.target == Target.Moon) 0.3f else 0.17f
                drawCircle(thing.color, size.width * r)
            }
            Column(Modifier.weight(1f)) {
                Text(
                    thing.target.name(stars),
                    color = skin.ink,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                )
                // In the day, the direction of now does not help.
                val best = thing.night.bestUtc
                val direction =
                    remember(thing) {
                        if (now || best == null) thing.target.direction(sky)
                        else thing.target.directionAt(stars, best, sky.observer)
                    }
                Text(
                    rowText(
                        whereText(direction),
                        thing.target.magnitude(stars, sky),
                        sky.moon.fraction.takeIf { thing.target == Target.Moon },
                    ),
                    color = skin.soft,
                    fontSize = 14.sp,
                )
                Canvas(Modifier.padding(top = 4.dp).fillMaxWidth().height(32.dp)) {
                    val color = thing.color.copy(alpha = 0.45f)
                    drawHill(thing.night.heights, 90f, 1f, color, color, size.height, whole = true)
                    if (now) {
                        val x = night.part(sky.unixUtc) * size.width
                        drawLine(Color.White, Offset(x, 0f), Offset(x, size.height), 2.dp.toPx())
                    }
                }
            }
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(skin.line))
    }
}
