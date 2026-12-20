package at.stefl.sonnseite

import at.stefl.almucantar.core.Horizontal
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ChosenTimeTest {
    private val today = LocalDate.of(2026, 12, 20)
    private val tomorrow = today.plusDays(1)

    @Test
    fun theChosenDayStaysWhenMidnightPasses() {
        val day = ChosenTime().withDate(LocalDate.of(2027, 4, 3), today)
        assertEquals(LocalDate.of(2027, 4, 3), day.dateOn(tomorrow))
        // A chosen time of today is also a chosen day.
        val time = ChosenTime().withMinute(23 * 60, today)
        assertEquals(today, time.dateOn(tomorrow))
        // The live time follows the clock.
        assertEquals(tomorrow, ChosenTime().dateOn(tomorrow))
    }

    @Test
    fun todayWithoutATimeIsNow() {
        val day = ChosenTime().withDate(tomorrow, today)
        assertFalse(day.live)
        assertTrue(day.withDate(today, today).live)
        assertFalse(day.withMinute(60, today).withDate(today, today).live)
    }

    @Test
    fun oneStepOfTheYearIsOneDay() {
        for (day in YEAR_DAYS) {
            assertEquals(day, yearDay(yearPart(day)))
            if (day < YEAR_DAYS.last) assertEquals(day + 1, yearDay(yearPart(day) + YEAR_DAY_STEP))
            if (day > YEAR_DAYS.first) assertEquals(day - 1, yearDay(yearPart(day) - YEAR_DAY_STEP))
        }
    }

    @Test
    fun theYearShowsOnlyTheDatesOfItsMark() {
        val mark = Horizontal(200.0, 30.0)
        val answer = YearAnswer(mark, emptyList())
        assertEquals(emptyList<Any>(), answer.datesFor(mark))
        assertNull(answer.datesFor(Horizontal(120.0, 30.0)))
        assertNull(null.datesFor(mark))
    }

    @Test
    fun theBubbleStaysOnTheScreen() {
        for (screen in listOf(320f, 360f, 393f, 411f, 480f, 900f)) {
            val span = bubbleSpan(screen)
            assertTrue(span.minWidth <= span.maxWidth)
            for (width in listOf(span.minWidth, span.maxWidth)) {
                val left = bubbleSpan(screen, width).left
                assertTrue("$screen", left + width <= screen - 12f)
                assertTrue("$screen", left >= screen / 2)
            }
        }
        assertEquals(188f, bubbleSpan(480f).maxWidth, 0f)
        assertEquals(148f, bubbleSpan(360f).maxWidth, 0f)
    }
}
