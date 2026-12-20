package at.stefl.sternstunde

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.core.content.ContextCompat
import at.stefl.almucantar.shared.UserAgent
import at.stefl.almucantar.shared.drawBehindSystemBars

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        UserAgent.init(this)
        // The app is always dark, so the icons of the system bars are always light.
        drawBehindSystemBars(lightBars = false)
        // The user holds the phone up and watches the sky, so the screen stays on.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // The star data is a few hundred kilobytes; the app reads it once.
        val stars =
            StarData.decode(assets.open("stars.json").bufferedReader().use { it.readText() })
        // The demo mode of the store screenshots, only in a debug build.
        val scene = ScreenshotMode.scene(intent)

        // The app asks for the location only when the user taps "Use my location".
        val allowed =
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED
        setContent { StarScreen(stars, locationAllowed = allowed, scene = scene) }
    }
}
