package at.stefl.almucantar.shared

import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntSize
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.ScreenRotation
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.cameraFromFov
import at.stefl.almucantar.core.unproject

/** The largest distance of a body from the center, for the search in the camera image. */
internal const val SEARCH_DEG = 40.0

private const val FOV_PORTRAIT_DEG = 60.0
private const val FOV_LANDSCAPE_DEG = 90.0

/** The direction of the center of the screen. */
fun View.centerDirection(): Horizontal =
    unproject(this, ScreenPoint(camera.width / 2, camera.height / 2))

/** What the screens over the camera share: the views and the sun in the image. */
internal class CameraSkyState(private val searchDeg: Double = SEARCH_DEG) {
    var size by mutableStateOf(IntSize.Zero)
    var viewCamera by mutableStateOf<ViewCamera?>(null)
    /** The view without the lens correction, for the lens check. */
    var baseView by mutableStateOf<View?>(null)
    var view by mutableStateOf<View?>(null)
    private var track by mutableStateOf<SunTrack?>(null)

    /** The sun or the moon in the image now, in the orientation frame, or null. */
    fun body(): Horizontal? =
        track
            ?.takeIf { it.shown && SystemClock.elapsedRealtime() / 1000.0 - it.lastSeenS < 0.3 }
            ?.direction

    /**
     * The regions of a camera frame. The heading can be wrong by any angle here, so the track
     * starts at the region nearest to the center and not at the calculated sun.
     */
    fun onBlobs(blobs: List<ViewBlob>) {
        val frameView = view?.takeIf { viewCamera != null }?.copy(headingOffsetDeg = 0.0)
        val timeS = SystemClock.elapsedRealtime() / 1000.0
        if (frameView == null || blobs.isEmpty()) {
            track = track?.takeIf { timeS - it.lastSeenS <= SunTrack.LOST_AFTER_S }
            return
        }
        val candidates = blobs.map { blob ->
            val (x, y) = blob.center.x.toDouble() to blob.center.y.toDouble()
            val direction = unproject(frameView, ScreenPoint(x, y))
            val edge = unproject(frameView, ScreenPoint(x + blob.radius, y))
            SunCandidate(direction, angleBetweenDeg(direction, edge))
        }
        track = SunTrack.next(track, candidates, frameView.centerDirection(), searchDeg, timeS)
    }

    fun reset() {
        track = null
    }
}

/**
 * The camera image over the whole screen with the view of the phone in [state]. Without the
 * [camera], it is a dark sky. A [fixed] view (a demo mode) has no sensors and no camera.
 */
@Composable
internal fun CameraSky(
    state: CameraSkyState,
    tracker: HeadingTracker,
    lens: LensStore,
    camera: Boolean,
    detectSun: Boolean,
    fixed: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    val displayRotation = rememberDisplayRotation()
    val size = state.size
    val q = tracker.deviceToFrame
    val base =
        if (q == null || size.width == 0) null
        else {
            val fov = if (size.width < size.height) FOV_PORTRAIT_DEG else FOV_LANDSCAPE_DEG
            View(
                deviceToEnu = q,
                screenRotation =
                    if (fixed) ScreenRotation.ROTATION_0
                    else ScreenRotation.entries[displayRotation],
                headingOffsetDeg = tracker.shownOffsetDeg,
                camera =
                    state.viewCamera?.camera?.takeIf { camera }
                        ?: cameraFromFov(size.width.toDouble(), size.height.toDouble(), fov),
            )
        }
    state.baseView = base
    state.view = if (camera && state.viewCamera != null) base?.corrected(lens.correction) else base
    LaunchedEffect(tracker.frameEpoch) { state.reset() }
    val onBlobs by rememberUpdatedState<(List<ViewBlob>) -> Unit> { state.onBlobs(it) }
    Box(modifier.fillMaxSize().background(SkyColors.sky).onSizeChanged { state.size = it }) {
        if (camera && !fixed) {
            CameraPreview(
                Modifier.fillMaxSize(),
                displayRotation,
                detectSun = detectSun,
                onBlobs = { onBlobs(it) },
                // The red light of sternstunde must also tint the image.
                tintable = true,
            ) {
                state.viewCamera = it
            }
        }
        content()
    }
}

@Composable
internal fun rememberCameraSky(searchDeg: Double = SEARCH_DEG): CameraSkyState = remember {
    CameraSkyState(searchDeg)
}
