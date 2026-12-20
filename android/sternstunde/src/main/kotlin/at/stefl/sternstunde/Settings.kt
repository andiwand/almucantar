package at.stefl.sternstunde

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

/** The settings of sternstunde. */
class Settings(
    /** The lines and the names of the constellations. */
    val lines: BooleanSetting,
    /** The terrain horizon; when it is off, the app downloads nothing. */
    val terrain: BooleanSetting,
    /** The red light, so the eyes stay adapted to the dark. */
    val red: BooleanSetting,
    /** True after the app offered the red light, so it does that only once. */
    val redOffered: BooleanSetting,
)

@Composable
fun rememberSettings(): Settings {
    val context = LocalContext.current
    return remember {
        val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        fun setting(key: String, default: Boolean) =
            BooleanSetting(mutableStateOf(preferences.getBoolean(key, default))) {
                preferences.edit { putBoolean(key, it) }
            }
        Settings(
            setting("lines", true),
            setting("terrain", true),
            setting("red", false),
            setting("red_offered", false),
        )
    }
}

/**
 * The settings of the demo mode of the store screenshots: the constellation lines, no terrain (the
 * demo mode downloads nothing), and the red light of [scene]. A change is never stored.
 */
fun demoSettings(scene: ScreenshotScene): Settings {
    fun fixed(value: Boolean) = BooleanSetting(mutableStateOf(value)) {}
    return Settings(fixed(true), fixed(false), fixed(scene.red), fixed(true))
}

/** The camera lens, the privacy policy, and the sources of the data. */
@Composable
fun MoreSheet(
    lens: LensStore,
    stars: String,
    onLens: () -> Unit,
    onTap: () -> Unit,
    onClose: () -> Unit,
) {
    Sheet("Camera lens, privacy, sources", onClose) {
        SheetTitle("Camera lens")
        SheetRow(
            "Check the lens",
            detail = "Tap bright stars at several places of the camera image",
            onClick = onLens,
        )
        LensCorrectionRow(lens)
        SheetRow(
            "Line up with a tap",
            detail = "Tap a bright star, a planet, or the moon in the camera image",
            onClick = onTap,
        )
        SheetGroup("Privacy")
        PrivacyLink()
        SheetGroup("Sources")
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (line in
                listOf(
                    stars,
                    TERRAIN_SOURCE.attribution,
                    "Maps: Natural Earth (public domain), © OpenStreetMap contributors",
                )) {
                Text(line, color = LocalSkin.current.soft, fontSize = 14.sp)
            }
        }
    }
}
