package at.stefl.almucantar.shared

import org.junit.Assert.assertEquals
import org.junit.Test

class StripTest {
    @Test
    fun aTouchChangesTheStripOnlySideways() {
        assertEquals(StripTouch.TAP, stripTouch(0f, 0f, 8f))
        assertEquals(StripTouch.TAP, stripTouch(5f, -8f, 8f))
        assertEquals(StripTouch.DRAG, stripTouch(-9f, 3f, 8f))
        assertEquals(StripTouch.DRAG, stripTouch(12f, 10f, 8f))
        // A pull of the dock or a scroll of the page.
        assertEquals(StripTouch.OTHER, stripTouch(2f, -9f, 8f))
        assertEquals(StripTouch.OTHER, stripTouch(9f, 20f, 8f))
    }

    @Test
    fun theScreenReaderMovesByOneStep() {
        // The screen reader moves by one part of the stops and the two ends.
        for (parts in listOf(2, 50, 288, 425, 426, 1439)) {
            assertEquals(parts, stripStops(1f / parts) + 1)
        }
    }
}
