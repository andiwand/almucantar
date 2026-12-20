package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sqrt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AimHoldTest {
    private val fps = 30.0
    private var time = 50.0

    /** One frame with the target at [azimuth] in the orientation frame and a true azimuth 100°. */
    private fun AimHold.frame(
        azimuth: Double?,
        altitude: Double = 30.0,
        trueAzimuth: Double = 100.0,
        center: Horizontal = Horizontal(80.0, 30.0),
        seconds: Double = 1 / fps,
        tapped: Boolean = false,
    ) {
        time += seconds
        step(
            time,
            HoldFrame(
                trueAzimuth,
                30.0,
                center,
                azimuth?.let { Horizontal(it, altitude) },
                tapped,
            ),
        )
    }

    private fun AimHold.run(seconds: Double, azimuth: (Int) -> Double?) =
        repeat((seconds * fps).toInt()) { frame(azimuth(it)) }

    @Test
    fun aStillHoldLocksAfterTheHoldTime() {
        val hold = AimHold()
        hold.run(1.4) { 80.0 }
        assertEquals(HoldPhase.HOLDING, hold.phase)
        hold.run(0.2) { 80.0 }
        assertEquals(HoldPhase.LOCKED, hold.phase)
        assertEquals(20.0, hold.result!!.offsetDeg, 1e-9)
        assertEquals(0.3, hold.result!!.errorDeg, 1e-9)
        val azimuthError = 0.3 / cos(Math.toRadians(30.0))
        assertEquals(azimuthError * azimuthError, hold.result!!.measurement.varianceDeg2, 1e-9)
    }

    @Test
    fun samplesOnBothSidesOfNorthGiveTheMean() {
        val hold = AimHold()
        repeat(60) {
            hold.frame(if (it % 2 == 0) 79.5 else 80.5, trueAzimuth = 80.0)
        }
        val offset = hold.result!!.offsetDeg
        assertTrue("$offset", minOf(offset, 360 - offset) < 0.05)
        assertTrue(offset in 0.0..360.0)
    }

    @Test
    fun aShortLossKeepsTheProgress() {
        val hold = AimHold()
        hold.run(1.0) { 80.0 }
        val before = hold.progress
        hold.run(0.8) { null }
        assertEquals(HoldPhase.LOST, hold.phase)
        assertEquals(before, hold.progress, 1e-9)
        hold.run(0.7) { 80.0 }
        assertEquals(HoldPhase.LOCKED, hold.phase)
    }

    @Test
    fun aLongLossClearsTheHold() {
        val hold = AimHold()
        hold.run(1.2) { 80.0 }
        hold.run(5.0) { null }
        assertEquals(0.0, hold.progress, 0.0)
        assertEquals(HoldPhase.SEARCHING, hold.phase)
        // The new hold has only the new samples.
        hold.run(1.7) { 82.0 }
        assertEquals(18.0, hold.result!!.offsetDeg, 1e-9)
    }

    @Test
    fun aWrongHeightNeverLocks() {
        val hold = AimHold()
        repeat(300) { hold.frame(80.0, altitude = 36.0, center = Horizontal(80.0, 36.0)) }
        assertEquals(HoldPhase.WRONG_HEIGHT, hold.phase)
        assertNull(hold.result)
        assertEquals(0.0, hold.progress, 0.0)
    }

    @Test
    fun oneLongFrameDoesNotLock() {
        val hold = AimHold()
        hold.frame(80.0)
        hold.frame(80.0, seconds = 10.0)
        assertEquals(HoldPhase.HOLDING, hold.phase)
        assertTrue(hold.progress < 0.1)
    }

    @Test
    fun fewFramesDoNotLock() {
        val hold = AimHold()
        // A full ring after 1.5 s of steps of 0.15 s, but only with a few samples.
        repeat(14) { hold.frame(80.0, seconds = 0.15) }
        assertEquals(HoldPhase.HOLDING, hold.phase)
        repeat(6) { hold.frame(80.0, seconds = 0.15) }
        assertEquals(HoldPhase.LOCKED, hold.phase)
    }

    @Test
    fun aLargeScatterDoesNotLockAndDrains() {
        val hold = AimHold()
        // A standard deviation of 3° on the sky, inside the ring of 4°.
        val swing = 3.0 / cos(Math.toRadians(30.0))
        hold.run(1.6) { if (it % 2 == 0) 80 - swing else 80 + swing }
        assertNull(hold.result)
        assertEquals(HoldPhase.MOVING, hold.phase)
        val full = hold.progress
        hold.run(0.5) { 80.0 }
        assertTrue(hold.progress < full)
    }

    @Test
    fun aNoisyHoldHasALargerError() {
        val still = AimHold().apply { run(1.7) { 80.0 } }
        val noisy = AimHold().apply { run(1.7) { if (it % 2 == 0) 79.0 else 81.0 } }
        assertTrue(noisy.result!!.errorDeg > still.result!!.errorDeg)
        assertEquals(
            sqrt(0.09 + noisy.result!!.scatterDeg * noisy.result!!.scatterDeg),
            noisy.result!!.errorDeg,
            1e-9,
        )
    }

    @Test
    fun theDistanceToTheRingIsAnAngleOnTheSky() {
        // 10° of azimuth are 1.7° on the sky at an altitude of 80°.
        val hold = AimHold()
        time += 1
        hold.step(
            time,
            HoldFrame(100.0, 80.0, Horizontal(80.0, 80.0), Horizontal(90.0, 80.0)),
        )
        assertEquals(HoldPhase.HOLDING, hold.phase)
        val low = AimHold()
        low.frame(90.0)
        assertEquals(HoldPhase.SEARCHING, low.phase)
    }

    @Test
    fun withoutADetectionThePhoneMustBeStill() {
        val hold = AimHold(extraErrorDeg = 0.5)
        fun aim(azimuth: Double, frames: Int) =
            repeat(frames) {
                hold.frame(null, center = Horizontal(azimuth, 30.0), tapped = true)
            }
        aim(80.0, 20)
        aim(84.0, 1)
        assertEquals(HoldPhase.MOVING, hold.phase)
        aim(84.0, 120)
        aim(84.0, 60)
        assertNotNull(hold.result)
        assertEquals(16.0, hold.result!!.offsetDeg, 1e-6)
        assertEquals(sqrt(0.49 + 0.25), hold.result!!.errorDeg, 1e-9)
    }

    @Test
    fun aLandmarkHasNoHeight() {
        val hold = AimHold()
        repeat(60) {
            time += 1 / fps
            hold.step(time, HoldFrame(100.0, null, Horizontal(350.0, 12.0), tapped = true))
        }
        assertTrue(abs(hold.result!!.offsetDeg - 110.0) < 1e-9)
    }

    @Test
    fun withoutADetectionAndWithoutATapNothingLocks() {
        val hold = AimHold()
        repeat(300) { hold.frame(null) }
        assertEquals(HoldPhase.SEARCHING, hold.phase)
        assertNull(hold.result)
    }
}
