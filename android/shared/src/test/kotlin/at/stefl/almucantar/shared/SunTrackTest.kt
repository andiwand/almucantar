package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SunTrackTest {
    private val sun = Horizontal(180.0, 30.0)
    private var track: SunTrack? = null
    private var time = 100.0

    private fun at(azimuth: Double, altitude: Double = 30.0, radius: Double = 1.0) =
        SunCandidate(Horizontal(azimuth, altitude), radius)

    /** One frame of a camera with 30 frames per second. */
    private fun frame(vararg candidates: SunCandidate, seconds: Double = 1 / 30.0): SunTrack? {
        time += seconds
        track = SunTrack.next(track, candidates.toList(), sun, 10.0, time)
        return track
    }

    private fun start(candidate: SunCandidate) = repeat(15) { frame(candidate) }

    @Test
    fun aRegionShowsOnlyAfterAMoment() {
        assertFalse(frame(at(184.0))!!.shown)
        start(at(184.0))
        assertTrue(track!!.shown)
    }

    @Test
    fun theTrackStaysWhileTheRegionFlickers() {
        start(at(184.0))
        repeat(60) { i ->
            val shown = if (i % 3 == 0) frame(at(184.0)) else frame()
            assertTrue(shown!!.shown)
        }
        assertNotNull(frame(seconds = 0.5))
        assertNull(frame(seconds = 0.5))
    }

    @Test
    fun theTrackDoesNotJumpToAReflectionNearerToTheCalculatedSun() {
        start(at(186.0))
        repeat(30) { frame(at(186.0), at(181.0)) }
        assertEquals(186.0, track!!.direction.azimuthDeg, 1e-6)
        // Also not while the sun is missing for some frames.
        repeat(5) { frame(at(181.0)) }
        assertEquals(186.0, track!!.direction.azimuthDeg, 1e-6)
    }

    @Test
    fun noiseOfThePlaceAndTheSizeIsSmoothed() {
        start(at(184.0))
        var last = track!!
        repeat(60) { i ->
            val sign = if (i % 2 == 0) 1 else -1
            val next = frame(at(184.0 + sign, radius = 2.0 + sign))!!
            assertTrue(angleBetweenDeg(last.direction, next.direction) < 0.5)
            last = next
        }
        assertEquals(184.0, last.direction.azimuthDeg, 0.3)
    }

    @Test
    fun theGlareOfAKnownSunCanGrow() {
        assertNull(frame(at(184.0, radius = 4.0)))
        start(at(184.0))
        assertEquals(time + 1 / 30.0, frame(at(184.0, radius = 4.0))!!.lastSeenS, 1e-9)
    }

    @Test
    fun alignedDoesNotFlapAtTheLimit() {
        // 30° high, an azimuth difference d is an angle of about 0.87 d.
        start(at(180.5))
        assertTrue(track!!.aligned)
        repeat(30) { frame(at(181.4)) } // 1.2°
        assertTrue(track!!.aligned)
        repeat(30) { frame(at(182.0)) } // 1.7°
        assertFalse(track!!.aligned)
        repeat(30) { frame(at(181.4)) }
        assertFalse(track!!.aligned)
    }

    @Test
    fun theAzimuthGoesAcrossNorth() {
        val north = Horizontal(0.0, 30.0)
        var t = SunTrack.next(null, listOf(at(359.5)), north, 10.0, 0.0)
        repeat(30) { t = SunTrack.next(t, listOf(at(0.5)), north, 10.0, (it + 1) / 30.0) }
        assertTrue(angleBetweenDeg(t!!.direction, Horizontal(0.5, 30.0)) < 0.05)
    }
}
