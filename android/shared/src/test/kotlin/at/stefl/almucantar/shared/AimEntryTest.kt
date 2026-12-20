package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AimEntryTest {
    private var time = 10.0
    private val ring = Horizontal(80.0, 30.0)

    private inner class Aim(kind: AimKind, mustLeave: Boolean = false) {
        val entry = AimEntry(kind, mustLeave)
        val hold = AimHold()

        fun run(seconds: Double, detected: Horizontal? = null, altitude: Double = 30.0) =
            repeat((seconds * 30).toInt()) {
                time += 1 / 30.0
                hold.step(time, entry.frame(time, 100.0, altitude, ring, detected))
                entry.after(time, hold.progress)
            }
    }

    @Test
    fun aStarLocksOnlyAfterTheTap() {
        val aim = Aim(AimKind.STAR)
        aim.run(10.0)
        assertNull(aim.hold.result)
        assertTrue(aim.entry.asksForTap)
        aim.entry.tap()
        aim.run(1.0)
        assertFalse(aim.entry.asksForTap)
        aim.run(0.7)
        assertEquals(20.0, aim.hold.result!!.offsetDeg, 1e-9)
        assertEquals(0.7, aim.hold.result!!.errorDeg, 1e-9)
    }

    @Test
    fun aTapAtAWrongHeightEnds() {
        val aim = Aim(AimKind.STAR)
        aim.entry.tap()
        aim.run(1.0, altitude = 40.0)
        assertEquals(HoldPhase.WRONG_HEIGHT, aim.hold.phase)
        aim.run(3.0, altitude = 40.0)
        assertTrue(aim.entry.asksForTap)
        // The correct height alone does not start a hold.
        aim.run(5.0)
        assertNull(aim.hold.result)
        assertEquals(HoldPhase.SEARCHING, aim.hold.phase)
    }

    @Test
    fun anEmptyRingNeedsANewTap() {
        val aim = Aim(AimKind.LANDMARK)
        aim.entry.tap()
        aim.run(1.0)
        aim.run(6.0, altitude = 40.0)
        assertEquals(0.0, aim.hold.progress, 0.0)
        assertTrue(aim.entry.asksForTap)
        aim.run(5.0)
        assertNull(aim.hold.result)
    }

    @Test
    fun theSunNeverAsksForATap() {
        val aim = Aim(AimKind.SUN)
        aim.run(5.0)
        assertFalse(aim.entry.asksForTap)
        assertNull(aim.hold.result)
        aim.run(1.7, ring)
        assertNotNull(aim.hold.result)
    }

    @Test
    fun aFoundMoonNeedsNoTap() {
        val aim = Aim(AimKind.MOON)
        aim.run(0.1)
        assertTrue(aim.entry.asksForTap)
        aim.run(0.5, Horizontal(81.0, 30.0))
        assertFalse(aim.entry.asksForTap)
        aim.run(1.2, Horizontal(81.0, 30.0))
        assertEquals(19.0, aim.hold.result!!.offsetDeg, 1e-9)
        assertEquals(0.3, aim.hold.result!!.errorDeg, 1e-9)
    }

    @Test
    fun aMoonThatTheCameraDoesNotFindTakesTheTap() {
        val aim = Aim(AimKind.MOON)
        // A lamp beside the ring does not stop the tap.
        val lamp = Horizontal(86.0, 27.0)
        aim.run(1.0, lamp)
        assertTrue(aim.entry.asksForTap)
        aim.entry.tap()
        aim.run(1.7, lamp)
        assertEquals(20.0, aim.hold.result!!.offsetDeg, 1e-9)
    }

    @Test
    fun afterAnUndoTheBodyMustLeaveTheRing() {
        for (kind in listOf(AimKind.SUN, AimKind.MOON)) {
            val aim = Aim(kind, mustLeave = true)
            aim.run(5.0, ring)
            // A failed detection for some frames is not a leave.
            aim.run(0.2)
            aim.run(5.0, ring)
            assertNull(aim.hold.result)
            assertTrue(aim.entry.mustLeave)
            aim.run(0.2, Horizontal(86.0, 30.0))
            assertFalse(aim.entry.mustLeave)
            aim.run(1.7, ring)
            assertNotNull(aim.hold.result)
        }
    }

    @Test
    fun aBodyThatIsGoneLeftTheRing() {
        val aim = Aim(AimKind.SUN, mustLeave = true)
        aim.run(0.7)
        aim.run(1.7, ring)
        assertNotNull(aim.hold.result)
    }

    @Test
    fun afterAnUndoAStarNeedsOnlyTheTap() {
        val aim = Aim(AimKind.STAR, mustLeave = true)
        aim.run(5.0)
        assertNull(aim.hold.result)
        aim.entry.tap()
        aim.run(1.7)
        assertNotNull(aim.hold.result)
    }
}
