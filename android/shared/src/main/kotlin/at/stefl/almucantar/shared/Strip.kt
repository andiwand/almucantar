package at.stefl.almucantar.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.isSpecified
import kotlin.math.abs
import kotlin.math.roundToInt

/** A step of a strip for the screen reader and the keyboard, as a part of the whole strip. */
class StripStep(val name: String, val by: Float)

/** What a touch on a strip is, from its way since the finger went down. */
internal enum class StripTouch {
    /** The finger did not move: it is a tap when it goes up. */
    TAP,
    DRAG,
    /** A vertical pull: it belongs to the dock or to the page. */
    OTHER,
}

internal fun stripTouch(dx: Float, dy: Float, slop: Float): StripTouch =
    when {
        abs(dx) <= slop && abs(dy) <= slop -> StripTouch.TAP
        abs(dx) > abs(dy) -> StripTouch.DRAG
        else -> StripTouch.OTHER
    }

/**
 * The number of stops between the ends of a strip, for the screen reader: it moves by one part of
 * them, so this part must be one [step].
 */
internal fun stripStops(step: Float): Int = (1 / step).roundToInt().coerceAtLeast(2) - 1

/**
 * A strip that the user drags sideways or taps, for a time or a date. [value] is from 0 to 1. The
 * screen reader reads [valueText], and moves in [step] or with the actions [steps]. The arrow keys
 * move in [step]. [draw] gets the value and draws the content; the strip draws the handle.
 */
@Composable
fun Strip(
    value: Float,
    onValue: (Float) -> Unit,
    description: String,
    valueText: String,
    step: Float,
    modifier: Modifier = Modifier,
    steps: List<StripStep> = emptyList(),
    /** The y of the lower end of the handle, or null without a handle. */
    handleEnd: Dp? = Dp.Unspecified,
    /** The y of the upper end of the handle. */
    handleTop: Dp = 1.dp,
    /** True when the user starts to drag the strip, and false at the end. */
    onDrag: (Boolean) -> Unit = {},
    draw: DrawScope.(Float) -> Unit,
) {
    val current by rememberUpdatedState(value)
    val change by rememberUpdatedState(onValue)
    val drag by rememberUpdatedState(onDrag)
    var focused by remember { mutableStateOf(false) }
    fun move(by: Float): Boolean {
        change((current + by).coerceIn(0f, 1f))
        return true
    }
    Canvas(
        modifier
            .fillMaxWidth()
            .systemGestureExclusion()
            .semantics {
                contentDescription = description
                stateDescription = valueText
                progressBarRangeInfo = ProgressBarRangeInfo(value, 0f..1f, stripStops(step))
                setProgress {
                    change(it.coerceIn(0f, 1f))
                    true
                }
                customActions = steps.map { CustomAccessibilityAction(it.name) { move(it.by) } }
            }
            .onKeyEvent {
                if (it.type != KeyEventType.KeyDown) false
                else
                    when (it.key) {
                        Key.DirectionLeft -> move(-step)
                        Key.DirectionRight -> move(step)
                        Key.MoveHome -> move(-1f)
                        Key.MoveEnd -> move(1f)
                        else -> false
                    }
            }
            .onFocusChanged { focused = it.isFocused }
            .border(
                2.dp,
                if (focused) Color.White else Color.Transparent,
                RoundedCornerShape(8.dp),
            )
            .focusable()
            .pointerInput(Unit) {
                fun set(at: PointerInputChange) {
                    at.consume()
                    change((at.position.x / size.width).coerceIn(0f, 1f))
                }
                awaitEachGesture {
                    val down = awaitFirstDown()
                    while (true) {
                        val at =
                            awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                        // The dock or the page took the gesture.
                        if (at.isConsumed) break
                        val moved = at.position - down.position
                        when (stripTouch(moved.x, moved.y, viewConfiguration.touchSlop)) {
                            StripTouch.OTHER -> break
                            StripTouch.DRAG -> {
                                drag(true)
                                try {
                                    set(at)
                                    horizontalDrag(down.id) { set(it) }
                                } finally {
                                    drag(false)
                                }
                                break
                            }
                            StripTouch.TAP ->
                                if (!at.pressed) {
                                    set(at)
                                    break
                                }
                        }
                    }
                }
            }
    ) {
        draw(value)
        if (handleEnd != null)
            drawHandle(
                value,
                if (handleEnd.isSpecified) handleEnd.toPx() else size.height,
                top = handleTop.toPx(),
            )
    }
}

/** The handle of a strip: a line with a ball, so the finger does not cover the value. */
fun DrawScope.drawHandle(
    value: Float,
    end: Float = size.height,
    color: Color = Color.White,
    top: Float = 1.dp.toPx(),
) {
    val x = (value * size.width).coerceIn(3.dp.toPx(), size.width - 3.dp.toPx())
    val ball = 7.dp.toPx()
    drawLine(
        color,
        Offset(x, top),
        Offset(x, end - ball),
        3.dp.toPx(),
        StrokeCap.Round,
    )
    drawCircle(color, ball, Offset(x, end - ball))
}

/**
 * A hill: the height of a thing of the sky over a time. [heights] are altitudes in degrees, evenly
 * spaced. The part before [value] is bright. [baseline] is the y of the horizon.
 */
fun DrawScope.drawHill(
    heights: FloatArray,
    topDeg: Float,
    value: Float,
    color: Color,
    rest: Color,
    baseline: Float,
    /** Fills the whole hill with [color], not only the part before the handle. */
    whole: Boolean = false,
) {
    if (heights.size < 2) return
    val path = Path()
    path.moveTo(0f, baseline)
    heights.forEachIndexed { i, h ->
        val x = size.width * i / (heights.size - 1)
        path.lineTo(x, baseline - (h.coerceAtLeast(0f) / topDeg).coerceAtMost(1f) * baseline)
    }
    path.lineTo(size.width, baseline)
    path.close()
    val x = value * size.width
    clipRect(right = if (whole) size.width else x) { drawPath(path, color) }
    if (!whole) clipRect(left = x) { drawPath(path, rest) }
    drawLine(Color(0x80FFFFFF), Offset(0f, baseline), Offset(size.width, baseline), 1.dp.toPx())
}

/** A label below a strip, centered at [x] (0 to 1) but not outside the strip. */
fun DrawScope.drawStripLabel(x: Float, text: String, sizePx: Float, bold: Boolean = false) {
    val paint = labelPaint(sizePx, bold = bold)
    val half = paint.measureText(text) / 2
    drawContext.canvas.nativeCanvas.drawText(
        text,
        (x * size.width).coerceIn(half, (size.width - half).coerceAtLeast(half)),
        size.height - sizePx * 0.25f,
        paint,
    )
}
