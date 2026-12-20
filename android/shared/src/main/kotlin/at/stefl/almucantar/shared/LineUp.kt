package at.stefl.almucantar.shared

import android.Manifest
import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.HorizonProfile
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.View
import at.stefl.almucantar.core.projectLine
import at.stefl.almucantar.core.sunPosition
import kotlin.math.pow
import kotlin.math.sqrt
import kotlin.math.tan
import kotlinx.coroutines.delay

/** The search for the sun or the moon stays near the ring, so a lamp elsewhere does not disturb. */
private const val NEAR_RING_DEG = 1.5 * AimHold.RING_DEG

/** Without a camera image after this time, the device has no usable camera. */
private const val CAMERA_WAIT_MS = 6000L

/** A fixed state of [LineUp], for the demo modes. */
data class LineUpDemo(
    val kind: AimKind,
    val phase: HoldPhase,
    val progress: Double,
    /** The shown error of the heading, so the drawn sky is beside the real one. */
    val offDeg: Double = 0.0,
)

private class Lock(
    val before: HeadingTracker.Snapshot,
    val title: String,
    val detail: String,
    /** The target of the lock: it stays, also if another one becomes the best. */
    val choice: AimChoice,
)

/**
 * The alignment: the app names a target, the user puts it in the ring and holds still. The app
 * picks the target (see [aimTargets]), and "I can't see it" goes to the next one. The rules are in
 * `design/2026-12-20-implementation.md`.
 *
 * It uses the sky now ([clock]), also if the app shows another time. [stars] gives the bright stars
 * of an app that has them. [drawSky] draws the sky of the app over the camera image, without the
 * name of the star that it gets, because the target has it; it moves to the right place with the
 * lock. [onPlace] gives the app a place, which all targets need: [noPlace] and [placeButton] ask
 * for it. With [sunPath], the result is about the path of the sun and has the minutes, else it is
 * about the sky.
 */
