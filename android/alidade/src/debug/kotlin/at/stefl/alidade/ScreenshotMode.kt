package at.stefl.alidade

import android.content.Intent
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The demo mode for the store screenshots. The test `ScreenshotTests` starts [MainActivity] with
 * the intent extra [EXTRA] and the name of a screen. The scenes are the table of
 * `screenshots/README.md`. Only the debug build has this file; the release build has a version that
 * never gives a scene.
 */
object ScreenshotMode {
    const val EXTRA = "alidade.screenshot"

    /** "Now" of all scenes: a few weeks before the full moon behind the Großglockner. */
    private val NOW =
        ZonedDateTime.of(2026, 11, 6, 12, 0, 0, 0, ZoneId.of("Europe/Vienna"))
            .toEpochSecond()
            .toDouble()

    private val ALL = Plan(What.ALL)

    val SCENES: Map<String, ScreenshotScene> =
        listOf(
                ScreenshotScene("01-home", NOW),
                ScreenshotScene("02-dates", NOW, ALL),
                ScreenshotScene("03-shot", NOW) {
                    listOf(Screen.ShotView(ScreenshotScene.moonShot()))
                },
                ScreenshotScene("04-eclipses", NOW, Plan(What.ECLIPSE)),
            )
            .associateBy { it.name }

    /** More scenes to look at a screen during the development. The store does not show them. */
    private val MORE: Map<String, ScreenshotScene> =
        listOf(
                ScreenshotScene("first", NOW, firstStart = true),
                ScreenshotScene("what", NOW, word = Word.WHAT),
                ScreenshotScene("behind", NOW, word = Word.BEHIND),
                ScreenshotScene("from", NOW, word = Word.FROM),
                ScreenshotScene("days", NOW, ALL, word = Word.DAYS),
                ScreenshotScene(
                    "moments",
                    NOW,
                    Plan(What.SUBJECT, SubjectId.MOON, behindLandmark = true, wherever = true),
                ),
                ScreenshotScene("spots", NOW) {
                    listOf(Screen.Spots(ScreenshotScene.MOONRISE_UTC))
                },
                ScreenshotScene("kept", NOW, kept = ::keptShots) { listOf(Screen.Kept) },
                ScreenshotScene("landmark", NOW) { listOf(Screen.Landmark) },
                ScreenshotScene("spot", NOW) { listOf(Screen.Spot) },
                ScreenshotScene("map", NOW) {
                    listOf(Screen.ShotMapView(ScreenshotScene.moonShot()))
                },
                // The live view 24 minutes before the shot.
                ScreenshotScene(
                    "live",
                    ScreenshotScene.MOONRISE_UTC - 24 * 60,
                    live = LiveDemo(64.0, 6.0),
                ) {
                    listOf(Screen.Live(ScreenshotScene.moonShot()))
                },
            )
            .associateBy { it.name }

    private fun keptShots(): List<Shot> {
        val shot = ScreenshotScene.moonShot()
        return listOf(shot, shot.copy(unixUtc = shot.unixUtc + 55 * 86_400.0))
    }

    /** The scene that [intent] asks for, or null for the normal app. */
    fun scene(intent: Intent?): ScreenshotScene? =
        intent?.getStringExtra(EXTRA)?.let {
            requireNotNull(SCENES[it] ?: MORE[it]) {
                "no screenshot scene $it: one of ${SCENES.keys}"
            }
        }
}
