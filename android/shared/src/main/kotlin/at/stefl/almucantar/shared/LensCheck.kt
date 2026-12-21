package at.stefl.almucantar.shared

import android.content.Context
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Quaternion
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.View
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The lens check: after an alignment, the user taps more objects in the camera image, best near the
 * edges. In sternstunde these are other bright objects; in sonnseite it is the same sun or moon at
 * other places in the image. The fit finds the heading, the scale of the focal length, and the roll
 * of the camera image that put the drawn objects on the tapped ones. The lens values of the device
 * and the tilt of the orientation sensor give an error that grows toward the edges, and the fit
 * measures it.
 */

/** The error of a tap in the camera image, in degrees. */
private const val TAP_SIGMA_DEG = 0.3

/** The prior of the roll and of the scale: the values of the device are usually good. */
private const val ROLL_PRIOR_DEG = 3.0
private const val SCALE_PRIOR = 0.05

/** The largest correction that the lens check keeps: more is a tap on a wrong object. */
private const val MAX_SCALE_CHANGE = 0.1
private const val MAX_ROLL_DEG = 5.0

/** The largest error after the fit that the lens check keeps: the taps must agree. */
private const val MAX_FIT_ERROR_DEG = 1.0

/**
 * The smallest distance of the two farthest taps, as a part of the diagonal of the image. Taps near
 * one place cannot tell the scale and the roll from the error of a tap.
 */
private const val MIN_SPREAD = 0.4

/** The correction of the camera model: a scale of the focal length and a roll of the image. */
data class LensCorrection(val scale: Double = 1.0, val rollDeg: Double = 0.0) {
    val isIdentity
        get() = scale == 1.0 && rollDeg == 0.0
}

/**
 * The view with the correction: the focal lengths scale, and the device turns about its z axis (the
 * axis of the back camera), so the image rolls about its center.
 */
fun View.corrected(c: LensCorrection): View =
    if (c.isIdentity) this
    else
        copy(
            deviceToEnu = deviceToEnu * zRotation(c.rollDeg),
            camera = camera.copy(fx = camera.fx * c.scale, fy = camera.fy * c.scale),
        )

private fun zRotation(deg: Double): Quaternion {
    val half = Math.toRadians(deg) / 2
    return Quaternion(cos(half), 0.0, 0.0, sin(half))
}

private operator fun Quaternion.times(o: Quaternion) =
    Quaternion(
        w * o.w - x * o.x - y * o.y - z * o.z,
        w * o.x + x * o.w + y * o.z - z * o.y,
        w * o.y - x * o.z + y * o.w + z * o.x,
        w * o.z + x * o.y - y * o.x + z * o.w,
    )

/**
 * A tap of the lens check: the point, the true direction of the object, and the view of the tap
 * without a lens correction. The fit ignores the heading offset of the view: the heading changes
 * during the check (the first tap aligns it), but the true heading is the same for all taps.
 */
class LensTap(val point: ScreenPoint, val truth: Horizontal, val view: View)

/**
 * The result of a lens check. [headingOffsetDeg] is the fitted heading offset. [spread] is the
 * distance of the two farthest taps, as a part of the diagonal of the image. [headingOnlyDeg] is
 * the error of each tap (in degrees) with the best heading and the old correction; [fittedDeg] is
 * the error with the fit.
 */
class LensFit(
    val headingOffsetDeg: Double,
    val spread: Double,
    val correction: LensCorrection,
    val headingOnlyDeg: List<Double>,
    val fittedDeg: List<Double>,
) {
    /** The fit as a sentence, after the number of taps. */
    fun summary(): String =
        ("%d taps: %.2f° off with the heading alone, %.2f° with the lens fit " +
                "(focal length %+.1f %%, roll %+.2f°).")
            .format(
                headingOnlyDeg.size,
                rms(headingOnlyDeg),
                rms(fittedDeg),
                (correction.scale - 1) * 100,
                correction.rollDeg,
            )
}

