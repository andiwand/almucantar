package at.stefl.sonnseite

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
        // The top of the screen is a dark sky, a blue sky, or the camera image, so the icons of the
        // system bars are always light, also when the system uses its light theme.
        drawBehindSystemBars(lightBars = false)
        // The user holds the phone up and watches the sky, so the screen stays on.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // The demo mode of the store screenshots, only in a debug build.
        val scene = ScreenshotMode.scene(intent)
        // The app asks for the location only when the user taps "Use my location".
        val allowed =
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED
        setContent { SkyScreen(locationAllowed = allowed, scene = scene) }
    }
}
