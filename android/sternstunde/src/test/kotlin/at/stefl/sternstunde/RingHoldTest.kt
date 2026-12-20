package at.stefl.sternstunde

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RingHoldTest {
    private val a = Target.Star(0)
    private val b = Target.Star(1)
    private val hold = RingHold()

    /** Updates each 50 ms from [from] to [to]. */
    private fun run(
        from: Double,
        to: Double,
        picked: Target?,
        open: Boolean = false,
        otherTime: Boolean = false,
        dragging: Boolean = false,
    ) {
        var i = 0
        while (from + i * 0.05 <= to + 1e-9) {
            hold.update(from + i * 0.05, picked, open, otherTime, dragging)
            i++
        }
    }

    @Test
    fun theFirstNameComesAtOnce() {
        hold.update(0.0, a, open = false, otherTime = false, dragging = false)
        assertEquals(a, hold.shown)
        assertFalse(hold.following)
    }

    @Test
    fun anotherThingMustBeBetterForAQuarterOfASecond() {
        run(0.0, 1.0, a)
        run(1.05, 1.25, b)
        assertEquals(a, hold.shown)
        // The first one is back for a moment, so the time starts again.
        run(1.3, 1.3, a)
        run(1.35, 1.55, b)
        assertEquals(a, hold.shown)
        run(1.6, 1.65, b)
        assertEquals(b, hold.shown)
    }

    @Test
    fun theNameGoesAwayWhenTheRingIsEmptyForAWhile() {
        run(0.0, 1.0, a)
        run(1.05, 1.6, null)
        assertEquals(a, hold.shown)
        run(1.65, 1.7, null)
        assertNull(hold.shown)
    }

    @Test
    fun theOpenDockStaysWithItsThing() {
        run(0.0, 1.0, a)
        run(1.05, 3.0, b, open = true)
        assertEquals(a, hold.shown)
        assertTrue(hold.following)
        run(3.05, 5.0, null, open = true)
        assertEquals(a, hold.shown)
        // The dock is closed and the time is now: the ring is free again.
        run(5.05, 5.4, b)
        assertEquals(b, hold.shown)
        assertFalse(hold.following)
    }

    @Test
    fun anotherTimeStaysWithTheThingThatWasThereBefore() {
        run(0.0, 1.0, a)
        // The first change of the time moves the sky, so another thing is in the ring at once.
        run(1.05, 2.0, b, otherTime = true, dragging = true)
        run(2.05, 9.0, b, otherTime = true)
        assertEquals(a, hold.shown)
        assertTrue(hold.following)
        // Back to now.
        run(9.05, 9.4, b)
        assertEquals(b, hold.shown)
    }

    @Test
    fun theCrossFreesTheRingUntilTheNextChangeOfTheTime() {
        run(0.0, 1.0, a)
        run(1.05, 2.0, a, otherTime = true, dragging = true)
        run(2.05, 4.0, b, otherTime = true)
        assertEquals(a, hold.shown)
        hold.release()
        assertNull(hold.shown)
        run(4.05, 4.05, b, otherTime = true)
        assertEquals(b, hold.shown)
        assertFalse(hold.following)
        run(4.1, 4.5, a, otherTime = true)
        assertEquals(a, hold.shown)
        // The next drag follows the thing that is in the ring then.
        run(4.55, 5.0, b, otherTime = true, dragging = true)
        run(5.05, 9.0, b, otherTime = true)
        assertEquals(a, hold.shown)
        assertTrue(hold.following)
    }

    @Test
    fun aDragTakesNoNewThing() {
        // The ring was empty when the time changed, so there is nothing to follow.
        run(0.0, 1.0, null)
        run(1.05, 2.0, a, otherTime = true, dragging = true)
        assertNull(hold.shown)
        run(2.05, 2.75, a, otherTime = true)
        assertNull(hold.shown)
        run(2.8, 2.85, a, otherTime = true)
        assertEquals(a, hold.shown)
        assertFalse(hold.following)
    }
}
