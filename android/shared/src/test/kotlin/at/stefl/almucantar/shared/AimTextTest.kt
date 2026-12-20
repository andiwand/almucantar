package at.stefl.almucantar.shared

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The table of `design/2026-12-20-implementation.md`. */
class AimTextTest {
    private val warning = "Look at the screen, not at the sun"

    @Test
    fun theTextsAreThoseOfTheTable() {
        fun sun(phase: HoldPhase) = AimText.of(AimKind.SUN, phase)
        assertEquals(AimText("Put the sun in the ring", warning), sun(HoldPhase.SEARCHING))
        assertEquals(AimText("Hold still", warning), sun(HoldPhase.HOLDING))
        assertEquals(
            AimText("Put Sirius in the ring", "Two fists up, southeast"),
            AimText.of(AimKind.STAR, HoldPhase.SEARCHING, "Sirius", "Two fists up, southeast"),
        )
        assertEquals(
            AimText("Hold still"),
            AimText.of(AimKind.STAR, HoldPhase.HOLDING, "Sirius", "Two fists up, southeast"),
        )
        assertEquals(
            AimText("Hold a little stiller", "Keep the moon in the ring"),
            AimText.of(AimKind.MOON, HoldPhase.MOVING),
        )
        assertEquals(
            AimText("The moon went away", "Hold on, it continues when the moon is back"),
            AimText.of(AimKind.MOON, HoldPhase.LOST),
        )
        assertEquals(
            AimText("That isn't Sirius", "It is too high or too low"),
            AimText.of(AimKind.STAR, HoldPhase.WRONG_HEIGHT, "Sirius"),
        )
        assertEquals(
            AimText("Drag the line onto the ridge"),
            AimText.of(AimKind.RIDGE, HoldPhase.SEARCHING),
        )
        assertEquals("I can't see the sun", AimText.skip(AimKind.SUN, null))
        assertEquals("I can't see Sirius", AimText.skip(AimKind.STAR, "Sirius"))
    }

    @Test
    fun theSunAlwaysHasTheWarning() {
        for (phase in HoldPhase.entries) for (undone in listOf(true, false)) {
            val text = AimText.of(AimKind.SUN, phase, undone = undone)
            assertTrue("$text", text.detail!!.endsWith(warning))
        }
    }

    @Test
    fun theLockSaysHowFarThePathWasOff() {
        assertEquals("The path was 11° off, about 38 minutes", AimText.off(-11.0, "path", 3.45))
        assertEquals("The sky was 11° off", AimText.off(11.0, "sky", null))
        assertEquals("The path was 60° off", AimText.off(60.0, "path", 4.0))
        assertEquals("It was right already", AimText.off(0.4, "path", 4.0))
    }

    @Test
    fun anUndoTellsThatTheOldHeadingIsBack() {
        for (kind in AimKind.entries) {
            val text = AimText.of(kind, HoldPhase.SEARCHING, undone = true)
            assertEquals("The old heading is back", text.title)
        }
    }
}