@Composable
fun LineUp(
    tracker: HeadingTracker,
    place: Place,
    profile: HorizonProfile?,
    terrainLines: TerrainLines?,
    lens: LensStore,
    onPlace: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    noPlace: AimText = AimText("Where are you?", "The sky is different in every place"),
    placeButton: String = "Choose your place",
    sunPath: Boolean = false,
    stars: (Double) -> List<NightObject> = { emptyList() },
    clock: () -> Double = { System.currentTimeMillis() / 1000.0 },
    demo: LineUpDemo? = null,
    backdrop: @Composable (View, String?) -> Unit = { _, _ -> },
    drawSky: DrawScope.(View, Double, String?) -> Unit,
) {
    BackHandler(onBack = onClose)
    val state = rememberCameraSky(NEAR_RING_DEG)
    // Null until the user answered the question of the system.
    var allowed by remember { mutableStateOf<Boolean?>(if (demo != null) true else null) }
    val askForCamera = rememberPermission(Manifest.permission.CAMERA) { allowed = it }
    LaunchedEffect(Unit) { if (demo == null) askForCamera() }
    OnPermissionRead(Manifest.permission.CAMERA) {
        // Without an answer yet, the question of the system is on the screen.
        if (demo == null && (it || allowed == true)) allowed = it
    }
    var cameraWorks by remember { mutableStateOf(true) }
    LaunchedEffect(allowed, state.viewCamera == null) {
        if (demo == null && allowed == true && state.viewCamera == null) {
            delay(CAMERA_WAIT_MS)
            cameraWorks = false
        } else {
            cameraWorks = true
        }
    }
    val camera = allowed == true && cameraWorks

    // The sky now, once per second: in that time it turns by 0.004°.
    var now by remember { mutableDoubleStateOf(clock()) }
    LaunchedEffect(Unit) {
        while (demo == null) {
            delay(1000)
            now = clock()
        }
    }
    val sky = remember(now, place, profile) { aimSky(now, place, profile, stars(now)) }
    val kinds = aimTargets(sky, camera)

    var wanted by remember { mutableStateOf(demo?.kind) }
    var picked by remember { mutableStateOf<Observer?>(null) }
    val distanceM = picked?.let { Geo.distanceM(place.observer, it) } ?: 0.0
    var lock by remember(tracker.frameEpoch) { mutableStateOf<Lock?>(null) }
    val choice =
        aimChoice(
            lock?.choice,
            AimChoice(
                wanted?.takeIf { it in kinds || demo != null } ?: kinds.firstOrNull(),
                // A near landmark with a rough place gives no good direction, so the app refuses
                // it.
                picked?.takeIf { landmarkIsFarEnough(distanceM, place.accuracyM) },
            ),
        )
    val kind = choice.kind
    val landmark = choice.landmark
    // The star stays the same during the alignment, also when another one becomes the best.
    var star by remember { mutableStateOf<NightObject?>(null) }
    if (kind == AimKind.STAR && star == null) star = sky.star
    var picking by remember { mutableStateOf(false) }

    val truth: Horizontal? =
        when (kind) {
            AimKind.SUN -> sky.sun
            AimKind.MOON -> sky.moon
            AimKind.STAR -> remember(star, now) { star?.directionAt?.invoke(now) }
            AimKind.LANDMARK ->
                landmark?.let { Horizontal(Geo.bearingDeg(place.observer, it), 0.0) }
            else -> null
        }
    // A new attempt after "Undo" and after a new start of the sensors.
    var attempt by remember { mutableIntStateOf(0) }
    // After an undo, the body in the ring must leave it one time.
    var undone by remember(kind) { mutableStateOf(false) }
    val extraErrorDeg = if (landmark == null) 0.0 else landmarkErrorDeg(distanceM, place.accuracyM)
    val aim =
        remember(kind, landmark, extraErrorDeg, star, attempt, tracker.frameEpoch) {
            AimAttempt(kind, extraErrorDeg, undone)
        }
    var asksForTap by remember(aim) { mutableStateOf(demo == null && aim.entry.asksForTap) }
    var mustLeave by remember(aim) { mutableStateOf(aim.entry.mustLeave) }
    var phase by remember(aim) { mutableStateOf(demo?.phase ?: HoldPhase.SEARCHING) }
    var progress by remember(aim) { mutableDoubleStateOf(demo?.progress ?: 0.0) }
    val what = if (sunPath) "path" else "sky"
    fun speed() = if (sunPath) sunMinutesPerDegree(now, place.observer) else null
    if (demo?.phase == HoldPhase.LOCKED && lock == null) {
        lock =
            Lock(
                tracker.snapshot(),
                "Locked",
                AimText.off(demo.offDeg, what, speed()),
                choice,
            )
    }

    // The line of the ridge: the heading of the moment when the user started, and the drag.
    val ridgeBase = remember(kind, attempt, tracker.frameEpoch) { tracker.shownOffsetDeg }
    var ridgeTurn by remember(kind, attempt, tracker.frameEpoch) { mutableDoubleStateOf(0.0) }

    val haptic = LocalHapticFeedback.current
    fun locked(measurement: HeadingMeasurement) {
        // One lock at a time, so "Undo" always has the heading before the first one.
        if (lock != null) return
        val before = tracker.snapshot()
        val known = sqrt(tracker.estimate.varianceDeg2) < 90
        val off = wrap180(measurement.offsetDeg - tracker.shownOffsetDeg)
        tracker.apply(measurement)
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        lock =
            Lock(
                before,
                "Locked",
                if (known) AimText.off(off, what, speed()) else "The app knows the direction now",
                choice,
            )
    }

    val view = state.view
    val currentTruth by rememberUpdatedState(truth)
    val currentLocked by rememberUpdatedState(::locked)
    LaunchedEffect(aim, lock == null, picking) {
        if (demo != null) return@LaunchedEffect
        while (aimRuns(kind, lock != null, picking)) {
            withFrameNanos {}
            val measurement =
                aim.step(
                    // A tap can open the map or lock the ridge since the last frame.
                    aimRuns(kind, lock != null, picking),
                    SystemClock.elapsedRealtime() / 1000.0,
                    currentTruth ?: continue,
                    state.view?.copy(headingOffsetDeg = 0.0)?.centerDirection(),
                    state.body(),
                )
            asksForTap = aim.entry.asksForTap
            mustLeave = aim.entry.mustLeave
            phase = aim.phase
            progress = aim.progress
            measurement?.let { currentLocked(it) }
        }
    }

    if (picking) {
        // A cancel goes back to the alignment.
        BackHandler { picking = false }
        MapPicker(place.observer) {
            picking = false
            if (it != null) {
                picked = it
                wanted = AimKind.LANDMARK
            }
        }
        return
    }

    fun next() {
        star = null
        val i = kinds.indexOf(kind)
        wanted = if (kinds.isEmpty()) null else kinds[(i + 1) % kinds.size]
        if (kinds.size < 2) attempt++
    }

    CameraSky(
        state,
        tracker,
        lens,
        camera = camera,
        detectSun = kind == AimKind.SUN || kind == AimKind.MOON,
        fixed = demo != null,
        modifier = modifier,
    ) {
        if (view != null) {
            backdrop(view, star?.name)
            val ridge = kind == AimKind.RIDGE && lock == null
            val pxPerDeg = view.camera.fx * Math.toRadians(1.0)
            // A fine drag: the line moves a quarter of the way of the finger. With a heading that
            // is far off, the line follows the finger, so the way is not long.
            val gain = if (sqrt(tracker.estimate.varianceDeg2) > 15) 1.0 else 0.25
            // The focal length changes with each focus. It is not a key of the gesture, because a
            // new key stops the drag.
            val onDrag by rememberUpdatedState { dx: Float -> ridgeTurn -= dx / pxPerDeg * gain }
            val drag =
                if (!ridge) Modifier
                else
                    Modifier.pointerInput(Unit) {
                            detectHorizontalDragGestures { change, dx ->
                                change.consume()
                                onDrag(dx)
                            }
                        }
                        .semantics {
                            customActions =
                                listOf(
                                    CustomAccessibilityAction("Move the line to the left") {
                                        ridgeTurn += 0.5
                                        true
                                    },
                                    CustomAccessibilityAction("Move the line to the right") {
                                        ridgeTurn -= 0.5
                                        true
                                    },
                                )
                        }
            Canvas(Modifier.fillMaxSize().then(drag)) {
                if (ridge) {
                    drawRidge(view.copy(headingOffsetDeg = ridgeBase + ridgeTurn), terrainLines)
                } else {
                    val shown =
                        if (demo != null && lock == null)
                            view.copy(headingOffsetDeg = view.headingOffsetDeg - demo.offDeg)
                        else view
                    drawSky(shown, now, star?.name)
                    if (truth != null) drawTarget(shown, truth, kind, star?.name, lock != null)
                    if (lock == null || kind != AimKind.RIDGE)
                        drawRing(view, if (lock != null) 1.0 else progress, lock != null)
                }
            }
        }

        Box(Modifier.fillMaxSize().onSky()) {
            if (lock == null) {
                RoundButton(
                    GlyphKind.CLEAR,
                    "Close without lining up",
                    onClose,
                    Modifier.align(Alignment.TopEnd),
                )
            }
            val (title, detail) =
                lock?.let { AimText(it.title, it.detail) }
                    ?: message(
                        kind,
                        phase,
                        star?.name,
                        truth,
                        when {
                            picked == null -> LandmarkState.NONE
                            landmark == null -> LandmarkState.TOO_NEAR
                            else -> LandmarkState.CHOSEN
                        },
                        allowed,
                        noPlace.takeIf { !place.isKnown },
                        undone =
                            mustLeave ||
                                undone &&
                                    if (kind == AimKind.RIDGE) ridgeTurn == 0.0
                                    else asksForTap && phase == HoldPhase.SEARCHING,
                    )
            Note(
                title,
                detail,
                Modifier.align(Alignment.TopCenter)
                    .padding(top = 2.dp, start = 54.dp, end = 54.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
            )
            Column(
                Modifier.align(Alignment.BottomCenter).widthIn(max = 420.dp).fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                val done = lock
                when {
                    done != null ->
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            WideButton(
                                "Undo",
                                {
                                    tracker.restore(done.before)
                                    wanted = done.choice.kind
                                    lock = null
                                    undone = true
                                    attempt++
                                },
                                Modifier.weight(1f),
                                primary = false,
                            )
                            WideButton("Done", onClose, Modifier.weight(1f))
                        }
                    !place.isKnown -> WideButton(placeButton, onPlace)
                    else -> {
                        if (kind == AimKind.RIDGE) {
                            WideButton(
                                "Lock it",
                                {
                                    locked(
                                        HeadingMeasurement(
                                            wrap360(ridgeBase + ridgeTurn),
                                            ridgeErrorDeg(place.accuracyM).pow(2),
                                        )
                                    )
                                },
                            )
                        }
                        if (asksForTap && truth != null) {
                            WideButton(
                                "It's in the ring",
                                {
                                    aim.entry.tap()
                                    asksForTap = false
                                },
                            )
                        }
                        if (kind == AimKind.LANDMARK) {
                            WideButton(
                                if (picked == null) "Choose it on the map"
                                else "Choose another one",
                                {
                                    picking = true
                                    // The phone moves with the map, so the hold starts again.
                                    attempt++
                                },
                                primary = landmark == null,
                            )
                        }
                        if (kinds.size > 1) {
                            SkyButton(
                                if (kind == null || truth == null && kind != AimKind.RIDGE)
                                    "Try something else"
                                else AimText.skip(kind, star?.name),
                                ::next,
                            )
                        }
                    }
                }
            }
        }
    }
}