/** The root mean square of a list. */
fun rms(values: List<Double>): Double = sqrt(values.sumOf { it * it } / values.size)

/**
 * Fits the heading, the scale, and the roll to the taps, with [project] (the projection of the
 * core). Returns null for fewer than two taps, or if an object leaves the image in the fit.
 */
fun fitLens(
    taps: List<LensTap>,
    current: LensCorrection,
    project: (View, Horizontal) -> ScreenPoint?,
): LensFit? {
    if (taps.size < 2) return null
    // p = [heading offset in degrees, roll in degrees, ln of the scale]
    fun errors(p: DoubleArray): List<DoubleArray>? = taps.map { tap ->
        val view = tap.view.copy(headingOffsetDeg = p[0]).corrected(LensCorrection(exp(p[2]), p[1]))
        val at = project(view, tap.truth) ?: return null
        // Pixels to degrees at the center: good enough for an error.
        val perDeg = Math.toRadians(1.0) * tap.view.camera.fx
        doubleArrayOf((at.x - tap.point.x) / perDeg, (at.y - tap.point.y) / perDeg)
    }
    fun residuals(p: DoubleArray): DoubleArray? {
        val e = errors(p) ?: return null
        return (e.flatMap { it.asList() } +
                listOf(
                    p[1] / ROLL_PRIOR_DEG * TAP_SIGMA_DEG,
                    p[2] / SCALE_PRIOR * TAP_SIGMA_DEG,
                ))
            .toDoubleArray()
    }
    // The last tap has the heading of the alignment.
    val start = doubleArrayOf(taps.last().view.headingOffsetDeg, current.rollDeg, ln(current.scale))
    val headingOnly =
        leastSquares(start, booleanArrayOf(true, false, false), ::residuals) ?: return null
    val full = leastSquares(start, booleanArrayOf(true, true, true), ::residuals) ?: return null
    fun tapErrors(p: DoubleArray) = errors(p)!!.map { hypot(it[0], it[1]) }
    val camera = taps.last().view.camera
    val spread =
        taps.maxOf { a ->
            taps.maxOf { b -> hypot(a.point.x - b.point.x, a.point.y - b.point.y) }
        } / hypot(camera.width, camera.height)
    return LensFit(
        full[0],
        spread,
        LensCorrection(exp(full[2]), full[1]),
        tapErrors(headingOnly),
        tapErrors(full),
    )
}

/**
 * Keeps the lens fit and its heading, if the fit is sensible. [tapSigmaDeg] is the error of one tap
 * for the heading. Returns the message for the user.
 */
fun finishLensCheck(
    fit: LensFit,
    lens: LensStore,
    tracker: HeadingTracker,
    tapSigmaDeg: Double,
): String {
    val c = fit.correction
    val fitted = rms(fit.fittedDeg)
    if (abs(c.scale - 1) > MAX_SCALE_CHANGE || abs(c.rollDeg) > MAX_ROLL_DEG)
        return "The lens check gives no sensible values; maybe a tap was on a wrong object. " +
            "Nothing changed."
    if (fitted > MAX_FIT_ERROR_DEG)
        return ("The taps do not agree (%.1f° off after the fit); maybe a tap was on a wrong " +
                "object. Nothing changed.")
            .format(fitted)
    if (fit.spread < MIN_SPREAD)
        return "The taps are too near each other. Tap also near the edges and the corners of " +
            "the image. Nothing changed."
    if (fitted >= rms(fit.headingOnlyDeg))
        return "The lens fit is not better than the heading alone. Nothing changed."
    lens.set(c)
    tracker.apply(
        HeadingMeasurement(fit.headingOffsetDeg, tapSigmaDeg * tapSigmaDeg / fit.fittedDeg.size)
    )
    return "Lens correction kept: focal length %+.1f %%, roll %+.2f° (%.2f° off, before %.2f°)."
        .format((c.scale - 1) * 100, c.rollDeg, fitted, rms(fit.headingOnlyDeg))
}

/**
 * Gauss-Newton with a numeric Jacobian: the parameters of [start] that [free] marks minimize the
 * sum of the squares of [residuals]. Returns null if the residuals fail.
 */
