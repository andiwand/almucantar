package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AimTargetTest {
    private fun star(name: String, mag: Double, azimuth: Double, altitude: Double) =
        Horizontal(azimuth, altitude).let { d -> NightObject(name, mag, d) { d } }

    private fun sky(
        sun: Double,
        moon: Double = -10.0,
        fraction: Double = 0.5,
        star: NightObject? = null,
        ridge: Boolean = false,
        known: Boolean = true,
    ) = AimSky(Horizontal(180.0, sun), Horizontal(90.0, moon), fraction, star, ridge, known)

    @Test
    fun theSunComesFirst() {
        assertEquals(
            listOf(AimKind.SUN, AimKind.MOON, AimKind.RIDGE, AimKind.LANDMARK),
            aimTargets(sky(30.0, moon = 20.0, ridge = true), camera = true),
        )
    }

    @Test
    fun aHighOrALowBodyIsNotOffered() {
        assertEquals(listOf(AimKind.LANDMARK), aimTargets(sky(1.0, moon = 4.0), true))
        assertEquals(listOf(AimKind.LANDMARK), aimTargets(sky(76.0, moon = 80.0), true))
        assertEquals(listOf(AimKind.LANDMARK), aimTargets(sky(-9.0, 30.0, fraction = 0.05), true))
    }

    @Test
    fun theStarNeedsADarkSky() {
        val sirius = star("Sirius", -1.4, 150.0, 20.0)
        assertFalse(AimKind.STAR in aimTargets(sky(-3.0, star = sirius), true))
        assertTrue(AimKind.STAR in aimTargets(sky(-8.0, star = sirius), true))
    }

    @Test
    fun withoutTheCameraTheRidgeAndTheLandmarkWork() {
        assertEquals(
            listOf(AimKind.RIDGE, AimKind.LANDMARK),
            aimTargets(sky(30.0, ridge = true), camera = false),
        )
    }

    @Test
    fun anUnknownPlaceHasNoTarget() {
        assertTrue(aimTargets(sky(30.0, known = false), true).isEmpty())
    }

    @Test
    fun theBrightestStarWithoutANeighborWins() {
        val low = star("Sirius", -1.4, 150.0, 10.0)
        val pollux = star("Pollux", 1.1, 90.0, 40.0)
        val castor = star("Castor", 1.6, 90.0, 44.0)
        val rigel = star("Rigel", 1.3, 160.0, 30.0)
        assertEquals(rigel, pickNightObject(listOf(low, pollux, castor, rigel)))
        assertNull(pickNightObject(listOf(low, pollux, castor)))
    }

    @Test
    fun aFlatHorizonIsNoRidge() {
        assertFalse(hasRidge(doubleArrayOf(1.0, 2.5, Double.NaN)))
        assertTrue(hasRidge(doubleArrayOf(1.0, 3.0, Double.NaN)))
        assertFalse(hasRidge(doubleArrayOf(Double.NaN)))
    }

    @Test
    fun aThingThatTheEyeCannotFindIsNoTarget() {
        assertNull(pickNightObject(listOf(star("Uranus", 5.6, 90.0, 40.0))))
    }

    @Test
    fun theRidgeNeedsAGoodPlace() {
        assertEquals(1.0, ridgeErrorDeg(0.0), 1e-9)
        assertEquals(Math.hypot(1.0, Math.toDegrees(Math.atan(0.05))), ridgeErrorDeg(null), 1e-9)
        assertTrue(ridgeErrorDeg(800.0) <= CompassTrust.ASK_DEG)
        // A coarse location of Android: 2 km.
        assertTrue(ridgeErrorDeg(2000.0) > CompassTrust.ASK_DEG)
    }

    @Test
    fun theMoonIsANeighborToo() {
        val pollux = star("Pollux", 1.1, 90.0, 40.0)
        val rigel = star("Rigel", 1.3, 160.0, 30.0)
        assertEquals(rigel, pickNightObject(listOf(pollux, rigel), Horizontal(90.0, 44.0)))
        assertEquals(pollux, pickNightObject(listOf(pollux, rigel), Horizontal(90.0, 46.0)))
    }

    @Test
    fun aNearLandmarkWithARoughPlaceIsRefused() {
        assertEquals(45.0, landmarkErrorDeg(105.0, 100.0), 1e-9)
        // A coarse location of Android: 2 km.
        assertFalse(landmarkIsFarEnough(10_000.0, 2000.0))
        assertTrue(landmarkIsFarEnough(25_000.0, 2000.0))
        assertTrue(landmarkIsFarEnough(1000.0, 20.0))
        // A place without an accuracy has an error of 500 m.
        assertFalse(landmarkIsFarEnough(3000.0, null))
        // After each accepted lock, the compass button is quiet.
        for (m in 100..40_000 step 100) if (landmarkIsFarEnough(m.toDouble(), 800.0)) {
            val error = kotlin.math.hypot(landmarkErrorDeg(m.toDouble(), 800.0), 0.7)
            assertFalse(CompassTrust.asks(false, error))
        }
    }
}
