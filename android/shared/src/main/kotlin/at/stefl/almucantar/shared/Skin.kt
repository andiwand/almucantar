package at.stefl.almucantar.shared

import android.Manifest
import android.content.res.Configuration
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.toSize
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LifecycleResumeEffect

/** The colors of the controls of an app. The layout and the rules are the same in all apps. */
data class Skin(
    /** The background of a control that lies on the sky. */
    val glass: Color,
    /** The background of a sheet. */
    val sheet: Color,
    val ink: Color = Color.White,
    val soft: Color = Color(0xD1FFFFFF),
    /** The one main button of a screen. */
    val accent: Color,
    val onAccent: Color,
    /** The font of the titles. */
    val titleFont: FontFamily = FontFamily.Default,
) {
    val line = Color(0x24FFFFFF)
    /** The background of a button on a panel. */
    val raised = Color(0x24FFFFFF)

    companion object {
        /** The yellow of the compass that asks for an alignment, the same in all apps. */
        val ask = Color(0xFFFFC83D)
        val onAsk = Color(0xFF2B1D00)
    }
}

val LocalSkin = staticCompositionLocalOf {
    Skin(
        glass = Color(0xD9111A2B),
        sheet = Color(0xFF151F31),
        accent = Skin.ask,
        onAccent = Skin.onAsk,
    )
}

/** The controls that lie on the sky keep this distance from the border and from the cutouts. */
@Composable
fun Modifier.onSky(): Modifier =
    windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 14.dp, vertical = 10.dp)

private val glassBorder = Color(0x1FFFFFFF)

/** A round button with an icon. A [filled] button is on. */
@Composable
fun RoundButton(
    glyph: GlyphKind,
    description: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    filled: Boolean = false,
    onSky: Boolean = true,
) {
    val skin = LocalSkin.current
    Box(
        modifier
            .size(48.dp)
            .clip(CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { if (filled) selected = true }
            .padding(2.dp)
            .background(
                if (filled) skin.accent else if (onSky) skin.glass else skin.raised,
                CircleShape,
            )
            .border(1.dp, glassBorder, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Glyph(glyph, description, tint = if (filled) skin.onAccent else skin.ink)
    }
}

/**
 * A text in a slot: one line with the height [lineHeight], also while the text is empty, so nothing
 * moves when the text changes. The digits have one width. A text that is too long gets smaller down
 * to [smallest], and then it ends with an ellipsis.
 */
@Composable
fun SlotText(
    text: String,
    fontSize: TextUnit,
    lineHeight: TextUnit,
    modifier: Modifier = Modifier,
    color: Color = LocalSkin.current.ink,
    fontWeight: FontWeight = FontWeight.Normal,
    smallest: TextUnit = fontSize,
) {
    Box(
        modifier.height(with(LocalDensity.current) { lineHeight.toDp() }),
        contentAlignment = Alignment.CenterStart,
    ) {
        BasicText(
            text,
            // The text measures its size only with the width. The slot has the height.
            Modifier.wrapContentHeight(unbounded = true),
            style =
                TextStyle(
                    color = color,
                    fontSize = fontSize,
                    fontWeight = fontWeight,
                    lineHeight = lineHeight,
                    lineHeightStyle =
                        LineHeightStyle(
                            LineHeightStyle.Alignment.Center,
                            LineHeightStyle.Trim.None,
                        ),
                    fontFeatureSettings = "tnum",
                ),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            autoSize =
                if (smallest == fontSize) null
                else TextAutoSize.StepBased(smallest, fontSize, 0.5.sp),
        )
    }
}

/**
 * The way back to now. It keeps its space while the app shows the time now ([visible] is false).
 */
@Composable
fun NowButton(visible: Boolean, onNow: () -> Unit) {
    val skin = LocalSkin.current
    Text(
        "Now",
        if (visible)
            Modifier.clip(CircleShape)
                .background(skin.accent)
                .clickable(role = Role.Button, onClickLabel = "go back to now") { onNow() }
                .padding(horizontal = 16.dp, vertical = 10.dp)
        else
            Modifier.graphicsLayer { alpha = 0f }
                .clearAndSetSemantics {}
                .padding(horizontal = 16.dp, vertical = 10.dp),
        color = skin.onAccent,
        fontSize = 15.sp,
        lineHeight = 20.sp,
        fontWeight = FontWeight.Bold,
        maxLines = 1,
    )
}

/**
 * The controls at the top of a sky view: the place, the compass, and the settings at the border.
 * The [compass] gets the largest width that leaves room for the other two.
 */
@Composable
fun TopBar(
    place: String,
    onPlace: () -> Unit,
    onSettings: () -> Unit,
    compass: (@Composable (Modifier) -> Unit)? = null,
) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // The place always has room for some letters: the text of the compass gets smaller first.
        val room = maxWidth - 48.dp - 108.dp - 16.dp
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Box(Modifier.weight(1f)) { PlacePill(place, onPlace) }
            compass?.invoke(Modifier.widthIn(max = room))
            RoundButton(GlyphKind.GEAR, "Settings", onSettings)
        }
    }
}

