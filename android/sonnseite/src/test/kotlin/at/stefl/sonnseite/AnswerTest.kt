package at.stefl.sonnseite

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
        assertEquals("16:56", bubbleTime(t, utc, rough = false))
        assertEquals("about 16:55", bubbleTime(t, utc, rough = true))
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
    fun theBubbleTellsWhereTheSunIs() {
        assertEquals("sun at your mark", bubbleDetail(20.5, 20.0, hidden = false, rough = null))
        assertEquals("sun above your mark", bubbleDetail(20.6, 20.0, hidden = false, rough = null))
        assertEquals("sun below your mark", bubbleDetail(19.0, 20.0, hidden = false, rough = null))
        assertEquals("sun behind the mountains", bubbleDetail(5.0, 20.0, true, "±20°"))
        assertEquals("sun below the horizon", bubbleDetail(-1.0, 20.0, true, null))
        assertEquals("±20°", bubbleDetail(20.0, 20.0, false, "±20°"))
        assertEquals("not on this day", bubbleDetail(null, 20.0, false, null))
    }
}
