package at.stefl.alidade

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedIconButton
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.stefl.almucantar.shared.GlyphKind
import at.stefl.almucantar.shared.RoundButton

// The look of alidade: the dusk of its logo, serif titles like a photo book, and the panels of the
// shared controls. The map cards and the lists take their parts from here.

object Shade {
    /** The page. */
    val paper = Color(0xFF1F1830)
    /** A card on the page. */
    val print = Color(0xFF2E2344)
    val ink = Color(0xFFFFF3E0)
    val inkSoft = Color(0xFFDCD0DE)
    val muted = Color(0xFFBCAFC6)
    val accent = Color(0xFFFFCF9C)
    val onAccent = Color(0xFF2A1B3A)
    /** The lines on the map, which is light. */
    val rose = Color(0xFF8A4A55)
    val apricot = Color(0xFFE8955E)
    val cream = Color(0xFFFFF3D6)
    val night = Color(0xFF1D1426)
    val line = Color(0x24FFF3E0)
    val good = Color(0xFFA6DDB0)
}

val Serif = FontFamily.Serif

@Composable
fun ShotTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme =
            darkColorScheme(
                primary = Shade.accent,
                onPrimary = Shade.onAccent,
                background = Shade.paper,
                surface = Shade.print,
                onSurface = Shade.ink,
                onBackground = Shade.ink,
                outline = Shade.ink.copy(alpha = 0.35f),
                outlineVariant = Shade.line,
            ),
        content = content,
    )
}

@Composable
fun Title(text: String, modifier: Modifier = Modifier, size: Int = 26) {
    Text(
        text,
        modifier,
        fontFamily = Serif,
        fontSize = size.sp,
        lineHeight = (size * 1.18).sp,
        color = Shade.ink,
    )
}

@Composable
fun Muted(text: String, modifier: Modifier = Modifier, small: Boolean = false) {
    Text(
        text,
        modifier,
        color = Shade.muted,
        fontSize = if (small) 13.sp else 15.sp,
        lineHeight = if (small) 18.sp else 21.sp,
    )
}

/** The shape of the cards. */
val CardShape = RoundedCornerShape(24.dp)

/** A card on the page or on the map. */
@Composable
fun Print(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    padding: Dp = 18.dp,
    content: @Composable () -> Unit,
) {
    Box(
        modifier
            .clip(CardShape)
            .background(Shade.print, CardShape)
            .border(1.dp, Shade.line, CardShape)
            .let {
                if (onClick != null) it.clickable(role = Role.Button, onClick = onClick) else it
            }
            .padding(padding)
    ) {
        content()
    }
}

/**
 * A chip of a choice: a lens, a subject in a filter, a number of days. [centered] puts the label in
 * the middle of a chip that is wider than its label.
 */
@Composable
fun Chip(
    text: String,
    active: Boolean,
    modifier: Modifier = Modifier,
    centered: Boolean = false,
    onClick: () -> Unit,
) {
    FilterChip(
        selected = active,
        onClick = onClick,
        label = {
            Text(
                text,
                if (centered) Modifier.fillMaxWidth() else Modifier,
                maxLines = 1,
                softWrap = false,
                textAlign = if (centered) TextAlign.Center else null,
            )
        },
        modifier = modifier,
        colors =
            FilterChipDefaults.filterChipColors(
                containerColor = Color.Transparent,
                labelColor = Shade.ink,
                selectedContainerColor = Shade.accent,
                selectedLabelColor = Shade.onAccent,
            ),
    )
}

/** The chips of a choice in a row that scrolls sideways, as the chips of Android. */
@Composable
fun ChipRow(content: @Composable RowScope.() -> Unit) {
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

/** A small round button with a sign, for a step down or up ("−", "+"). */
@Composable
fun StepButton(sign: String, description: String, onClick: () -> Unit) {
    OutlinedIconButton(
        onClick,
        colors = IconButtonDefaults.outlinedIconButtonColors(contentColor = Shade.ink),
        border = BorderStroke(1.dp, Shade.ink.copy(alpha = 0.35f)),
    ) {
        Text(
            sign,
            fontSize = 20.sp,
            modifier = Modifier.semantics { contentDescription = description },
        )
    }
}

/** A value with a button for a step down and one for a step up. */
@Composable
fun StepRow(
    value: String,
    down: String,
    up: String,
    onDown: () -> Unit,
    onUp: () -> Unit,
    label: String? = null,
) {
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (label != null) Muted(label, Modifier.weight(1f))
        StepButton("−", down, onDown)
        Text(
            value,
            if (label == null) Modifier.weight(1f) else Modifier,
            color = Shade.ink,
            fontSize = 17.sp,
            textAlign = TextAlign.Center,
        )
        StepButton("+", up, onUp)
    }
}

/** The bookmark that keeps a place. */
@Composable
fun KeepButton(kept: Boolean, what: String, onClick: () -> Unit) {
    RoundButton(
        if (kept) GlyphKind.BOOKMARK_FILLED else GlyphKind.BOOKMARK,
        if (kept) "Let this $what go" else "Keep this $what",
        onClick,
        onSky = false,
    )
}

/** The rows of data of a shot or a place, like the EXIF data of a camera. */
@Composable
fun Exif(rows: List<Pair<String, String>>, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth()) {
        for ((k, v) in rows) {
            Row(
                Modifier.fillMaxWidth()
                    .drawBehind {
                        drawLine(
                            Shade.line,
                            Offset(0f, size.height),
                            Offset(size.width, size.height),
                            1.dp.toPx(),
                        )
                    }
                    .padding(vertical = 7.dp),
                verticalAlignment = Alignment.Top,
            ) {
                Text(
                    k,
                    Modifier.weight(0.34f).padding(end = 8.dp),
                    color = Shade.muted,
                    fontSize = 14.sp,
                )
                Text(v, Modifier.weight(0.66f), color = Shade.ink, fontSize = 14.sp)
            }
        }
    }
}

/** A line with a small spinner: the work in progress. */
@Composable
fun Developing(text: String, modifier: Modifier = Modifier) {
    Row(modifier.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        CircularProgressIndicator(Modifier.size(16.dp), color = Shade.accent, strokeWidth = 2.dp)
        Spacer(Modifier.width(10.dp))
        Muted(text)
    }
}

val Section = TextStyle(fontFamily = Serif, fontSize = 21.sp, color = Shade.ink)

@Composable fun Gap(height: Int = 12) = Spacer(Modifier.height(height.dp))

/** The slider of the time of the line of spots. */
@Composable
fun sliderColors() =
    androidx.compose.material3.SliderDefaults.colors(
        thumbColor = Shade.accent,
        activeTrackColor = Shade.accent,
        inactiveTrackColor = Shade.ink.copy(alpha = 0.15f),
        activeTickColor = Color.Transparent,
        inactiveTickColor = Color.Transparent,
    )
