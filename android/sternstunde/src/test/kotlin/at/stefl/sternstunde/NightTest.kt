package at.stefl.sternstunde

import at.stefl.almucantar.core.Horizontal
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NightTest {
    private val zone = ZoneId.of("Europe/Vienna")
    private val center = Horizontal(180.0, 30.0)
    private val bright = RingThing(Target.Star(0), Horizontal(184.0, 30.0), 0.0)
    private val faint = RingThing(Target.Star(1), Horizontal(177.0, 30.0), 3.0)

    private fun at(day: Int, hour: Int) =
        ZonedDateTime.of(2026, 12, day, hour, 0, 0, 0, zone).toEpochSecond().toDouble()

    @Test
    fun aNightHasTheDateOfItsEvening() {
        assertEquals(LocalDate.of(2026, 12, 20), nightDate(at(20, 22), zone))
        assertEquals(LocalDate.of(2026, 12, 20), nightDate(at(21, 3), zone))
        assertEquals(LocalDate.of(2026, 12, 21), nightDate(at(21, 13), zone))
    }

    @Test
    fun theStripGoesFromDuskToDawn() {
        // The sun goes down between the samples 2 and 3, and it comes up between 5 and 6.
        val sun = floatArrayOf(20f, 10f, 1.17f, -2.83f, -20f, -2.83f, 1.17f, 12f, 20f)
        val (dusk, dawn) = duskToDawn(sun)!!
        assertEquals(2.5 / 8, dusk, 1e-6)
        assertEquals(5.5 / 8, dawn, 1e-6)
    }

    @Test
    fun aPolarDayAndAPolarNightHaveNoDusk() {
        assertNull(duskToDawn(floatArrayOf(5f, 3f, 5f)))
        assertNull(duskToDawn(floatArrayOf(-5f, -8f, -5f)))
    }

    @Test
    fun aNightHasItsTimesAndItsDarkPart() {
        val night = Night(0.0, 400.0, floatArrayOf(-1f, -5f, -20f, -8f, -1f), hasDusk = true)
        assertEquals(listOf(2, 3), night.dark)
        assertEquals(0.5f, night.part(200.0), 1e-6f)
        assertEquals(200.0, night.time(2), 1e-9)
        // The day before the night is the start of the strip.
        assertEquals(0f, night.part(-500.0), 0f)
    }

    @Test
    fun aStarHasAColorWord() {
        assertEquals("Blue", starColorWord(-0.03))
        assertEquals("White", starColorWord(-0.02))
        assertEquals("Yellow", starColorWord(0.3))
        assertEquals("Orange", starColorWord(1.0))
        assertEquals("Orange", starColorWord(1.59))
        assertEquals("Red", starColorWord(1.6))
    }

    @Test
    fun theBestTimeIsInTheDarkAndOverTheHorizon() {
        val heights = floatArrayOf(60f, 40f, 20f, -5f)
        assertEquals(1, bestSample(heights, listOf(1, 2, 3)))
        assertNull(bestSample(heights, listOf(3)))
        assertNull(bestSample(heights, emptyList()))
    }

    @Test
    fun aBrightStarWinsANearTie() {
        assertEquals(bright.target, pickInRing(null, listOf(bright, faint), center, 9.0))
        assertNull(pickInRing(null, listOf(bright, faint), Horizontal(90.0, 30.0), 9.0))
    }

    @Test
    fun theThingInTheRingFollowsTheCommonRule() {
        // The distance to the center in degrees, and the magnitude. The same numbers as in the
        // other platforms: 0.904 and 0.826.
        fun thing(id: Int, distance: Double, mag: Double) =
            RingThing(Target.Star(id), Horizontal(180.0, 30.0 + distance), mag)
        val a = thing(2, 2.0, 2.8)
        val b = thing(3, 2.6, 1.7)
        assertEquals(b.target, pickInRing(null, listOf(a, b), center, 5.0))
        // The difference is below 0.25, so the name stays.
        assertEquals(a.target, pickInRing(a.target, listOf(a, b), center, 5.0))
        val c = thing(4, 0.5, 1.7)
        assertEquals(c.target, pickInRing(a.target, listOf(a, c), center, 5.0))
        // A thing comes into the ring at R and leaves it at 1.4 R.
        val edge = listOf(thing(5, 6.9, 1.0))
        assertNull(pickInRing(null, edge, center, 5.0))
        assertEquals(edge[0].target, pickInRing(edge[0].target, edge, center, 5.0))
        val out = listOf(thing(5, 7.1, 1.0))
        assertNull(pickInRing(out[0].target, out, center, 5.0))
    }

    @Test
    fun theRingIsSmallerInANarrowView() {
        assertEquals(5.0, ringRadiusDeg(70.0), 1e-9)
        assertEquals(1.6, ringRadiusDeg(20.0), 1e-9)
    }

    @Test
    fun aRowOfTheSearchTellsWhatHelps() {
        val where = "Southeast, four fists up"
        assertEquals(where, rowText(where, null, null))
        assertEquals(where, rowText(where, 1.0, null))
        assertEquals("$where, for binoculars", rowText(where, 5.3, null))
        assertEquals("$where, 67% lit", rowText(where, null, 0.668))
    }

    @Test
    fun theTextTellsUntilWhen() {
        val clock = { t: Double -> "t${t.toInt()}" }
        assertEquals("up until t2", RiseSet(1.0, 2.0, null).text(true, clock))
        assertEquals("rises t1", RiseSet(1.0, 2.0, null).text(false, clock))
        assertEquals("never sets", RiseSet(null, null, true).text(true, clock))
        assertEquals("does not rise today", RiseSet(null, null, false).text(false, clock))
    }
}
