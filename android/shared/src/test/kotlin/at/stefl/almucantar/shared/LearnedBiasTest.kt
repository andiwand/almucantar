package at.stefl.almucantar.shared

import at.stefl.almucantar.core.HEADING_FILTER_SIZE
import at.stefl.almucantar.core.HeadingFilter
import at.stefl.almucantar.core.Vector3
import org.junit.Assert.assertEquals
import org.junit.Test

class LearnedBiasTest {
    private val filter =
        HeadingFilter(
            offsetDeg = 200.0,
            biasUt = Vector3(10.0, -20.0, 30.0),
            disturbanceUt = Vector3(),
            covariance =
                List(HEADING_FILTER_SIZE * HEADING_FILTER_SIZE) { i ->
                    // The variances 1, 2, 3, ... on the diagonal.
                    val row = i / HEADING_FILTER_SIZE
                    if (row == i % HEADING_FILTER_SIZE) row + 1.0 else 0.0
                },
        )

    @Test
    fun theBiasKeepsItsLargestVariance() {
        val bias = LearnedBias.of(filter)
        assertEquals(filter.biasUt, bias.biasUt)
        assertEquals(4.0, bias.varianceUt2, 0.0)
        assertEquals(2.0, bias.sigmaUt(0.0), 1e-12)
    }

    @Test
    fun theErrorGrowsWithThePause() {
        // 1 µT² in 10 minutes, so 12 µT² in two hours.
        assertEquals(4.0, LearnedBias.of(filter).sigmaUt(7200.0), 1e-9)
        assertEquals(2.0, LearnedBias.of(filter).sigmaUt(-5.0), 1e-12)
    }
}
