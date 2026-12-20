package at.stefl.alidade

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetGroup
import at.stefl.almucantar.shared.SheetRow
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.WideButton
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

// The sheets of the words of the sentence: what, behind what, from where, and when.

@Composable
fun WordSheet(model: Model, word: Word, here: Here, onClose: () -> Unit) {
    when (word) {
        Word.WHAT -> WhatSheet(model, onClose)
        Word.BEHIND -> BehindSheet(model, onClose)
        Word.FROM -> FromSheet(model, here, onClose)
        Word.DAYS -> DaysSheet(model, onClose)
    }
}

@Composable
private fun WhatSheet(model: Model, onClose: () -> Unit) {
    val plan = model.plan
    fun pick(next: Plan) {
        model.change(Word.WHAT, next)
        onClose()
    }
    Sheet("What do you want to catch?", onClose) {
        SheetTitle("What do you want to catch?")
        Spacer(Modifier.height(16.dp))
        // Null is the eclipse. The order is the one of the design.
        val tiles =
            listOf(
                SubjectId.MOON,
                SubjectId.SUN,
                SubjectId.MILKY_WAY,
                null,
                SubjectId.VENUS,
                SubjectId.JUPITER,
                SubjectId.SATURN,
                SubjectId.MARS,
            )
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (row in tiles.chunked(2)) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (id in row) {
                        Tile(
                            id?.let { subjectOf(it).name } ?: "Eclipse",
                            if (id == null) plan.what == What.ECLIPSE
                            else plan.what == What.SUBJECT && plan.subject == id,
                            Modifier.weight(1f),
                            { SubjectArt(id, side = 60.dp, color = Color.Transparent) },
                        ) {
                            pick(
                                if (id == null) plan.copy(what = What.ECLIPSE)
                                else plan.copy(what = What.SUBJECT, subject = id)
                            )
                        }
                    }
                }
            }
            Tile("Everything in the sky", plan.what == What.ALL, Modifier.fillMaxWidth()) {
                pick(plan.copy(what = What.ALL))
            }
        }
    }
}

@Composable
private fun Tile(
    text: String,
    chosen: Boolean,
    modifier: Modifier,
    picture: (@Composable ColumnScope.() -> Unit)? = null,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier
            .clip(shape)
            .background(Color(0x14FFFFFF), shape)
            .border(2.dp, if (chosen) Shade.accent else Color.Transparent, shape)
            .clickable(role = Role.RadioButton, onClick = onClick)
            .semantics { selected = chosen }
            .heightIn(min = 52.dp)
            .padding(horizontal = 8.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
    ) {
        picture?.invoke(this)
        Text(
            text,
            color = Shade.ink,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
        )
    }
}

private fun check(chosen: Boolean) = if (chosen) GlyphKind.CHECK else null

@Composable
private fun BehindSheet(model: Model, onClose: () -> Unit) {
    val plan = model.plan
    val landmark = model.landmark
    Sheet("Behind what?", onClose) {
        SheetTitle("Behind what?")
        SheetRow(
            "Over the horizon",
            detail = "The open sky, and each peak that you see from your place",
            trailing = check(!plan.behindLandmark),
        ) {
            model.change(Word.BEHIND, plan.copy(behindLandmark = false))
            onClose()
        }
        if (landmark != null) {
            SheetRow(
                inSentence(model.landmarkTitle).replaceFirstChar { it.uppercase() },
                detail = landmark.groundM?.let { "${it.toInt() + model.extraM} m" },
                trailing = check(plan.behindLandmark),
            ) {
                model.change(Word.BEHIND, plan.copy(behindLandmark = true))
                onClose()
            }
        }
        SheetRow(
            if (landmark == null) "A summit or a tower" else "Another summit or tower",
            GlyphKind.MAP,
            "Choose it on the map",
        ) {
            onClose()
            model.go(Screen.Landmark)
        }
        if (landmark != null && plan.behindLandmark) BuildingRow(model)
    }
}