/** The name of the place, top left. A tap opens the place sheet. */
@Composable
fun PlacePill(name: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val skin = LocalSkin.current
    Row(
        modifier
            .heightIn(min = 44.dp)
            .clip(CircleShape)
            .background(skin.glass, CircleShape)
            .border(1.dp, glassBorder, CircleShape)
            .clickable(role = Role.Button, onClickLabel = "change the place") {
                onClick()
            }
            .padding(start = 12.dp, end = 16.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Glyph(GlyphKind.PIN, null, tint = skin.ink)
        Text(
            name,
            color = skin.ink,
            fontWeight = FontWeight.SemiBold,
            fontSize = 16.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** A wide button. The [primary] button is the one next step of a screen. */
@Composable
fun WideButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    primary: Boolean = true,
    glyph: GlyphKind? = null,
    enabled: Boolean = true,
) {
    val skin = LocalSkin.current
    val ink = if (primary) skin.onAccent else skin.ink
    Row(
        modifier
            .heightIn(min = 52.dp)
            .graphicsLayer { alpha = if (enabled) 1f else 0.45f }
            .clip(CircleShape)
            .background(if (primary) skin.accent else skin.raised, CircleShape)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (glyph != null) {
            Glyph(glyph, null, tint = ink)
            Spacer(Modifier.size(8.dp))
        }
        Text(
            text,
            color = ink,
            fontSize = 17.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
    }
}

/** The handle that says "this panel moves". */
@Composable
fun GripBar(modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(width = 36.dp, height = 4.dp)
            .background(Color(0x66FFFFFF), CircleShape)
            .clearAndSetSemantics {}
    )
}

/** The size of the window. A size from the configuration can be without the system bars. */
@Composable
fun windowSize(): DpSize =
    with(LocalDensity.current) { LocalWindowInfo.current.containerSize.toSize().toDpSize() }

/** True in landscape with little room, for example with large text: the strips are lower then. */
@Composable
fun isDockCramped(): Boolean {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    return landscape && windowSize().height / LocalDensity.current.fontScale < 340.dp
}

/** The width of a dock in landscape on a screen of the width [screen]: the center stays free. */
fun sideDockWidth(screen: Dp): Dp = (screen / 2 - 90.dp).coerceIn(280.dp, 340.dp)

/**
 * The dock at the bottom of a sky view. A pull up or down on it calls [onExpand]; [expandLabel]
 * gives the same action to the screen reader. The open dock also has [more], which scrolls if there
 * is no room for it, or always in the height [moreHeight]. With a [sideWidth] (landscape), the
 * closed dock has this width, and [more] opens beside the content and not below it.
 */
@Composable
fun Dock(
    modifier: Modifier = Modifier,
    expandLabel: String? = null,
    onExpand: ((Boolean) -> Unit)? = null,
    expanded: Boolean = false,
    sideWidth: Dp? = null,
    moreHeight: Dp? = null,
    more: (@Composable ColumnScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val skin = LocalSkin.current
    val open = expanded && more != null
    val expand by rememberUpdatedState(onExpand)
    val shape = RoundedCornerShape(30.dp)
    Column(
        modifier
            .widthIn(max = sideWidth?.let { if (open) it * 2 else it } ?: 480.dp)
            .fillMaxWidth()
            .clip(shape)
            .background(skin.glass, shape)
            .border(1.dp, glassBorder, shape)
            // A touch on the dock does not reach the sky.
            .pointerInput(Unit) { detectTapGestures {} }
            .pointerInput(Unit) {
                var moved = 0f
                detectVerticalDragGestures(onDragStart = { moved = 0f }) { change, dy ->
                    change.consume()
                    moved += dy
                    if (moved < -24.dp.toPx()) expand?.invoke(true)
                    if (moved > 24.dp.toPx()) expand?.invoke(false)
                }
            }
            .padding(start = 16.dp, end = 16.dp, bottom = if (isDockCramped()) 6.dp else 12.dp)
    ) {
        if (onExpand != null) {
            Box(
                Modifier.align(Alignment.CenterHorizontally)
                    .clip(CircleShape)
                    .clickable { onExpand(!expanded) }
                    .semantics {
                        role = Role.Button
                        onClick(if (expanded) "show less" else expandLabel) {
                            onExpand(!expanded)
                            true
                        }
                    }
                    .padding(horizontal = 40.dp, vertical = 7.dp)
            ) {
                GripBar()
            }
        } else {
            Spacer(Modifier.height(12.dp))
        }
        if (sideWidth == null) {
            content()
            if (open)
                Column(
                    Modifier.weight(1f, fill = false)
                        .then(if (moreHeight != null) Modifier.height(moreHeight) else Modifier)
                        .verticalScroll(rememberScrollState()),
                    content = more,
                )
        } else {
            val inner = sideWidth - 32.dp
            Box(if (open) Modifier.fillMaxWidth() else Modifier) {
                Column(Modifier.width(inner), content = content)
                // The height is the one of the closed dock.
                if (open)
                    Column(
                        Modifier.matchParentSize()
                            .padding(start = inner + 20.dp)
                            .verticalScroll(rememberScrollState()),
                        content = more,
                    )
            }
        }
    }
}

/**
 * A sheet over the lower part of the screen. It is a part of the screen and not a dialog, so the
 * red light of sternstunde also covers it. A tap beside it, a pull down, or "back" closes it.
 */
@Composable
fun Sheet(title: String, onClose: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val skin = LocalSkin.current
    BackHandler(onBack = onClose)
    val rise = remember { Animatable(1f) }
    LaunchedEffect(Unit) { rise.animateTo(0f, tween(220)) }
    var pulled by remember { mutableFloatStateOf(0f) }
    val close by rememberUpdatedState(onClose)
    Box(
        Modifier.fillMaxSize()
            .background(Color.Black.copy(alpha = 0.35f * (1 - rise.value)))
            .pointerInput(Unit) { detectTapGestures { close() } }
    ) {
        Column(
            Modifier.align(Alignment.BottomCenter)
                .windowInsetsPadding(
                    WindowInsets.safeDrawing.only(
                        WindowInsetsSides.Top + WindowInsetsSides.Horizontal
                    )
                )
                .padding(top = 24.dp)
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .graphicsLayer { translationY = rise.value * size.height + pulled }
                .clip(RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp))
                .background(skin.sheet)
                .semantics { paneTitle = title }
                .pointerInput(Unit) { detectTapGestures {} }
        ) {
            Box(
                Modifier.fillMaxWidth()
                    .pointerInput(Unit) {
                        detectVerticalDragGestures(
                            onDragEnd = { if (pulled > 60.dp.toPx()) close() else pulled = 0f }
                        ) { change, dy ->
                            change.consume()
                            pulled = (pulled + dy).coerceAtLeast(0f)
                        }
                    }
                    .clickable(onClickLabel = "close", role = Role.Button) { close() }
                    .padding(vertical = 12.dp),
                contentAlignment = Alignment.Center,
            ) {
                GripBar()
            }
            Column(
                Modifier.verticalScroll(rememberScrollState())
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom))
                    .padding(start = 24.dp, end = 24.dp, bottom = 20.dp),
                content = content,
            )
        }
    }
}

@Composable
fun SheetTitle(text: String, detail: String? = null) {
    val skin = LocalSkin.current
    Text(
        text,
        Modifier.padding(bottom = 4.dp).semantics { heading() },
        color = skin.ink,
        fontSize = 25.sp,
        lineHeight = 30.sp,
        fontWeight =
            if (skin.titleFont == FontFamily.Default) FontWeight.Bold else FontWeight.Medium,
        fontFamily = skin.titleFont,
    )
    if (detail != null) {
        Text(detail, Modifier.padding(top = 4.dp), color = skin.soft, fontSize = 15.sp)
    }
}

/** A row of a sheet that opens something. */
@Composable
fun SheetRow(
    text: String,
    glyph: GlyphKind? = null,
    detail: String? = null,
    trailing: GlyphKind? = GlyphKind.GO,
    onClick: () -> Unit,
) {
    val skin = LocalSkin.current
    Column(Modifier.clickable(role = Role.Button, onClick = onClick)) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            if (glyph != null) Glyph(glyph, null, tint = skin.ink)
            Column(Modifier.weight(1f)) {
                Text(text, color = skin.ink, fontSize = 16.5.sp, fontWeight = FontWeight.Medium)
                if (detail != null) Text(detail, color = skin.soft, fontSize = 14.sp)
            }
            if (trailing != null) Glyph(trailing, null, tint = skin.soft)
        }
        Box(Modifier.fillMaxWidth().height(1.dp).background(skin.line))
    }
}

