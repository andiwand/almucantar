package at.stefl.alidade

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.dp
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.RoundButton
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.WideButton
import java.util.Locale
import kotlinx.coroutines.CancellationException

// The kept shots and places. The next shot is large, with the way to it.

@Composable
fun KeptScreen(model: Model) {
    val context = LocalContext.current
    val now = remember { model.now() }
    val shots = model.favoriteShots.toList()
    // The next one first; a shot of the past goes to the end.
    val (past, coming) = shots.sortedBy { it.unixUtc }.partition { it.unixUtc < now - 3600 }
    val next = coming.firstOrNull()
    val rest = coming.drop(1) + past.reversed()
    // One horizon after the other: each one loads tiles, and the next shot is the first.
    val horizons = remember { mutableStateMapOf<Observer, Horizon>() }
    LaunchedEffect(shots) {
        for (at in (coming + past).map { it.spot }.distinct()) {
            try {
                horizons[at] = model.horizon(at)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                // Offline: the row has an empty sky.
            }
        }
    }
    val insets = WindowInsets.safeDrawing.asPaddingValues()
    val direction = LocalLayoutDirection.current
    val wide = Modifier.widthIn(max = 640.dp).fillMaxWidth()
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding =
            PaddingValues(
                start = insets.calculateStartPadding(direction) + 18.dp,
                end = insets.calculateEndPadding(direction) + 18.dp,
                top = insets.calculateTopPadding() + 10.dp,
                bottom = insets.calculateBottomPadding() + 24.dp,
            ),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        item(key = "head") {
            Column(wide, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                RoundButton(GlyphKind.BACK, "Back", { model.back() }, onSky = false)
                Column(Modifier.padding(horizontal = 6.dp)) {
                    SheetTitle(
                        "Kept",
                        if (shots.isEmpty() && model.favoritePlaces.isEmpty())
                            "Nothing yet. “Keep this shot” puts a shot here, and a place has a " +
                                "bookmark on its map."
                        else null,
                    )
                }
            }
        }
        if (next != null)
            item(key = "next") {
                Column(wide, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    val zone = model.zoneAt(next.spot)
                    PhotoCard(
                        model,
                        next,
                        horizons[next.spot],
                        zone,
                        longDate(next.unixUtc, zone),
                        "${shotTitle(next)}, ${until(next.unixUtc - now)}",
                    )
                    WideButton(
                        "Navigate",
                        { navigate(context, next) },
                        Modifier.fillMaxWidth(),
                        glyph = GlyphKind.NAVIGATE,
                    )
                }
            }
        items(rest, key = { shotKey(it) }) { shot ->
            val zone = model.zoneAt(shot.spot)
            Box(wide) {
                PictureRow(
                    longDate(shot.unixUtc, zone),
                    "${shotTitle(shot)}, ${until(shot.unixUtc - now)}",
                    { model.go(Screen.ShotView(shot)) },
                    trailing = { Remove("shot") { model.toggleFavorite(shot) } },
                ) {
                    RowPhoto(model, shot, horizons[shot.spot], zone)
                }
            }
        }
        if (model.favoritePlaces.isNotEmpty())
            item(key = "places") {
                Text("Places", wide.padding(start = 6.dp, top = 12.dp), style = Section)
            }
        items(model.favoritePlaces.toList(), key = { placeKey(it) }) { place ->
            Box(wide.padding(start = 6.dp)) {
                PictureRow(
                    placeTitle(place),
                    "%.4f°, %.4f°".format(Locale.ROOT, place.latitudeDeg, place.longitudeDeg) +
                        (place.groundM?.let { ", ${it.toInt()} m" } ?: ""),
                    { model.openPlace(place) },
                    trailing = { Remove("place") { model.toggleFavorite(place) } },
                ) {}
            }
        }
    }
}

@Composable
private fun Remove(what: String, onClick: () -> Unit) {
    RoundButton(GlyphKind.CLEAR, "Remove this $what", onClick, onSky = false)
}

/** "in 18 days", "now", or "3 days ago". */
private fun until(seconds: Double): String =
    untilText(seconds).let { if (seconds >= 60) "in $it" else it }