internal fun leastSquares(
    start: DoubleArray,
    free: BooleanArray,
    residuals: (DoubleArray) -> DoubleArray?,
    iterations: Int = 20,
): DoubleArray? {
    val p = start.copyOf()
    val index = start.indices.filter { free[it] }
    val n = index.size
    repeat(iterations) {
        val r = residuals(p) ?: return null
        val jacobian = index.map { k ->
            val h = 1e-5
            val q = p.copyOf().also { it[k] += h }
            val rq = residuals(q) ?: return null
            DoubleArray(r.size) { (rq[it] - r[it]) / h }
        }
        // The normal equations (J^T J) d = -J^T r.
        val a = Array(n) { i -> DoubleArray(n) { j -> dot(jacobian[i], jacobian[j]) } }
        val b = DoubleArray(n) { -dot(jacobian[it], r) }
        val d = solve(a, b) ?: return null
        index.forEachIndexed { i, k -> p[k] += d[i] }
        if (d.all { abs(it) < 1e-9 }) return p
    }
    return p
}

private fun dot(a: DoubleArray, b: DoubleArray): Double {
    var s = 0.0
    for (i in a.indices) s += a[i] * b[i]
    return s
}

/** Solves a x = b with Gaussian elimination; null if a is singular. */
private fun solve(a: Array<DoubleArray>, b: DoubleArray): DoubleArray? {
    val n = b.size
    val m = Array(n) { i -> a[i].copyOf() }
    val x = b.copyOf()
    for (c in 0 until n) {
        val pivot = (c until n).maxBy { abs(m[it][c]) }
        if (abs(m[pivot][c]) < 1e-12) return null
        m[c] = m[pivot].also { m[pivot] = m[c] }
        x[c] = x[pivot].also { x[pivot] = x[c] }
        for (r in c + 1 until n) {
            val f = m[r][c] / m[c][c]
            for (k in c until n) m[r][k] -= f * m[c][k]
            x[r] -= f * x[c]
        }
    }
    for (c in n - 1 downTo 0) {
        var s = x[c]
        for (k in c + 1 until n) s -= m[c][k] * x[k]
        x[c] = s / m[c][c]
    }
    return x
}

/** The stored lens correction of the device. A change is stored at once. */
class LensStore(initial: LensCorrection, private val save: (LensCorrection) -> Unit) {
    var correction by mutableStateOf(initial)
        private set

    fun set(c: LensCorrection) {
        correction = c
        save(c)
    }
}

/**
 * The lens correction in the shared preferences [preferences] of the app. The demo mode has none
 * and stores nothing.
 */
@Composable
fun rememberLensStore(preferences: String, demo: Boolean): LensStore {
    val context = LocalContext.current
    return remember(preferences, demo) {
        if (demo) {
            LensStore(LensCorrection()) {}
        } else {
            val stored = context.getSharedPreferences(preferences, Context.MODE_PRIVATE)
            LensStore(
                LensCorrection(
                    stored.getFloat("lens-scale", 1f).toDouble(),
                    stored.getFloat("lens-roll", 0f).toDouble(),
                )
            ) {
                stored.edit {
                    putFloat("lens-scale", it.scale.toFloat())
                    putFloat("lens-roll", it.rollDeg.toFloat())
                }
            }
        }
    }
}

/** A row of the settings: the kept lens correction and "Reset". Nothing without a correction. */
@Composable
fun LensCorrectionRow(lens: LensStore) {
    val c = lens.correction
    if (c.isIdentity) return
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            "Lens correction: focal length %+.1f %%, roll %+.2f°"
                .format((c.scale - 1) * 100, c.rollDeg),
            Modifier.weight(1f),
            // Without a color, the text is black: the sheet is no Surface of Material.
            color = LocalSkin.current.soft,
            fontSize = 14.sp,
        )
        TextButton(onClick = { lens.set(LensCorrection()) }) { Text("Reset") }
    }
}