/** A row of a sheet with a switch. */
@Composable
fun SheetSwitch(
    text: String,
    on: Boolean,
    onChange: (Boolean) -> Unit,
    detail: String? = null,
) {
    val skin = LocalSkin.current
    Row(
        Modifier.fillMaxWidth()
            .toggleable(on, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = 52.dp)
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(text, color = skin.ink, fontSize = 16.5.sp, fontWeight = FontWeight.Medium)
            if (detail != null) Text(detail, color = skin.soft, fontSize = 14.sp)
        }
        Switch(
            checked = on,
            onCheckedChange = null,
            colors =
                SwitchDefaults.colors(
                    checkedTrackColor = skin.accent,
                    checkedThumbColor = skin.onAccent,
                    uncheckedTrackColor = Color.Transparent,
                    uncheckedThumbColor = skin.soft,
                    uncheckedBorderColor = skin.soft,
                ),
        )
    }
}

/** The title of a group of rows. */
@Composable
fun SheetGroup(text: String) {
    Text(
        text,
        Modifier.padding(top = 22.dp, bottom = 4.dp).semantics { heading() },
        color = LocalSkin.current.soft,
        fontSize = 15.sp,
        fontWeight = FontWeight.Bold,
    )
}

/** A short message on the sky. */
@Composable
fun Note(title: String, detail: String?, modifier: Modifier = Modifier) {
    val skin = LocalSkin.current
    Column(
        modifier
            .sizeIn(maxWidth = 420.dp)
            .background(skin.glass, RoundedCornerShape(24.dp))
            .border(1.dp, glassBorder, RoundedCornerShape(24.dp))
            .padding(horizontal = 20.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            title,
            color = skin.ink,
            fontSize = 19.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
        )
        if (detail != null) {
            Text(
                detail,
                Modifier.padding(top = 2.dp),
                color = skin.soft,
                fontSize = 15.sp,
                textAlign = TextAlign.Center,
            )
        }
    }
}

