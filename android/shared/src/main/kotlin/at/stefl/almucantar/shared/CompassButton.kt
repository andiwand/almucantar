package at.stefl.almucantar.shared

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.sqrt

/** True while the compass asks for an alignment, with the hysteresis of [CompassTrust]. */
@Composable
fun rememberCompassAsks(tracker: HeadingTracker): Boolean {
    val last = remember { booleanArrayOf(true) }
    last[0] = CompassTrust.asks(last[0], sqrt(tracker.estimate.varianceDeg2))
    return last[0]
}

/**
 * The compass, top right. It is quiet while the app can trust the direction. Else it is yellow, its
 * needle leans, its ring breaks, and it says [error].
 */
@Composable
fun CompassButton(
    asks: Boolean,
    error: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val skin = LocalSkin.current
    if (!asks) {
        Box(
            modifier
                .size(48.dp)
                .clip(CircleShape)
                .clickable(role = Role.Button, onClickLabel = "line up again", onClick = onClick)
                .semantics { contentDescription = "Compass, the direction is good" }
                .padding(2.dp)
                .background(skin.glass, CircleShape)
                .border(1.dp, Color(0x1FFFFFFF), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            CompassIcon(skin.ink, asks = false)
        }
        return
    }
    Row(
        modifier
            .heightIn(min = 44.dp)
            .clip(CircleShape)
            .background(Skin.ask, CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(start = 10.dp, end = 16.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        CompassIcon(Skin.onAsk, asks = true)
        SlotText(
            "Line up · $error",
            15.5.sp,
            20.sp,
            color = Skin.onAsk,
            fontWeight = FontWeight.Bold,
            // With large text on a narrow screen, the text gets smaller.
            smallest = 9.sp,
        )
    }
}

@Composable
private fun CompassIcon(color: Color, asks: Boolean) {
    Canvas(Modifier.size(26.dp)) {
        val u = size.minDimension / 26f
        drawCircle(
            color,
            radius = 11.5f * u,
            style =
                Stroke(
                    2f * u,
                    pathEffect =
                        if (asks) PathEffect.dashPathEffect(floatArrayOf(5f * u, 4f * u)) else null,
                ),
        )
        rotate(if (asks) 38f else 0f) {
            val c = center
            fun half(tip: Float) =
                Path().apply {
                    moveTo(c.x, c.y + tip)
                    lineTo(c.x + 3.6f * u, c.y)
                    lineTo(c.x - 3.6f * u, c.y)
                    close()
                }
            drawPath(half(-8.5f * u), color)
            drawPath(half(8.5f * u), color.copy(alpha = 0.45f))
        }
        if (asks) drawCircle(color, 0.5f * u, Offset(center.x, center.y))
    }
}