/** A quiet button on the sky. */
@Composable
private fun SkyButton(text: String, onClick: () -> Unit) {
    val skin = LocalSkin.current
    androidx.compose.runtime.CompositionLocalProvider(
        LocalSkin provides skin.copy(accent = skin.glass, onAccent = skin.ink)
    ) {
        WideButton(text, onClick)
    }
}

private enum class LandmarkState {
    NONE,
    /** The error of its direction is too large. */
    TOO_NEAR,
    CHOSEN,
}

/** What the user does now, or why the app waits. */
private fun message(
    kind: AimKind?,
    phase: HoldPhase,
    star: String?,
    truth: Horizontal?,
    landmark: LandmarkState,
    cameraAllowed: Boolean?,
    noPlace: AimText?,
    undone: Boolean,
): AimText {
    if (noPlace != null) return noPlace
    val noCamera =
        "For the sun, allow the camera in the Android settings".takeIf { cameraAllowed == false }
    if (kind == null) return AimText("Nothing to line up with", noCamera)
    if (kind == AimKind.LANDMARK && landmark == LandmarkState.TOO_NEAR)
        return AimText(
            "Pick something farther away",
            "The app does not know your place well enough for this one",
        )
    if (kind == AimKind.LANDMARK && landmark == LandmarkState.NONE)
        return AimText(
            "Pick something you can see",
            noCamera ?: "A tower or a summit, some kilometers away",
        )
    val where =
        if (kind == AimKind.LANDMARK) "The one that you marked on the map"
        else
            truth
                ?.let { "${fistsText(it.altitudeDeg)}, ${compassWord(it.azimuthDeg)}" }
                ?.replaceFirstChar { it.uppercase() }
    val text = AimText.of(kind, phase, star, where, undone)
    return if (kind == AimKind.RIDGE) text.copy(detail = text.detail ?: noCamera) else text
}