/**
 * Reads [permission] each time the app comes to the front: the user can change it in the settings
 * of Android.
 */
@Composable
fun OnPermissionRead(permission: String, onRead: (Boolean) -> Unit) {
    val context = LocalContext.current
    val read by rememberUpdatedState(onRead)
    LifecycleResumeEffect(permission) {
        read(
            ContextCompat.checkSelfPermission(context, permission) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
        )
        onPauseOrDispose {}
    }
}

/**
 * A request for the location: the precise one, and the user can choose the approximate one. The app
 * asks only when the user taps something that needs it. [onResult] gets true for each of the two.
 * With only the approximate location, a new tap asks for the precise one again; Android stops to
 * show the question after some refusals.
 */
@Composable
fun rememberLocationPermission(onResult: (Boolean) -> Unit): () -> Unit {
    val context = LocalContext.current
    val result by rememberUpdatedState(onResult)
    val launcher =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            result(hasLocationPermission(context))
        }
    return remember(launcher, context) {
        {
            if (hasPreciseLocationPermission(context)) result(true)
            else
                launcher.launch(
                    arrayOf(
                        Manifest.permission.ACCESS_FINE_LOCATION,
                        Manifest.permission.ACCESS_COARSE_LOCATION,
                    )
                )
        }
    }
}

/**
 * A request for [permission]: the app asks only when the user taps something that needs it.
 * [onResult] also runs at once if the permission is there already.
 */
@Composable
fun rememberPermission(permission: String, onResult: (Boolean) -> Unit): () -> Unit {
    val context = LocalContext.current
    val result by rememberUpdatedState(onResult)
    val launcher =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
            result(it)
        }
    return remember(launcher, context) {
        {
            if (
                ContextCompat.checkSelfPermission(context, permission) ==
                    android.content.pm.PackageManager.PERMISSION_GRANTED
            )
                result(true)
            else launcher.launch(permission)
        }
    }
}
