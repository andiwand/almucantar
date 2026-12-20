package at.stefl.almucantar.shared

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.core.Observer
import java.time.ZoneId
import java.util.Locale

/** The name of a place for the top of the screen: short, without "near" and the coordinates. */
fun shortPlaceName(place: Place): String =
    place.name?.substringBefore(" · ")?.removePrefix("near ")
        ?: "%.2f°, %.2f°"
            .format(Locale.ROOT, place.observer.latitudeDeg, place.observer.longitudeDeg)

/** Where the place comes from, as a sentence. */
fun placeSourceText(place: Place): String =
    when (place.source) {
        PlaceSource.DEVICE,
        PlaceSource.LAST -> "From your location"
        PlaceSource.MANUAL -> "The place you chose"
        PlaceSource.TIME_ZONE,
        PlaceSource.DEFAULT -> "A guess from your time zone"
    }

/** The search field of a sheet. */
@Composable
fun SearchField(
    query: String,
    onQuery: (String) -> Unit,
    hint: String,
    modifier: Modifier = Modifier,
    trailing: @Composable () -> Unit = {},
) {
    val skin = LocalSkin.current
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .background(skin.raised, CircleShape)
            .padding(start = 16.dp, end = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Glyph(GlyphKind.SEARCH, null, tint = skin.ink)
        BasicTextField(
            query,
            onQuery,
            Modifier.weight(1f).padding(vertical = 12.dp).semantics { contentDescription = hint },
            singleLine = true,
            textStyle = TextStyle(color = skin.ink, fontSize = 17.sp),
            cursorBrush = SolidColor(skin.ink),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            decorationBox = { field ->
                if (query.isEmpty()) Text(hint, color = skin.soft, fontSize = 17.sp, maxLines = 1)
                field()
            },
        )
        trailing()
    }
}

/**
 * The place sheet: the place, the ways to change it, and what the view shows ([view], the switches
 * of the app). [status] are the times of the day and the state of the data, for example the
 * terrain. [onMore] opens the rest of the settings.
 */
@Composable
fun PlaceSheet(
    place: Place,
    deviceZone: ZoneId,
    status: List<String>,
    offline: Boolean,
    onDrop: (Observer, String, ZoneId) -> Unit,
    onUseDevice: () -> Unit,
    onMap: () -> Unit,
    onMore: () -> Unit,
    moreText: String,
    onClose: () -> Unit,
    first: @Composable ColumnScope.() -> Unit = {},
    /** Why "Use my location" gave no place, for the user. */
    message: String? = null,
    view: @Composable ColumnScope.() -> Unit,
) {
    val context = LocalContext.current
    val skin = LocalSkin.current
    val map by produceState<BaseMap?>(null) { value = BaseMapStore.load(context) }
    var query by remember { mutableStateOf("") }
    var keeping by remember { mutableStateOf(false) }
    Sheet("Place", onClose) {
        first()
        SheetTitle(shortPlaceName(place), placeSourceText(place))
        for (line in status) {
            Text(line, Modifier.padding(top = 2.dp), color = skin.soft, fontSize = 14.sp)
        }
        SearchField(
            query,
            { query = it },
            "Another town",
            Modifier.padding(top = 16.dp, bottom = 8.dp),
        )
        val results = remember(map, query) { map?.search(query).orEmpty().take(5) }
        for (p in results) {
            Column(
                Modifier.fillMaxWidth()
                    .clickable(role = Role.Button) {
                        val m = map ?: return@clickable
                        onDrop(
                            p.observer,
                            droppedPlaceName(m, p.observer, p.name),
                            m.timeZoneAt(p.observer, deviceZone),
                        )
                        onClose()
                    }
                    .padding(vertical = 10.dp)
            ) {
                Text(p.name, color = skin.ink, fontSize = 16.5.sp)
                if (p.country.isNotEmpty()) Text(p.country, color = skin.soft, fontSize = 14.sp)
            }
        }
        if (results.isEmpty()) {
            SheetRow("Use my location", GlyphKind.LOCATE, message, onClick = onUseDevice)
            SheetRow("Choose on the map", GlyphKind.MAP, onClick = onMap)
            if (offline) {
                SheetRow(
                    "Keep the terrain offline",
                    GlyphKind.DOWNLOAD,
                    trailing = if (keeping) null else GlyphKind.GO,
                ) {
                    keeping = !keeping
                }
                if (keeping) OfflineSection(place)
            }
            SheetGroup("This view")
            view()
            SheetRow(moreText, onClick = onMore)
        }
    }
}

/**
 * The first start: one question, with the sky of the app behind it. The app asks for the permission
 * only after the tap. [waiting] is true while the device looks for its location.
 */
@Composable
fun FirstStart(
    why: String,
    waiting: Boolean,
    message: String?,
    onUseDevice: () -> Unit,
    onChoose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val skin = LocalSkin.current
    Dock(modifier) {
        Column(
            Modifier.padding(horizontal = 6.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            SheetTitle("Where are you?")
            Text(
                message ?: "$why Your location stays on this phone.",
                color = skin.soft,
                fontSize = 16.sp,
            )
            WideButton(
                if (waiting) "Looking for your location …" else "Use my location",
                onUseDevice,
                Modifier.fillMaxWidth().padding(top = 8.dp),
                enabled = !waiting,
            )
            WideButton("Choose a place", onChoose, Modifier.fillMaxWidth(), primary = false)
        }
    }
}
