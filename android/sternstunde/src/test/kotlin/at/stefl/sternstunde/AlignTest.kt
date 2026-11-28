package at.stefl.sternstunde

import at.stefl.almucantar.core.Horizontal
import org.junit.Assert.assertEquals
import org.junit.Test

class AlignTest {
    private val moon = AlignCandidate(Target.Moon, Horizontal(120.0, 30.0), -12.0)
    private val vega = AlignCandidate(Target.Star(1), Horizontal(150.0, 31.0), 0.0)
    private val faint = AlignCandidate(Target.Star(2), Horizontal(100.0, 30.0), 2.4)
    private val tooFaint = AlignCandidate(Target.Star(3), Horizontal(101.0, 30.0), 3.0)
    private val high = AlignCandidate(Target.Star(4), Horizontal(101.0, 60.0), -1.0)

    @Test
    fun theMoonWinsAlthoughAStarIsDrawnAtTheTap() {
        // The heading is 20° wrong: the tap on the moon has the azimuth 100°, where a star is
        // drawn.
        val pick =
            pickAlignTarget(Horizontal(100.0, 30.2), 20.0, listOf(moon, faint, tooFaint), null)
        assertEquals(Target.Moon, (pick as AlignPick.Found).target)
    }

    @Test
    fun theAltitudeDecidesAndAFaintStarIsNotACandidate() {
        val pick =
            pickAlignTarget(Horizontal(101.0, 60.5), 20.0, listOf(moon, high, tooFaint), null)
        assertEquals(Target.Star(4), (pick as AlignPick.Found).target)
        val none =
            pickAlignTarget(Horizontal(101.0, 45.0), 20.0, listOf(moon, high, tooFaint), null)
        assertEquals(AlignPick.NotFound, none)
    }

    @Test
    fun theNearestAzimuthWinsBetweenTwoObjectsAtTheSameAltitude() {
        val pick = pickAlignTarget(Horizontal(147.0, 31.0), 20.0, listOf(moon, vega), null)
        assertEquals(Target.Star(1), (pick as AlignPick.Found).target)
    }

    @Test
    fun aGoodHeadingLimitsTheSearch() {
        // ±2° allows 15° (three times the smallest error of 5°): the moon at 30° is too far.
        val pick = pickAlignTarget(Horizontal(90.0, 30.0), 2.0, listOf(moon), null)
        assertEquals(AlignPick.NotFound, pick)
    }

    @Test
    fun theSelectedObjectComesFirst() {
        val pick = pickAlignTarget(Horizontal(150.0, 30.5), 20.0, listOf(moon, vega), moon)
        assertEquals(Target.Moon, (pick as AlignPick.Found).target)
    }

    @Test
    fun aSelectedObjectAtAnotherAltitudeFallsBackToTheSearch() {
        val selected = AlignCandidate(Target.Sun, Horizontal(200.0, -10.0), 0.0)
        val pick = pickAlignTarget(Horizontal(118.0, 30.0), 20.0, listOf(moon), selected)
        assertEquals(Target.Moon, (pick as AlignPick.Found).target)
        val none = pickAlignTarget(Horizontal(118.0, 50.0), 20.0, listOf(moon), selected)
        assertEquals(AlignPick.SelectedElsewhere(Target.Sun, -10.0), none)
    }

    @Test
    fun theAzimuthDifferenceGoesAcrossNorth() {
        assertEquals(-20.0, azimuthDifference(350.0, 10.0), 1e-12)
        assertEquals(20.0, azimuthDifference(10.0, 350.0), 1e-12)
        assertEquals(-20.0, azimuthDifference(-10.0, 10.0), 1e-12)
    }
}
