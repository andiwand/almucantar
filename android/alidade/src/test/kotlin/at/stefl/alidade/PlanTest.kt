package at.stefl.alidade

import at.stefl.almucantar.core.Horizontal
import at.stefl.almucantar.core.Observer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PlanTest {
    private fun text(plan: Plan) =
        sentence(plan, "Großglockner", "where I am", "the next 14 days").joinToString("") {
            it.text
        }

    @Test
    fun thePlanReadsAsASentence() {
        assertEquals(
            "Everything over the horizon from where I am in the next 14 days.",
            text(Plan()),
        )
        assertEquals(
            "The moon behind Großglockner from where I am.",
            text(Plan(What.SUBJECT, SubjectId.MOON, behindLandmark = true)),
        )
        assertEquals(
            "The Milky Way behind Großglockner from wherever it works.",
            text(Plan(What.SUBJECT, SubjectId.MILKY_WAY, behindLandmark = true, wherever = true)),
        )
        assertEquals(
            "Venus over the horizon from where I am in the next 14 days.",
            text(Plan(What.SUBJECT, SubjectId.VENUS)),
        )
        assertEquals("The next eclipses from where I am.", text(Plan(What.ECLIPSE)))
    }

    @Test
    fun eachChoiceHasAWord() {
        val words = sentence(Plan(), "", "", "").mapNotNull { it.word }
        assertEquals(listOf(Word.WHAT, Word.BEHIND, Word.FROM, Word.DAYS), words)
    }

    @Test
    fun theLastChangeWins() {
        val behind = Plan(What.SUBJECT, SubjectId.SUN, behindLandmark = true, wherever = true)
        assertEquals(Plan(What.ALL, SubjectId.SUN), settle(behind.copy(what = What.ALL), Word.WHAT))
        assertEquals(
            Plan(What.ECLIPSE, SubjectId.SUN),
            settle(behind.copy(what = What.ECLIPSE), Word.WHAT),
        )
        // A landmark needs one subject.
        assertEquals(
            Plan(What.SUBJECT, SubjectId.MOON, behindLandmark = true),
            settle(Plan(behindLandmark = true), Word.BEHIND),
        )
        // "Wherever it works" needs a landmark.
        assertTrue(settle(Plan(What.SUBJECT, wherever = true), Word.FROM).behindLandmark)
        assertEquals(false, settle(behind.copy(behindLandmark = false), Word.BEHIND).wherever)
    }

    @Test
    fun onlyAChoiceOfTheUserEndsWhereverItWorks() {
        val plan = Plan(What.SUBJECT, SubjectId.SUN, behindLandmark = true, wherever = true)
        // The app follows the phone: the plan stays.
        assertEquals(plan, planAtSpot(plan, chosen = false))
        assertEquals(plan.copy(wherever = false), planAtSpot(plan, chosen = true))
        assertEquals(Plan(), planAtSpot(Plan(), chosen = true))
    }

    @Test
    fun theFailureComesAfterTheSearch() {
        assertEquals(LOOKING, noLocationText(allowed = true, refused = false, searching = true))
        assertEquals(
            "The phone has no location now",
            noLocationText(allowed = true, refused = false, searching = false),
        )
        assertEquals(
            "Allow the location in the Android settings",
            noLocationText(allowed = false, refused = true, searching = false),
        )
        assertEquals(
            "The spot of the shot can be far from you",
            noLocationText(allowed = false, refused = false, searching = false),
        )
    }

    @Test
    fun theMainButtonFollowsThePlan() {
        assertEquals(NextStep.KEEP, nextStep(kept = false, atSpot = true))
        assertEquals(NextStep.NAVIGATE, nextStep(kept = true, atSpot = false))
        assertEquals(NextStep.LIVE, nextStep(kept = true, atSpot = true))
    }

    @Test
    fun thePhoneIsAtTheSpotWithinTheErrorOfItsLocation() {
        assertTrue(atSpot(300.0, null))
        assertTrue(atSpot(299.0, 12.0))
        assertFalse(atSpot(301.0, 12.0))
        // The approximate location of Android is about 2 km off.
        assertTrue(atSpot(1900.0, 2000.0))
        assertFalse(atSpot(7350.0, 2000.0))
    }

    @Test
    fun aShotHasATitleInWords() {
        val spot = Observer(47.045689, 12.607105)
        val body = Horizontal(64.0, 6.0)
        val target = Target(body, "Großglockner", 7350.0, 3798.0, Observer(47.07457, 12.69434))
        val shot = Shot(SubjectId.MOON, 0.0, spot, target, 0.0, body, -3600.0, 3600.0)
        assertEquals("Moon behind Großglockner", shotTitle(shot))
        val peak = shot.copy(target = target.copy(name = "Peak to the ENE"))
        assertEquals("Moon behind the peak to the ENE", shotTitle(peak))
        assertEquals("Moon over the horizon", shotTitle(shot.copy(target = null)))
    }

    @Test
    fun theMoonHasAWordForItsLight() {
        assertEquals("full moon", moonWord(0.97))
        assertEquals("78% lit", moonWord(0.784))
        assertEquals("thin crescent", moonWord(0.09))
    }

    @Test
    fun theDialHasEachLens() {
        assertEquals(24, focalAt(0f))
        assertEquals(600, focalAt(1f))
        for (mm in LENSES) assertEquals(mm, focalAt(dialPosition(mm)))
        assertEquals(120, focalAt(0.5f))
        // A longer lens is always further to the right.
        val focals = (0..100).map { focalAt(it / 100f) }
        assertEquals(focals.sorted(), focals)
    }

    @Test
    fun theTimeUntilAShotIsShort() {
        assertEquals("24 min", untilText(24 * 60.0))
        assertEquals("5 h", untilText(5 * 3600.0))
        assertEquals("18 days", untilText(18 * 86_400.0))
        assertEquals("now", untilText(-30.0))
        assertEquals("2 h ago", untilText(-7200.0))
    }

    @Test
    fun aNameFitsIntoASentence() {
        assertEquals("the peak to the ENE", inSentence("Peak to the ENE"))
        assertEquals("Großglockner", inSentence("Großglockner"))
    }

    @Test
    fun theLightHasOneWord() {
        assertEquals("Daylight", lightWord(3.0, sinks = true))
        assertEquals("Dusk", lightWord(-5.0, sinks = true))
        assertEquals("Dawn", lightWord(-5.0, sinks = false))
        assertEquals("Night", lightWord(-30.0, sinks = true))
    }
}
