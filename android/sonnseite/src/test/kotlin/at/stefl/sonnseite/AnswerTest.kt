package at.stefl.sonnseite

import at.stefl.almucantar.core.AzimuthCrossing
import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.shared.TappedObject
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AnswerTest {
    private val utc = ZoneId.of("UTC")

    @Test
    fun aRoughTimeIsRoundedToFiveMinutes() {
        val t = 16 * 3600.0 + 56 * 60 + 20
        assertEquals("16:56", markTime(t, utc, rough = false))
        assertEquals("about 16:55", markTime(t, utc, rough = true))
    }

    @Test
    fun theSeasonIsTheSummerInTheNorth() {
        assertEquals(
            "The sun is above your mark from 93 to 252.",
            seasonText(listOf(252, 93), { it in 93..252 }, { "$it" }),
        )
    }

    @Test
    fun theSeasonGoesOverTheNewYearInTheSouth() {
        assertEquals(
            "The sun is above your mark from 270 to 80.",
            seasonText(listOf(80, 270), { it < 80 || it > 270 }, { "$it" }),
        )
    }

    @Test
    fun aMarkThatTheSunNeverReaches() {
        assertEquals(
            "The sun never gets as high as your mark.",
            seasonText(emptyList(), { false }, { "" }),
        )
        assertEquals(
            "The sun is above your mark on every day.",
            seasonText(emptyList(), { true }, { "" }),
        )
    }

    @Test
    fun theLensCheckFindsTheBodyAtTheHeightOfTheTap() {
        val sun = TappedObject("the sun", Horizontal(100.0, 30.0))
        val moon = TappedObject("the moon", Horizontal(250.0, 33.0))
        assertEquals(sun, identifyBody(Horizontal(120.0, 31.0), listOf(sun, moon)))
        assertEquals(moon, identifyBody(Horizontal(220.0, 31.0), listOf(sun, moon)))
        assertNull(identifyBody(Horizontal(100.0, 45.0), listOf(sun, moon)))
    }

    @Test
    fun theBarTellsWhereTheSunIs() {
        assertEquals("sun at your mark", markDetail(20.5, 20.0, hidden = false, rough = null))
        assertEquals("sun above your mark", markDetail(20.6, 20.0, hidden = false, rough = null))
        assertEquals("sun below your mark", markDetail(19.0, 20.0, hidden = false, rough = null))
        assertEquals("sun behind the mountains", markDetail(5.0, 20.0, true, "±20°"))
        assertEquals("sun below the horizon", markDetail(-1.0, 20.0, true, null))
        assertEquals("±20°", markDetail(20.0, 20.0, false, "±20°"))
        assertEquals("on this day", markDetail(null, 20.0, false, null))
    }

    @Test
    fun theBarHasTwoLinesInEachState() {
        val mark = Horizontal(200.0, 20.0)
        val crossing = AzimuthCrossing(16 * 3600.0 + 56 * 60, Horizontal(200.0, 25.0))
        assertEquals(
            "16:56" to "sun above your mark",
            barText(crossing, mark, false, utc, null, 4.0),
        )
        assertEquals("about 16:55" to "±40 min", barText(crossing, mark, false, utc, 10.0, 4.0))
        assertEquals("No sun here" to "on this day", barText(null, mark, false, utc, null, 4.0))
        assertEquals(
            "Aim at the sky" to "to see when the sun gets there",
            barText(crossing, null, false, utc, null, 4.0),
        )
    }
}
