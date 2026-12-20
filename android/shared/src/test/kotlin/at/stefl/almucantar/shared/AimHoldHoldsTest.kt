package at.stefl.almucantar.shared

import at.stefl.almucantar.core.Horizontal
import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The same holds as in the tests of iOS and the web. `scripts/aimhold.py` writes the file. */
class AimHoldHoldsTest {
    private fun JSONArray.number(i: Int): Double? = if (isNull(i)) null else getDouble(i)

    @Test
    fun theHoldsAreTheSameOnEachPlatform() {
        val file = File("../../assets/aimhold/holds.json")
        val holds = JSONObject(file.readText()).getJSONArray("holds")
        for (i in 0 until holds.length()) check(holds.getJSONObject(i))
    }

    private fun check(case: JSONObject) {
        val name = case.getString("name")
        val hold = AimHold()
        val states = mutableListOf<Pair<Int, String>>()
        val progress = case.getJSONArray("progress")
        val expected =
            (0 until progress.length()).associate {
                progress.getJSONArray(it).getInt(0) to progress.getJSONArray(it).getDouble(1)
            }
        val frames = case.getJSONArray("frames")
        for (i in 0 until frames.length()) {
            val f = frames.getJSONArray(i)
            val detected = f.number(5)?.let { Horizontal(it, f.getDouble(6)) }
            hold.step(
                f.getDouble(0),
                HoldFrame(
                    f.getDouble(1),
                    f.number(2),
                    Horizontal(f.getDouble(3), f.getDouble(4)),
                    detected,
                    tapped = f.getBoolean(7) && detected == null,
                ),
            )
            val state =
                if (hold.phase == HoldPhase.WRONG_HEIGHT) "wrongHeight"
                else hold.phase.name.lowercase()
            if (states.lastOrNull()?.second != state) states += i to state
            expected[i]?.let { assertEquals("$name, progress at $i", it, hold.progress, 1e-3) }
        }
        val wanted = case.getJSONArray("states")
        assertEquals(
            name,
            (0 until wanted.length()).map {
                wanted.getJSONArray(it).run { getInt(0) to getString(1) }
            },
            states,
        )
        if (case.isNull("result")) return assertNull(name, hold.result)
        val result = case.getJSONObject("result")
        assertEquals(name, result.getDouble("offsetDeg"), hold.result!!.offsetDeg, 1e-3)
        assertEquals(name, result.getDouble("errorDeg"), hold.result!!.errorDeg, 1e-3)
        assertEquals(
            name,
            result.getDouble("varianceDeg2"),
            hold.result!!.measurement.varianceDeg2,
            1e-3,
        )
    }
}
