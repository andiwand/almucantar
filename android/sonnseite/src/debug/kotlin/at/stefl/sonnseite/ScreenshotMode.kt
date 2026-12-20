package at.stefl.sonnseite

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
    const val EXTRA = "sonnseite.screenshot"

    private val VIENNA_ZONE: ZoneId = ZoneId.of("Europe/Vienna")

    private fun at(year: Int, month: Int, day: Int, hour: Int, minute: Int): Double =
        ZonedDateTime.of(year, month, day, hour, minute, 0, 0, VIENNA_ZONE)
            .toEpochSecond()
            .toDouble()

    val SCENES: Map<String, ScreenshotScene> =
        listOf(
                ScreenshotScene("01-path", at(2026, 8, 20, 19, 0), VIENNA_ZONE, 255.0, 20.0),
                ScreenshotScene(
                    "02-date",
                    at(2026, 12, 21, 12, 0),
                    VIENNA_ZONE,
                    180.0,
                    30.0,
                    yearOpen = true,
                ),
                ScreenshotScene(
                    "03-align",
                    at(2026, 5, 12, 10, 0),
                    VIENNA_ZONE,
                    115.5,
                    43.9,
                    headingSigmaDeg = 12.0,
                    over = Over.LINE_UP,
                    lineUp = LineUpDemo(AimKind.SUN, HoldPhase.HOLDING, 0.62, offDeg = 11.0),
                ),
                ScreenshotScene("04-moon", at(2026, 11, 19, 21, 0), VIENNA_ZONE, 195.0, 25.0),
            )
            .associateBy { it.name }

    /** More scenes to look at a screen during the development. The store does not show them. */
    private val MORE: Map<String, ScreenshotScene> =
        listOf(
                ScreenshotScene(
                    "first",
                    at(2026, 8, 20, 19, 0),
                    VIENNA_ZONE,
                    255.0,
                    20.0,
                    firstStart = true,
                ),
                ScreenshotScene(
                    "rough",
                    at(2026, 8, 20, 19, 0),
                    VIENNA_ZONE,
                    255.0,
                    20.0,
                    headingSigmaDeg = 12.0,
                ),
                ScreenshotScene(
                    "locked",
                    at(2026, 5, 12, 10, 0),
                    VIENNA_ZONE,
                    115.5,
                    43.9,
                    over = Over.LINE_UP,
                    lineUp = LineUpDemo(AimKind.SUN, HoldPhase.LOCKED, 1.0, offDeg = 11.0),
                ),
                ScreenshotScene(
                    "lost",
                    at(2026, 5, 12, 10, 0),
                    VIENNA_ZONE,
                    115.5,
                    43.9,
                    headingSigmaDeg = 12.0,
                    over = Over.LINE_UP,
                    lineUp = LineUpDemo(AimKind.SUN, HoldPhase.LOST, 0.4, offDeg = 11.0),
                ),
                ScreenshotScene(
                    "year",
                    at(2026, 8, 20, 19, 0),
                    VIENNA_ZONE,
                    255.0,
                    20.0,
                    over = Over.YEAR,
                ),
                ScreenshotScene(
                    "settings",
                    at(2026, 8, 20, 19, 0),
                    VIENNA_ZONE,
                    255.0,
                    20.0,
                    over = Over.SETTINGS,
                ),
                ScreenshotScene(
                    "place",
                    at(2026, 8, 20, 19, 0),
                    VIENNA_ZONE,
                    255.0,
                    20.0,
                    over = Over.PLACE,
                ),
            )
            .associateBy { it.name }

    /** The scene that [intent] asks for, or null for the normal app. */
    fun scene(intent: Intent?): ScreenshotScene? =
        intent?.getStringExtra(EXTRA)?.let {
            requireNotNull(SCENES[it] ?: MORE[it]) {
                "no screenshot scene $it: one of ${SCENES.keys}"
            }
        }
}
