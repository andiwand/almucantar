package at.stefl.sonnseite

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import at.stefl.almucantar.shared.LensCorrectionRow
import at.stefl.almucantar.shared.LensStore
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.PrivacyLink
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetGroup
import at.stefl.almucantar.shared.SheetRow
import at.stefl.almucantar.shared.SheetTitle
import at.stefl.almucantar.shared.TERRAIN_SOURCE

/** The shared preferences of the settings and of the lens correction. */
const val PREFERENCES = "settings"
private const val KEY_TERRAIN = "terrain_horizon"
private const val KEY_GUIDES = "solstice_paths"

/** A switch of the settings. A change is stored at once. */
class BooleanSetting(
    private val state: MutableState<Boolean>,
    private val save: (Boolean) -> Unit,
) {
    var value: Boolean
        get() = state.value
        set(value) {
            state.value = value
            save(value)
        }
}

/** The switches of the place sheet. */
class Settings(
    /** The terrain horizon; when it is off, the app downloads nothing. */
    val terrain: BooleanSetting,
    /** The paths of the longest and the shortest day. */
    val guides: BooleanSetting,
)

@Composable
fun rememberSettings(): Settings {
    val context = LocalContext.current
    return remember {
        val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        fun setting(key: String) =
            BooleanSetting(mutableStateOf(preferences.getBoolean(key, true))) {
                preferences.edit { putBoolean(key, it) }
            }
        Settings(setting(KEY_TERRAIN), setting(KEY_GUIDES))
    }
}

/** The camera lens, the privacy policy, and the sources of the data. */
@Composable
fun MoreSheet(lens: LensStore, onLens: () -> Unit, onTap: () -> Unit, onClose: () -> Unit) {
    Sheet("Camera lens, privacy, sources", onClose) {
        SheetTitle("Camera lens")
        SheetRow(
            "Check the lens",
            detail = "Tap the sun or the moon at several places of the camera image",
            onClick = onLens,
        )
        LensCorrectionRow(lens)
        SheetRow(
            "Line up with a tap",
            detail = "Tap the sun or the moon in the camera image",
            onClick = onTap,
        )
        SheetGroup("Privacy")
        PrivacyLink()
        SheetGroup("Sources")
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (line in
                listOf(
                    "Landmark map: © OpenStreetMap contributors",
                    "Place map: Natural Earth (public domain)",
                    TERRAIN_SOURCE.attribution,
                )) {
                Text(line, color = LocalSkin.current.soft, fontSize = 14.sp)
            }
        }
    }
}
