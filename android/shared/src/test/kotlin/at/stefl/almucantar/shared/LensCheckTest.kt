package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Camera
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.ScreenPoint
import at.stefl.almucantar.core.View
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.tan
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LensCheckTest {
    /**
     * A pinhole camera that looks at azimuth 0 and altitude 0, with the roll of the z rotation of
     * the view. Enough to test the fit without the core.
     */
    private fun project(view: View, d: Horizontal): ScreenPoint? {
        val q = view.deviceToEnu
        val roll = 2 * atan2(q.z, q.w)
        val az = Math.toRadians(d.azimuthDeg - view.headingOffsetDeg)
        if (cos(az) <= 0) return null
        val u = view.camera.fx * tan(az)
        val v = -view.camera.fy * tan(Math.toRadians(d.altitudeDeg)) / cos(az)
        return ScreenPoint(
            view.camera.cx + u * cos(roll) - v * sin(roll),
            view.camera.cy + u * sin(roll) + v * cos(roll),
        )
    }

    private val base =
        View(
            headingOffsetDeg = 10.0,
            camera = Camera(1000.0, 2000.0, 1500.0, 1500.0, 500.0, 1000.0),
        )

    private fun taps(truth: View, directions: List<Horizontal>) = directions.map {
        LensTap(project(truth, it)!!, it, base)
    }

    private val spread =
        listOf(
            Horizontal(10.0, 0.0),
            Horizontal(30.0, 20.0),
            Horizontal(-8.0, -25.0),
            Horizontal(25.0, -30.0),
        )

    @Test
    fun theFitFindsTheHeadingTheScaleAndTheRoll() {
        val truth = base.copy(headingOffsetDeg = 11.5).corrected(LensCorrection(1.03, 0.8))
        val fit = fitLens(taps(truth, spread), LensCorrection(), ::project)!!
        assertEquals(11.5, fit.headingOffsetDeg, 0.05)
        assertEquals(1.03, fit.correction.scale, 0.002)
        assertEquals(0.8, fit.correction.rollDeg, 0.05)
        assertTrue(rms(fit.headingOnlyDeg) > 0.3)
        assertTrue(rms(fit.fittedDeg) < 0.02)
    }

    @Test
    fun theSpreadIsThePartOfTheDiagonal() {
        val fit = fitLens(taps(base, spread), LensCorrection(), ::project)!!
        val near = taps(base, spread).map { LensTap(ScreenPoint(500.0, 1000.0), it.truth, base) }
        assertTrue(fit.spread > 0.4)
        assertEquals(0.0, fitLens(near, LensCorrection(), ::project)!!.spread, 1e-12)
    }

    @Test
    fun aGoodLensGivesNoCorrection() {
        val truth = base.copy(headingOffsetDeg = 8.0)
        val fit = fitLens(taps(truth, spread), LensCorrection(), ::project)!!
        assertEquals(8.0, fit.headingOffsetDeg, 1e-6)
        assertEquals(1.0, fit.correction.scale, 1e-6)
        assertEquals(0.0, fit.correction.rollDeg, 1e-6)
    }

    @Test
    fun theHeadingOfTheViewBeforeTheAlignmentDoesNotMatter() {
        // The first tap aligns the heading, so its view has the old heading offset.
        val truth = base.copy(headingOffsetDeg = 30.0)
        val taps =
            taps(truth, spread).mapIndexed { i, tap ->
                val offset = if (i == 0) 10.0 else 29.5
                LensTap(tap.point, tap.truth, base.copy(headingOffsetDeg = offset))
            }
        val fit = fitLens(taps, LensCorrection(), ::project)!!
        assertEquals(30.0, fit.headingOffsetDeg, 1e-6)
        assertTrue(rms(fit.fittedDeg) < 1e-6)
    }

    @Test
    fun oneTapIsNoLensCheck() {
        assertNull(fitLens(taps(base, spread.take(1)), LensCorrection(), ::project))
    }

    @Test
    fun theCorrectionScalesAndRollsTheView() {
        val c = base.corrected(LensCorrection(1.1, 90.0))
        assertEquals(1650.0, c.camera.fx, 1e-9)
        // A point right of the center moves below it with a roll of 90°.
        val p = project(c, Horizontal(10.0 + 10.0, 0.0))!!
        assertEquals(500.0, p.x, 1e-6)
        assertTrue(p.y > 1000.0)
    }
}
