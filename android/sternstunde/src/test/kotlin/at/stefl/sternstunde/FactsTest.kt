package at.stefl.sternstunde

import java.io.File
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FactsTest {
    private val stars = StarData.decode(File("../../assets/stars/stars.json").readText())

    private fun star(name: String) = Target.Star(stars.indexOf(name))

    @Test
    fun theFactsOfAStarAreTheOnesOfTheScript() {
        val cases = JSONArray(File("../../assets/stars/facts-cases.json").readText())
        assertTrue(cases.length() > 50)
        for (i in 0 until cases.length()) {
            val case = cases.getJSONObject(i)
            val facts = case.getJSONArray("facts")
            val expected =
                (0 until facts.length()).map {
                    Fact(facts.getJSONArray(it).getString(0), facts.getJSONArray(it).getString(1))
                }
            assertEquals(
                case.toString(),
                expected,
                starFacts(case.getDouble("ly"), case.getDouble("mag"), case.getInt("year")),
            )
        }
    }

    @Test
    fun theCalculatedFactsComeBeforeTheWrittenOnes() {
        assertEquals(
            listOf(
                Fact("Distance", "8.6 light years"),
                Fact("Its light left", "in 2017"),
                Fact("True brightness", "about 23 times the Sun"),
                Fact("Age", "about 240 million years"),
            ),
            star("Sirius").facts(stars, 2026),
        )
    }

    @Test
    fun eachThingExceptAConstellationHasFacts() {
        val things =
            listOf(Target.Sun, Target.Moon, Target.GalacticCenter) +
                PLANETS.map { Target.PlanetTarget(it.first) } +
                stars.objects.indices.map { Target.ObjectTarget(it) } +
                (0 until stars.size).map { Target.Star(it) }
        for (thing in things) assertTrue(thing.name(stars), thing.facts(stars, 2026).isNotEmpty())
        assertTrue(Target.ConstellationTarget(0).facts(stars, 2026).isEmpty())
    }

    @Test
    fun theObjectsHaveTheirNamesAndKinds() {
        assertEquals(15, stars.objects.size)
        val m31 = stars.objects.first { it.id == "M31" }
        assertEquals("Andromeda Galaxy", m31.name)
        assertEquals("Galaxy", m31.kind)
        assertEquals("Andromeda", stars.constellations[stars.constellationOf(m31)!!].name)
        assertEquals(Fact("Distance", "about 2.5 million light years"), m31.facts.first())
        for (o in stars.objects) assertTrue(o.name, stars.constellationOf(o) != null)
        assertTrue(stars.objects.zipWithNext().all { (a, b) -> a.mag <= b.mag })
    }

    @Test
    fun theSearchFindsAnObjectByItsNameAndByItsId() {
        val all = entries(stars)
        fun first(text: String) = findEntries(all, text).first().name
        assertEquals("Andromeda Galaxy", first("M31"))
        assertEquals("Andromeda Galaxy", first(" m 31"))
        assertEquals("Double Cluster", first("ngc869"))
        assertEquals("Pleiades", first("plei"))
        assertEquals("Omega Centauri", first("omega cen"))
        assertTrue(findEntries(all, "hercules").any { it.kind == "Star cluster, for binoculars" })
        assertTrue(findEntries(all, "nothing like this").isEmpty())
    }
}
