package at.stefl.almucantar.shared

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The privacy policy of all apps, on the page of the family (`web/home/privacy/`). */
const val PRIVACY_POLICY_URL = "https://andiwand.github.io/almucantar/privacy/"

/**
 * The last group of the settings of each app: the privacy policy, which opens in the browser
 * (Google Play asks for this link in each app), and the [sources] of the data.
 */
@Composable
fun AboutGroup(sources: List<String>) {
    val uri = LocalUriHandler.current
    SheetGroup("About")
    SheetRow("Privacy policy", detail = "Opens in the browser") { uri.openUri(PRIVACY_POLICY_URL) }
    Column(
        Modifier.padding(top = 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        for (line in sources) {
            Text(line, color = LocalSkin.current.soft, fontSize = 14.sp, lineHeight = 19.sp)
        }
    }
}