/** The minutes of the sun for 1° of azimuth at [unixUtc], or null below the horizon. */
fun sunMinutesPerDegree(unixUtc: Double, observer: Observer): Double? =
    minutesPerDegree(
        sunPosition(unixUtc - 30, observer),
        sunPosition(unixUtc + 30, observer),
        60.0,
    )

private fun ringRadius(view: View): Float =
    (view.camera.fx * tan(Math.toRadians(AimHold.RING_DEG))).toFloat()

/** The ring in the center with the progress of the hold. */
private fun DrawScope.drawRing(view: View, progress: Double, locked: Boolean) {
    val dp = density
    val r = ringRadius(view)
    val c = center
    drawCircle(Color(0x14FFFFFF), r, c)
    drawCircle(Color(0x59000000), r, c, style = Stroke(6 * dp))
    drawCircle(Color.White, r, c, style = Stroke(3 * dp))
    if (progress > 0) {
        drawArc(
            Skin.ask,
            -90f,
            (360 * progress).toFloat(),
            useCenter = false,
            topLeft = c - Offset(r, r),
            size = Size(2 * r, 2 * r),
            style = Stroke(7 * dp, cap = StrokeCap.Round),
        )
    }
    if (locked) {
        val badge = c + Offset(0.71f * (r + 12 * dp), -0.71f * (r + 12 * dp))
        drawCircle(Skin.ask, 14 * dp, badge)
        val w = Stroke(3 * dp).width
        val corner = badge + Offset(-1.5f * dp, 5 * dp)
        drawLine(Skin.onAsk, badge + Offset(-6 * dp, 0.5f * dp), corner, w, StrokeCap.Round)
        drawLine(Skin.onAsk, corner, badge + Offset(6.5f * dp, -5 * dp), w, StrokeCap.Round)
    }
}

/** Where the app thinks the target is: a circle with its name, or an arrow that leads to it. */
private fun DrawScope.drawTarget(
    view: View,
    truth: Horizontal,
    kind: AimKind?,
    star: String?,
    locked: Boolean,
) {
    val dp = density
    val color = if (kind == AimKind.SUN) SkyColors.dayPath else SkyColors.nearest
    val bounds = Rect(0f, 0f, size.width, size.height).deflate(30 * dp)
    val edge = edgeIndicator(view, view.centerDirection(), truth, bounds)
    if (edge != null) {
        if (!locked) drawArrow(edge.first, edge.second, 18 * dp, Color.White)
        return
    }
    val at = screenPoint(view, truth) ?: return
    drawCircle(color, 11 * dp, at, style = Stroke(2.5f * dp))
    val label =
        when (kind) {
            AimKind.STAR -> star
            AimKind.LANDMARK -> "landmark"
            else -> null
        }
    // Outside the ring, also when the target is in its center.
    if (label != null)
        drawUprightText(label, at, upAt(view, truth, at), 34 * dp, labelPaint(14 * dp))
}

private fun DrawScope.drawRidge(view: View, terrain: TerrainLines?) {
    val dp = density
    for (line in terrain?.lines.orEmpty()) {
        val lines = projectLine(view, line)
        drawPolylines(lines, Color(0x66000000), Stroke(7 * dp))
        drawPolylines(lines, Skin.ask, Stroke(3.5f * dp))
    }
}
