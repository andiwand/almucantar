package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AimAttemptTest {
    private val sun = Horizontal(100.0, 20.0)
    private val center = Horizontal(70.0, 20.0)

    /** Good frames with a detected sun for [seconds]. Returns the measurements. */
    private fun frames(
        aim: AimAttempt,
        runs: Boolean,
        seconds: Double = 3.0,
        startS: Double = 0.0,
    ): List<HeadingMeasurement> =
        (0..(seconds * 30).toInt()).mapNotNull {
            aim.step(runs, startS + it / 30.0, sun, center, center)
        }

    @Test
    fun aHoldGivesOneMeasurement() {
        val found = frames(AimAttempt(AimKind.SUN), runs = true, seconds = 10.0)
        assertEquals(1, found.size)
        assertEquals(30.0, found[0].offsetDeg, 1e-9)
    }

    @Test
    fun noSecondHoldRunsBehindALock() {
        assertTrue(aimRuns(AimKind.SUN, locked = false, picking = false))
        val runs = aimRuns(AimKind.SUN, locked = true, picking = false)
        assertFalse(runs)
        // A new accuracy of the place can make a new attempt while the lock is on the screen.
        val second = AimAttempt(AimKind.SUN)
        assertTrue(frames(second, runs, seconds = 10.0).isEmpty())
        assertEquals(0.0, second.progress, 0.0)
        assertEquals(HoldPhase.SEARCHING, second.phase)
    }

    @Test
    fun theHoldStopsBehindTheMapOfTheLandmarks() {
        val aim = AimAttempt(AimKind.LANDMARK)
        aim.entry.tap()
        val target = Horizontal(100.0, 0.0)
        val level = Horizontal(70.0, 2.0)
        for (i in 0..30) assertNull(aim.step(true, i / 30.0, target, level, null))
        val before = aim.progress
        assertTrue(before > 0.5)
        val runs = aimRuns(AimKind.LANDMARK, locked = false, picking = true)
        for (i in 31..300) assertNull(aim.step(runs, i / 30.0, target, level, null))
        assertEquals(before, aim.progress, 0.0)
        // Without the map, the same frames lock.
        assertNotNull(
            (301..400).firstNotNullOfOrNull { aim.step(true, it / 30.0, target, level, null) }
        )
    }

    @Test
    fun aPhoneThatPointsUpIsNotAimedAtALandmark() {
        val aim = AimAttempt(AimKind.LANDMARK)
        aim.entry.tap()
        val up = Horizontal(70.0, 40.0)
        for (i in 0..60) assertNull(aim.step(true, i / 30.0, Horizontal(100.0, 0.0), up, null))
        assertEquals(0.0, aim.progress, 0.0)
    }

    @Test
    fun aLockKeepsItsTarget() {
        val locked = AimChoice(AimKind.LANDMARK, Observer(47.0, 12.0))
        // The place got rough, so the landmark is refused, and the sun is the best target.
        val free = AimChoice(AimKind.SUN)
        assertEquals(locked, aimChoice(locked, free))
        assertEquals(free, aimChoice(null, free))
    }

    @Test
    fun theRidgeHasNoHold() {
        assertFalse(aimRuns(AimKind.RIDGE, locked = false, picking = false))
        assertFalse(aimRuns(null, locked = false, picking = false))
    }
}
