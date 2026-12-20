package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HEADING_FILTER_SIZE
import at.stefl.almucantar.core.HeadingFilter
import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Vector3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** A new lock corrects a wrong one fully (section 7 of the design file). */
class WrongLockTest {
    private fun filter(offset: Double, variance: Double, bias: Vector3 = Vector3()) =
        HeadingFilter(
            offset,
            bias,
            Vector3(),
            List(HEADING_FILTER_SIZE * HEADING_FILTER_SIZE) { if (it == 0) variance else 0.0 },
        )

    /** The Kalman update of the core for a filter with only the offset, without the library. */
    private val tracker =
        HeadingTracker(
            { f, _ -> f },
            { f, m ->
                val gain = f.varianceDeg2 / (f.varianceDeg2 + m.varianceDeg2)
                filter(
                    wrap360(f.offsetDeg + gain * wrap180(m.offsetDeg - f.offsetDeg)),
                    (1 - gain) * f.varianceDeg2,
                )
            },
            { filter(0.0, 180.0 * 180.0) },
        )

    private fun correctsFully(lock: HeadingMeasurement, right: Double) {
        tracker.start(filter(wrap360(right + 30), 0.5 * 0.5, Vector3(9.0, 0.0, 0.0)))
        val before = tracker.snapshot()
        tracker.apply(lock)
        assertEquals(0.0, wrap180(tracker.estimate.offsetDeg - right), 0.5)
        assertTrue(tracker.estimate.varianceDeg2 <= lock.varianceDeg2)
        tracker.restore(before)
        assertEquals(wrap360(right + 30), tracker.estimate.offsetDeg, 1e-9)
        assertEquals(0.25, tracker.estimate.varianceDeg2, 1e-9)
    }

    @Test
    fun aHoldCorrectsAWrongLock() {
        val aim = AimAttempt(AimKind.STAR)
        aim.entry.tap()
        val center = Horizontal(90.0, 30.0)
        val lock =
            (0..90).firstNotNullOf {
                aim.step(true, it / 30.0, Horizontal(80.0, 30.0), center, null)
            }
        correctsFully(lock, 350.0)
    }

    @Test
    fun theRidgeCorrectsAWrongLock() {
        val error = ridgeErrorDeg(20.0)
        correctsFully(HeadingMeasurement(100.0, error * error), 100.0)
    }

    @Test fun aTapCorrectsAWrongLock() = correctsFully(HeadingMeasurement(5.0, 0.25), 5.0)

    @Test
    fun aSmallDifferenceIsANormalUpdate() {
        val f = filter(100.0, 4.0)
        // The limit is 3 times hypot(2, 1.5), which is 7.5.
        assertFalse(f.isWrongFor(HeadingMeasurement(107.4, 2.25)))
        assertTrue(f.isWrongFor(HeadingMeasurement(107.6, 2.25)))
        assertTrue(f.isWrongFor(HeadingMeasurement(92.4, 2.25)))
        // An unknown heading cannot be wrong.
        assertFalse(filter(0.0, 180.0 * 180.0).isWrongFor(HeadingMeasurement(180.0, 0.1)))
    }

    /** The bias of a wrong lock would pull the heading back, so the filter starts again. */
    @Test
    fun aCorrectionForgetsTheBias() {
        val starts = mutableListOf<HeadingFilter>()
        val t =
            HeadingTracker(
                { f, _ -> f },
                { f, _ -> f.also { starts += it } },
                { filter(0.0, 180.0 * 180.0) },
            )
        val learned = Vector3(9.0, 0.0, 0.0)
        t.start(filter(100.0, 0.25, learned))
        t.apply(HeadingMeasurement(100.5, 0.25))
        t.apply(HeadingMeasurement(130.0, 0.25))
        assertEquals(listOf(learned, Vector3()), starts.map { it.biasUt })
    }
}
