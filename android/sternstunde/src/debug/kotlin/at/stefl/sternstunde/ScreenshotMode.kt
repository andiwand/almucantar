package at.stefl.sternstunde

import android.content.Intent
import at.stefl.almucantar.shared.AimKind
import at.stefl.almucantar.shared.HoldPhase
import at.stefl.almucantar.shared.LineUpDemo
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The demo mode for the store screenshots. The test `ScreenshotTests` starts [MainActivity] with
 * the intent extra [EXTRA] and the name of a screen. The scenes are the table of
 * `screenshots/README.md`. Only the debug build has this file; the release build has a version that
 * never gives a scene.
 */
object ScreenshotMode {
    const val EXTRA = "sternstunde.screenshot"

    private val VIENNA_ZONE: ZoneId = ZoneId.of("Europe/Vienna")

    private fun at(year: Int, month: Int, day: Int, hour: Int, minute: Int): Double =
        ZonedDateTime.of(year, month, day, hour, minute, 0, 0, VIENNA_ZONE)
            .toEpochSecond()
            .toDouble()

    val SCENES: Map<String, ScreenshotScene> =
        listOf(
                ScreenshotScene("01-night", at(2026, 12, 18, 21, 30), VIENNA_ZONE, 140.0, 28.0),
                ScreenshotScene(
                    "02-tap",
                    at(2026, 12, 18, 21, 30),
                    VIENNA_ZONE,
                    140.0,
                    28.0,
                    selected = "Betelgeuse",
                ),
                ScreenshotScene(
                    "03-milkyway",
                    at(2026, 8, 12, 22, 30),
                    VIENNA_ZONE,
                    190.0,
                    18.0,
                    selected = "Milky Way",
                ),
                ScreenshotScene(
                    "04-red",
                    at(2026, 10, 10, 21, 0),
                    VIENNA_ZONE,
                    0.0,
                    35.0,
                    red = true,
                ),
            )
            .associateBy { it.name }

    /** More scenes to look at a screen during the development. The store does not show them. */
    private val MORE: Map<String, ScreenshotScene> =
        ScreenshotScene("x", at(2026, 12, 18, 21, 30), VIENNA_ZONE, 140.0, 28.0)
            .let { night ->
                listOf(
                    night.copy(name = "first", firstStart = true),
                    night.copy(name = "more", selected = "Betelgeuse", expanded = true),
                    night.copy(
                        name = "facts",
                        selected = "Betelgeuse",
                        expanded = true,
                        facts = true,
                    ),
                    night.copy(
                        name = "galaxy",
                        azimuthDeg = 270.0,
                        pitchDeg = 62.0,
                        selected = "Andromeda Galaxy",
                        expanded = true,
                        facts = true,
                    ),
                    night.copy(name = "find", over = Over.FIND),
                    night.copy(name = "settings", over = Over.SETTINGS),
                    night.copy(name = "place", over = Over.PLACE),
                    night.copy(name = "rough", headingSigmaDeg = 14.0),
                    night.copy(
                        name = "align",
                        // Rigel is in the ring.
                        azimuthDeg = 148.5,
                        pitchDeg = 28.6,
                        over = Over.LINE_UP,
                        lineUp = LineUpDemo(AimKind.STAR, HoldPhase.HOLDING, 0.62),
                    ),
                )
            }
            .associateBy { it.name }

    /** The scene that [intent] asks for, or null for the normal app. */
    fun scene(intent: Intent?): ScreenshotScene? =
        intent?.getStringExtra(EXTRA)?.let {
            requireNotNull(SCENES[it] ?: MORE[it]) {
                "no screenshot scene $it: one of ${SCENES.keys}"
            }
        }
}
