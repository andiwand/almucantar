package at.stefl.sonnseite

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.edit
import at.stefl.almucantar.shared.AboutGroup
import at.stefl.almucantar.shared.LensCorrectionRow
import at.stefl.almucantar.shared.LensStore
import at.stefl.almucantar.shared.Sheet
import at.stefl.almucantar.shared.SheetGroup
import at.stefl.almucantar.shared.SheetRow
import at.stefl.almucantar.shared.SheetSwitch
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

/** The switches of the settings. */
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

/** The settings: what the view shows, the camera lens, the privacy policy, and the sources. */
@Composable
fun SettingsSheet(
    settings: Settings,
    lens: LensStore,
    onLens: () -> Unit,
    onTap: () -> Unit,
    onClose: () -> Unit,
) {
    Sheet("Settings", onClose) {
        SheetTitle("Settings")
        SheetGroup("This view")
        SheetSwitch(
            "Mountains on the horizon",
            settings.terrain.value,
            { settings.terrain.value = it },
            "Loads 2–5 MB of elevation data for each 1° area",
        )
        SheetSwitch(
            "Longest and shortest day",
            settings.guides.value,
            { settings.guides.value = it },
        )
        SheetGroup("Camera lens")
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
        AboutGroup(
            listOf(
                "Landmark map: © OpenStreetMap contributors",
                "Place map: Natural Earth (public domain)",
                TERRAIN_SOURCE.attribution,
            )
        )
    }
}
