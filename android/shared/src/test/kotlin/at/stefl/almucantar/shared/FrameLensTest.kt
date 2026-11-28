package at.stefl.almucantar.shared

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FrameLensTest {
    private val calibration =
        SensorCalibration(
            intrinsics = doubleArrayOf(2844.5, 2844.5, 2044.9, 1536.1, 0.0),
            distortion = doubleArrayOf(0.092, -0.169, 0.125, 0.0, 0.0),
            distorted = true,
            preCorrectionLeft = 0.0,
            preCorrectionTop = 0.0,
            activeLeft = 0.0,
            activeTop = 0.0,
            activeWidth = 4080.0,
            activeHeight = 3072.0,
            focalLengthMm = 6.9,
            physicalWidthMm = 9.792,
            physicalHeightMm = 7.373,
            pixelArrayWidth = 4080.0,
            pixelArrayHeight = 3072.0,
        )

    @Test
    fun aFrameWithTheSameValuesChangesNothing() {
        val frame =
            FrameLens(
                doubleArrayOf(2844.7, 2844.7, 2045.0, 1536.0, 0.0),
                doubleArrayOf(0.09205, -0.169, 0.125, 0.0, 0.0),
                true,
            )
        assertNull(calibration.withFrame(frame))
        assertNull(calibration.withFrame(FrameLens(null, null, null)))
    }

    @Test
    fun theFocusOfTheFrameChangesTheFocalLength() {
        val frame = FrameLens(doubleArrayOf(2870.0, 2870.0, 2044.9, 1536.1, 0.0), null, null)
        val c = calibration.withFrame(frame)!!
        assertEquals(2870.0, c.intrinsics!![0], 0.0)
        assertArrayEquals(calibration.distortion, c.distortion, 0.0)
        assertEquals(true, c.distorted)
    }

    @Test
    fun aDeviceThatCorrectsTheDistortionAnywayGivesAModelWithout() {
        val c = calibration.withFrame(FrameLens(null, null, false))!!
        assertEquals(false, c.distorted)
        val camera = viewCamera(c, floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f), 4080.0, 3072.0)
        assertEquals(0.0, camera!!.camera.k1, 0.0)
    }
}
