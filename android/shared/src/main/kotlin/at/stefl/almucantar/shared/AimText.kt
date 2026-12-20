package at.stefl.almucantar.shared

import kotlin.math.abs
import kotlin.math.roundToInt

internal const val SUN_WARNING = "Look at the screen, not at the sun"

/** What the alignment says. The table is in `design/2026-12-20-implementation.md`. */
data class AimText(val title: String, val detail: String? = null) {
    companion object {
        /** The name of a target in a sentence. [star] is the name of the star or the planet. */
        fun name(kind: AimKind, star: String?): String =
            when (kind) {
                AimKind.SUN -> "the sun"
                AimKind.MOON -> "the moon"
                AimKind.STAR -> star ?: "the star"
                AimKind.RIDGE -> "the ridge"
                AimKind.LANDMARK -> "the landmark"
            }

        /** What the user does now, or why the app waits. [where] says where the target is. */
        fun of(
            kind: AimKind,
            phase: HoldPhase,
            star: String? = null,
            where: String? = null,
            /** After an undo: the user did not aim again yet. */
            undone: Boolean = false,
        ): AimText {
            if (kind == AimKind.RIDGE)
                return if (undone) AimText(OLD_HEADING, "Drag the line onto the ridge again")
                else AimText("Drag the line onto the ridge")
            val name = name(kind, star)
            val start = name.replaceFirstChar { it.uppercase() }
            val sun = kind == AimKind.SUN
            val text =
                if (undone) AimText(OLD_HEADING, "Turn away and aim again")
                else
                    when (phase) {
                        HoldPhase.SEARCHING ->
                            AimText("Put $name in the ring", if (sun) SUN_WARNING else where)
                        HoldPhase.HOLDING,
                        HoldPhase.LOCKED -> AimText("Hold still", SUN_WARNING.takeIf { sun })
                        HoldPhase.MOVING ->
                            AimText("Hold a little stiller", "Keep $name in the ring")
                        HoldPhase.LOST ->
                            AimText(
                                "$start went away",
                                "Hold on, it continues when $name is back",
                            )
                        HoldPhase.WRONG_HEIGHT ->
                            AimText("That isn't $name", "It is too high or too low")
                    }
            // The message with the sun always has the warning.
            return if (sun && text.detail != SUN_WARNING)
                text.copy(detail = "${text.detail}\n$SUN_WARNING")
            else text
        }

        fun skip(kind: AimKind, star: String?) = "I can't see ${name(kind, star)}"

        /**
         * How far the app was off. [what] is the path or the sky of the app. [minutesPerDeg] is the
         * speed of the sun, or null.
         */
        fun off(offDeg: Double, what: String, minutesPerDeg: Double?): String {
            val off = abs(offDeg)
            if (off < 1) return "It was right already"
            val minutes = minutesPerDeg?.let { it * off }?.takeIf { it <= MAX_MINUTES }
            return "The $what was ${off.roundToInt()}° off" +
                if (minutes != null) ", about ${minutes.roundToInt()} minutes" else ""
        }

        private const val MAX_MINUTES = 90.0
        private const val OLD_HEADING = "The old heading is back"
    }
}
