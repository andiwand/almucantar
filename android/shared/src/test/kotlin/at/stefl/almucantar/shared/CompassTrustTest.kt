package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HEADING_FILTER_SIZE
import at.stefl.almucantar.core.HeadingEstimate
import at.stefl.almucantar.core.HeadingFilter
import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Vector3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CompassTrustTest {
    @Test
    fun theButtonHasAHysteresis() {
        assertTrue(CompassTrust.asks(true, 180.0))
        assertTrue(CompassTrust.asks(true, 4.0))
        assertFalse(CompassTrust.asks(true, 2.9))
        assertFalse(CompassTrust.asks(false, 4.9))
        assertTrue(CompassTrust.asks(false, 5.1))
    }

    @Test
    fun theErrorIsInMinutesWhereTheyMeanSomething() {
        assertEquals("±47 min", errorText(12.0, 3.89))
        assertEquals("±30°", errorText(30.0, 3.89))
        assertEquals("±12°", errorText(12.0, null))
        assertEquals("no direction yet", errorText(180.0, 4.0))
    }

    @Test
    fun theSpeedOfTheSun() {
        val a = Horizontal(359.9, 20.0)
        assertEquals(4.0, minutesPerDegree(a, Horizontal(0.15, 20.0), 60.0)!!, 1e-9)
        assertNull(minutesPerDegree(a, Horizontal(0.1, -1.0), 60.0))
        assertNull(minutesPerDegree(a, a, 60.0))
    }

    @Test
    fun wordsForTheSky() {
        assertEquals("north", compassWord(359.0))
        assertEquals("southeast", compassWord(140.0))
        assertEquals("two fists up", fistsText(21.0))
        assertEquals("just above the horizon", fistsText(3.0))
    }
}

class HeadingUndoTest {
    private fun filter(offset: Double, variance: Double) =
        HeadingFilter(
            offset,
            Vector3(),
            Vector3(),
            List(HEADING_FILTER_SIZE * HEADING_FILTER_SIZE) { if (it == 0) variance else 1.0 },
        )

    /** A filter with one state, so the test needs no native library. */
    private val tracker =
        HeadingTracker(
            { f, dt -> filter(f.offsetDeg, f.covariance[0] + dt) },
            { _, m -> filter(m.offsetDeg, m.varianceDeg2) },
        )

    @Test
    fun undoPutsTheHeadingBackWithTheTimeSinceThen() {
        tracker.start(filter(100.0, 144.0))
        val before = tracker.snapshot()
        tracker.apply(HeadingMeasurement(111.0, 0.1))
        assertEquals(111.0, tracker.estimate.offsetDeg, 0.0)
        tracker.pass(5.0)
        tracker.restore(before)
        assertEquals(100.0, tracker.estimate.offsetDeg, 0.0)
        assertEquals(149.0, tracker.estimate.varianceDeg2, 1e-9)
    }

    @Test
    fun undoPutsTheViewBackWithoutAGlide() {
        tracker.start(filter(100.0, 144.0))
        val before = tracker.snapshot()
        tracker.apply(HeadingMeasurement(111.0, 0.1))
        // The line of the ridge starts at the shown offset, so it must not be on its way.
        tracker.restore(before)
        assertEquals(100.0, tracker.shownOffsetDeg, 0.0)
    }

    @Test
    fun undoOfTheFirstLockPutsTheViewBack() {
        val shown = tracker.shownOffsetDeg
        val before = tracker.snapshot()
        tracker.start(filter(70.0, 1.0))
        assertEquals(70.0, tracker.shownOffsetDeg, 0.0)
        tracker.restore(before)
        assertEquals(shown, tracker.shownOffsetDeg, 0.0)
        assertEquals(HeadingEstimate().varianceDeg2, tracker.estimate.varianceDeg2, 0.0)
    }

    @Test
    fun undoDoesNothingAfterANewStartOfTheSensors() {
        tracker.start(filter(100.0, 144.0))
        val before = tracker.snapshot()
        tracker.restart()
        tracker.start(filter(7.0, 9.0))
        tracker.restore(before)
        assertEquals(7.0, tracker.estimate.offsetDeg, 0.0)
    }
}
