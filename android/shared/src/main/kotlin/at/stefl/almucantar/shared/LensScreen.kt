package at.stefl.almucantar.shared

import android.Manifest
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.headingFromDirection
import at.stefl.almucantar.core.project
import at.stefl.almucantar.core.unproject
import kotlin.math.sqrt

/** The object of a tap of the lens check: its name and its true direction. */
class TappedObject(val name: String, val truth: Horizontal)

/** A tap this near to the detected sun takes the center of the sun. */
private const val SUN_TOUCH_DP = 56

/**
 * With [once], this is the old alignment "Line up with a tap": one tap is enough. Else it is the
 * lens check: the user taps the sun, the moon, or stars in the camera image at several places of
 * the image. The first tap also aligns the heading, as the old alignment did. [identify] finds the
 * object from the direction of a tap with the current heading and the error of the heading.
 */
@Composable
fun LensScreen(
    tracker: HeadingTracker,
    lens: LensStore,
    /** What the user can tap now, for example "the sun", or null if there is nothing. */
    targets: String?,
    tapErrorDeg: Double,
    detectSun: Boolean,
    identify: (Horizontal, Double) -> TappedObject?,
    onClose: (String?) -> Unit,
    once: Boolean,
    modifier: Modifier = Modifier,
    drawSky: DrawScope.(View) -> Unit,
) {
    BackHandler { onClose(null) }
    val state = rememberCameraSky()
    var allowed by remember { mutableStateOf<Boolean?>(null) }
    val askForCamera = rememberPermission(Manifest.permission.CAMERA) { allowed = it }
    LaunchedEffect(Unit) { askForCamera() }
    OnPermissionRead(Manifest.permission.CAMERA) {
        // Without an answer yet, the question of the system is on the screen.
        if (it || allowed == true) allowed = it
    }
    var taps by remember(tracker.frameEpoch) { mutableStateOf(listOf<LensTap>()) }
    var fit by remember(tracker.frameEpoch) { mutableStateOf<LensFit?>(null) }
    var message by remember(tracker.frameEpoch) { mutableStateOf<String?>(null) }

    val onTap = { at: Offset ->
        val view = state.view
        val base = state.baseView
        if (view == null || base == null || state.viewCamera == null) {
            message = "The camera is still starting. Tap again in a moment."
        } else {
            val sunAt =
                state.body()?.let {
                    screenPoint(
                        view,
                        Horizontal(
                            wrap360(it.azimuthDeg + view.headingOffsetDeg),
                            it.altitudeDeg,
                        ),
                    )
                }
            val near = sunAt?.takeIf { (it - at).getDistance() < SUN_TOUCH_DP * view.density() }
            val tap = near ?: at
            val point = ScreenPoint(tap.x.toDouble(), tap.y.toDouble())
            val found = identify(unproject(view, point), sqrt(tracker.estimate.varianceDeg2))
            if (found == null) {
                message = "That is at the wrong height. Tap ${targets ?: "a bright object"} itself."
            } else if (taps.isEmpty() || once) {
                message =
                    try {
                        tracker.apply(
                            headingFromDirection(view, point, found.truth.azimuthDeg, tapErrorDeg)
                        )
                        taps = listOf(LensTap(point, found.truth, base))
                        if (once) "Lined up with ${found.name}. Tap again if it is not right."
                        else
                            "Lined up with ${found.name}. Now turn the phone until it is near an " +
                                "edge, and tap again."
                    } catch (_: IllegalArgumentException) {
                        "Too near the zenith. Choose something lower."
                    }
            } else {
                taps = taps + LensTap(point, found.truth, base)
                fit =
                    fitLens(taps, lens.correction) { v, d ->
                        project(v, d).takeIf { it.valid }?.point
                    }
                message = fit?.summary() ?: "That did not work. Tap again, or press Done."
            }
        }
    }
    val currentOnTap by rememberUpdatedState(onTap)

    CameraSky(
        state,
        tracker,
        lens,
        camera = allowed == true,
        detectSun = detectSun,
        fixed = false,
        modifier = modifier,
    ) {
        Canvas(
            Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { currentOnTap(it) } }
        ) {
            val view = state.view ?: return@Canvas
            drawSky(view)
            for (tap in taps) drawCircle(
                Color.White,
                9 * density,
                // The place of the tapped object in the image now.
                screenPoint(view, tap.truth) ?: continue,
                style = Stroke(2 * density),
            )
        }
        Box(Modifier.fillMaxSize().onSky()) {
            RoundButton(
                GlyphKind.CLEAR,
                "Close",
                { onClose(null) },
                Modifier.align(Alignment.TopEnd),
            )
            Note(
                if (once) "Line up with a tap" else "Camera lens",
                when {
                    allowed == false -> "Allow the camera in the Android settings first."
                    targets == null -> "There is no sun, moon, or star to tap now."
                    else ->
                        message
                            ?: if (once) "Tap $targets in the image."
                            else
                                "Tap $targets in the image. Then again near the edges, so the " +
                                    "app learns the lens."
                },
                Modifier.align(Alignment.TopCenter)
                    .padding(top = 2.dp, start = 54.dp, end = 54.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
            )
            if (taps.isNotEmpty()) {
                WideButton(
                    "Done",
                    { onClose(fit?.let { finishLensCheck(it, lens, tracker, tapErrorDeg) }) },
                    Modifier.align(Alignment.BottomCenter),
                )
            }
        }
    }
}

/** The pixels of a dp, from the size of the view: the view has no density of its own. */
private fun View.density(): Float = android.content.res.Resources.getSystem().displayMetrics.density