/** The height of a building on the landmark. */
@Composable
fun BuildingRow(model: Model) {
    StepRow(
        "${model.extraM} m",
        "10 m lower",
        "10 m higher",
        {
            model.extraM = max(0, model.extraM - 10)
            model.save()
        },
        {
            model.extraM = min(900, model.extraM + 10)
            model.save()
        },
        label = "A building on it",
    )
}

@Composable
private fun FromSheet(model: Model, here: Here, onClose: () -> Unit) {
    val plan = model.plan
    val spot = model.spot
    // The sheet stays until the location is there, so the user sees the search and a failure.
    val before = remember { here.found }
    LaunchedEffect(here.found) { if (here.found != before) onClose() }
    Sheet("From where?", onClose) {
        SheetTitle("From where?")
        SheetRow(
            if (model.locating) LOOKING else "Where I am",
            GlyphKind.LOCATE,
            here.message,
            trailing = check(spot != null && model.showsHere && !plan.wherever),
            onClick = here.use,
        )
        SheetRow(
            "A place on the map",
            GlyphKind.MAP,
            if (spot != null && !model.showsHere && spot.name.isNotEmpty()) "Now near ${spot.name}"
            else null,
        ) {
            onClose()
            model.go(Screen.Spot)
        }
        if (plan.what != What.ECLIPSE) {
            SheetRow(
                "Wherever it works",
                GlyphKind.PIN,
                "The line of places where you can stand",
                trailing = check(plan.wherever),
            ) {
                model.change(Word.FROM, plan.copy(wherever = true))
                onClose()
                // Without a landmark, the sentence asks for it first.
                if (model.landmark?.groundM != null) model.go(Screen.Spots(null))
            }
        }
        if (model.favoritePlaces.isNotEmpty()) {
            SheetGroup("Your places")
            for (place in model.favoritePlaces.toList()) {
                SheetRow(
                    placeTitle(place),
                    GlyphKind.BOOKMARK_FILLED,
                    trailing =
                        check(!plan.wherever && spot != null && placeKey(spot) == placeKey(place)),
                ) {
                    model.setSpot(place.observer, place.name)
                    onClose()
                }
            }
        }
        if (spot != null && !model.isFavorite(spot)) {
            SheetRow("Keep this place", GlyphKind.BOOKMARK, trailing = null) {
                model.toggleFavorite(spot)
            }
        }
    }
}

/** The name of a kept place. */
fun placeTitle(place: Point): String =
    place.label
        ?: if (place.name.isNotEmpty()) "Near ${place.name}"
        else "%.4f°, %.4f°".format(Locale.ROOT, place.latitudeDeg, place.longitudeDeg)

private fun longDay() = DateTimeFormatter.ofPattern("EEE d MMM yyyy", Locale.getDefault())

@Composable
private fun DaysSheet(model: Model, onClose: () -> Unit) {
    val zone = model.zoneAt(model.spot?.observer)
    var from by remember { mutableStateOf(model.fromDay) }
    var days by remember { mutableStateOf(model.days) }
    Sheet("When?", onClose) {
        SheetTitle("When?")
        SheetRow("From now", trailing = check(from == null)) { from = null }
        SheetRow("From another day", trailing = check(from != null)) {
            if (from == null) from = model.today(zone)
        }
        from?.let { day ->
            Spacer(Modifier.height(8.dp))
            StepRow(
                longDay().format(day),
                "The day before",
                "The next day",
                { from = day.minusDays(1) },
                { from = day.plusDays(1) },
            )
        }
        SheetGroup("How long")
        // Two rows of three that fill the width, so all choices show at once.
        for (row in listOf(listOf(1, 2, 3), listOf(7, 14, 30))) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (d in row) {
                    Chip(
                        if (d == 1) "1 night" else "$d days",
                        d == days,
                        Modifier.weight(1f),
                        centered = true,
                    ) {
                        days = d
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
        WideButton(
            "Show the shots",
            {
                model.fromDay = from
                model.days = days
                model.save()
                onClose()
            },
            Modifier.fillMaxWidth(),
        )
    }
}
