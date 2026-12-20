package at.stefl.sonnseite

import android.graphics.Paint
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import at.stefl.almucantar.shared.labelPaint

/**
 * The ink on the drawn sky of the day: it is bright, so the labels and the mark are dark. The
 * controls have the dark glass of the shared `Skin`, which is readable on each sky.
 */
object Look {
    val ink = Color(0xFF1F2633)
    /** The halo of [ink], so the labels are readable on the path and on the ground. */
    val inkHalo = Color(255, 255, 255, (0.85f * 255).toInt())
}

private val inkPaints = mutableMapOf<Pair<Float, Boolean>, Paint>()

/**
 * A paint for the labels of the sky view. On a bright sky view the text is dark with a light halo;
 * else it is the white label of the shared code. The paints are kept, because each frame needs
 * them; do not change one.
 */
fun skyLabelPaint(sizePx: Float, bold: Boolean, bright: Boolean): Paint =
    if (!bright) {
        labelPaint(sizePx, bold)
    } else {
        inkPaints.getOrPut(sizePx to bold) {
            Paint(labelPaint(sizePx, bold)).apply {
                color = Look.ink.toArgb()
                setShadowLayer(sizePx / 4, 0f, 0f, Look.inkHalo.toArgb())
            }
        }
    }
