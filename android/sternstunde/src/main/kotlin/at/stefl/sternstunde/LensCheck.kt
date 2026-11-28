package at.stefl.sternstunde

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.edit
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
 * The lens check (PLAN.md 5.5): after an alignment, the user taps more bright objects in the camera
 * image, best near the edges. The fit finds the heading, the scale of the focal length, and the
 * roll of the camera image that put the drawn objects on the tapped ones. The lens values of the
 * device and the tilt of the orientation sensor give an error that grows toward the edges, and the
 * fit measures it.
 */

/** The error of a tap in the camera image, in degrees. */
private const val TAP_SIGMA_DEG = 0.3

/** The prior of the roll and of the scale: the values of the device are usually good. */
private const val ROLL_PRIOR_DEG = 3.0
private const val SCALE_PRIOR = 0.05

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
 * without a lens correction.
 */
class LensTap(val target: Target, val point: ScreenPoint, val truth: Horizontal, val view: View)

/**
 * The result of a lens check. [headingOnlyDeg] is the error of each tap (in degrees) with the best
 * heading and the old correction; [fittedDeg] is the error with the fit.
 */
class LensFit(
    val headingDeltaDeg: Double,
    val correction: LensCorrection,
    val headingOnlyDeg: List<Double>,
    val fittedDeg: List<Double>,
)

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
    // p = [heading delta in degrees, roll in degrees, ln of the scale]
    fun errors(p: DoubleArray): List<DoubleArray>? = taps.map { tap ->
        val view =
            tap.view
                .copy(headingOffsetDeg = tap.view.headingOffsetDeg + p[0])
                .corrected(LensCorrection(exp(p[2]), p[1]))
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
    val start = doubleArrayOf(0.0, current.rollDeg, ln(current.scale))
    val headingOnly =
        leastSquares(start, booleanArrayOf(true, false, false), ::residuals) ?: return null
    val full = leastSquares(start, booleanArrayOf(true, true, true), ::residuals) ?: return null
    fun tapErrors(p: DoubleArray) = errors(p)!!.map { hypot(it[0], it[1]) }
    return LensFit(
        full[0],
        LensCorrection(exp(full[2]), full[1]),
        tapErrors(headingOnly),
        tapErrors(full),
    )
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

@Composable
fun rememberLensStore(demo: Boolean): LensStore {
    val context = LocalContext.current
    return remember(demo) {
        if (demo) {
            LensStore(LensCorrection()) {}
        } else {
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            LensStore(
                LensCorrection(
                    preferences.getFloat("lens-scale", 1f).toDouble(),
                    preferences.getFloat("lens-roll", 0f).toDouble(),
                )
            ) {
                preferences.edit {
                    putFloat("lens-scale", it.scale.toFloat())
                    putFloat("lens-roll", it.rollDeg.toFloat())
                }
            }
        }
    }
}
