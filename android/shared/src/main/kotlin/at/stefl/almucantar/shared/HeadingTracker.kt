package at.stefl.almucantar.shared

import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.LifecycleStartEffect
import at.stefl.almucantar.core.HEADING_FILTER_SIZE
import at.stefl.almucantar.core.HeadingEstimate
import at.stefl.almucantar.core.HeadingFilter
import at.stefl.almucantar.core.HeadingFilterOptions
import at.stefl.almucantar.core.HeadingMeasurement
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.Quaternion
import at.stefl.almucantar.core.Vector3
import at.stefl.almucantar.core.headingFilterPredict
import at.stefl.almucantar.core.headingFilterStart
import at.stefl.almucantar.core.headingFilterUpdate
import at.stefl.almucantar.core.headingFilterUpdateMagnetometer
import kotlin.math.abs
import kotlin.math.sqrt

/** A lock that differs by more than this number of errors shows that the old heading is wrong. */
private const val WRONG_HEADING_SIGMAS = 3.0

/**
 * True if the lock [m] shows that the heading of this filter is wrong: the two differ by more than
 * three times their combined error. The same rule is on each platform (section 7 of
 * `design/2026-12-20-implementation.md`).
 */
internal fun HeadingFilter.isWrongFor(m: HeadingMeasurement): Boolean =
    abs(wrap180(m.offsetDeg - offsetDeg)) >
        WRONG_HEADING_SIGMAS * sqrt(varianceDeg2 + m.varianceDeg2)

/** The orientation frame of the tracker. */
enum class OrientationFrame {
    /** `TYPE_GAME_ROTATION_VECTOR`: no magnetometer, so steel does not disturb it, but no north. */
    GAME,
    /** `TYPE_ROTATION_VECTOR`: magnetic north, for devices without a game rotation vector. */
    MAGNETIC,
    /** The device has no rotation vector sensor. */
    NONE,
}

/** The magnetometer of the tracker. */
enum class MagnetometerKind {
    /** `TYPE_MAGNETIC_FIELD_UNCALIBRATED`: the raw field. The filter estimates the bias itself. */
    RAW,
    /** `TYPE_MAGNETIC_FIELD`: the field that the OS calibrated. The filter corrects the rest. */
    CALIBRATED,
    /** The device has no magnetometer. */
    NONE,
}

/**
 * The hard-iron bias that a filter learned before a pause of the sensors. The bias belongs to the
 * phone, not to the orientation frame, so the filter after the pause starts with it.
 */
internal data class LearnedBias(val biasUt: Vector3, val varianceUt2: Double) {
    /** The error of the bias after a pause of [pauseS] seconds: the bias drifts slowly. */
    fun sigmaUt(pauseS: Double): Double =
        sqrt(varianceUt2 + HeadingFilterOptions().biasDriftUt2PerS * pauseS.coerceAtLeast(0.0))

    companion object {
        /** The bias of [filter], with the largest variance of its three components. */
        fun of(filter: HeadingFilter) =
            LearnedBias(
                filter.biasUt,
                (1..3).maxOf { filter.covariance[it * HEADING_FILTER_SIZE + it] },
            )
    }
}

/**
 * The orientation and the heading filter of the core (PLAN.md, section 5.4a). The orientation comes
 * from the game rotation vector, which has no north. The filter estimates the offset from its frame
 * to true north, the hard-iron bias of the magnetometer, and a local disturbance of the field. It
 * takes one magnetometer sample per second, and calibrations such as a sun tap with [apply]. A sun
 * tap also corrects the bias, so the magnetometer does not pull the offset back.
 *
 * The screens draw with [shownOffsetDeg], not with the offset of [estimate]: it glides to each new
 * offset of the filter (see [OffsetGlide]), so the sky does not jump once per second.
 */
class HeadingTracker
internal constructor(
    private val predict: (HeadingFilter, Double) -> HeadingFilter,
    private val update: (HeadingFilter, HeadingMeasurement) -> HeadingFilter,
    /** A filter that knows nothing, with the error of the bias of the magnetometer in µT. */
    private val begin: (Double) -> HeadingFilter = { headingFilterStart(Vector3(), it) },
) {
    constructor() :
        this({ f, dt -> headingFilterPredict(f, dt) }, { f, m -> headingFilterUpdate(f, m) })

    /** The state of the filter before a lock, for "Undo". */
    class Snapshot
    internal constructor(
        internal val filter: HeadingFilter?,
        internal val elapsedS: Double,
        internal val frameEpoch: Int,
        internal val shownOffsetDeg: Double,
    )

    /**
     * Counts the orientation frames. After a change, every stored orientation of the frame before
     * is wrong, so an alignment in progress starts again.
     */
    var frameEpoch by mutableIntStateOf(0)
        private set

    /** The time that the sensors ran, in seconds. */
    private var elapsedS = 0.0

    var deviceToFrame by mutableStateOf<Quaternion?>(null)
        private set

    /** The offset and its variance, for the view. */
    var estimate by mutableStateOf(HeadingEstimate())
        private set

    /** The heading offset for the view: it glides to the offset of [estimate]. */
    var shownOffsetDeg by mutableDoubleStateOf(0.0)
        private set

    /**
     * Runs when the sensors stop. After that, the orientation frame can be a different one (see
     * [restart]), so a screen drops its orientations, for example the taps of an alignment.
     */
    var onStop: () -> Unit = {}

    private val glide = OffsetGlide()

    var frame by mutableStateOf(OrientationFrame.GAME)
        internal set

    var magnetometer by mutableStateOf(MagnetometerKind.RAW)
        internal set

    /** The place, for the declination and the expected field. The screen sets it. */
    var observer: Observer = VIENNA.observer

    private var filter: HeadingFilter? = null
    private var lastOrientationNs = 0L
    private var pendingDtS = 0.0
    private var lastMagnetometerUpdateNs = 0L
    private var learnedBias: LearnedBias? = null
    private var pausedNs = 0L

    /**
     * Prepares a new start of the sensors. The game rotation vector has an arbitrary zero
     * direction, and Android can choose a new one each time the sensor starts. With the old offset,
     * the heading is then wrong by any angle, and the filter is so sure of the old offset that it
     * does not believe the magnetometer. So the offset starts again, also after a sun tap. The bias
     * of the magnetometer stays, so the new offset is good from the first sample.
     */
    internal fun restart() {
        if (lastOrientationNs != 0L) pausedNs = lastOrientationNs
        deviceToFrame = null
        lastOrientationNs = 0L
        pendingDtS = 0.0
        lastMagnetometerUpdateNs = 0L
        // The frame of the rotation vector with the magnetometer is magnetic north, so it stays.
        if (frame == OrientationFrame.MAGNETIC) return
        filter?.let { learnedBias = LearnedBias.of(it) }
        filter = null
        estimate = HeadingEstimate()
        frameEpoch++
    }

    internal fun onOrientation(values: FloatArray, timestampNs: Long) {
        val q = FloatArray(4)
        SensorManager.getQuaternionFromVector(q, values)
        var dt = 0.0
        if (lastOrientationNs != 0L) {
            dt = (timestampNs - lastOrientationNs) / 1e9
            if (dt > 0) {
                pendingDtS += dt
                elapsedS += dt
            }
        }
        lastOrientationNs = timestampNs
        // The prediction needs the core, so it runs at most ten times per second.
        if (pendingDtS >= 0.1) filter?.let { set(predicted(it)) }
        // Until the filter has a first offset, the view shows the offset 0 of the game frame.
        if (filter != null) {
            glide.follow(estimate.offsetDeg, dt)
            shownOffsetDeg = glide.offsetDeg
        }
        deviceToFrame =
            Quaternion(q[0].toDouble(), q[1].toDouble(), q[2].toDouble(), q[3].toDouble())
    }

    /**
     * One magnetometer event. For [MagnetometerKind.RAW], `values[3..5]` is the bias that the OS
     * estimates: it is only the first guess of the filter.
     */
    internal fun onMagnetometer(values: FloatArray, accuracy: Int, timestampNs: Long) {
        val q = deviceToFrame ?: return
        // The disturbance model of the filter assumes about one sample per second.
        if (timestampNs - lastMagnetometerUpdateNs < 1_000_000_000L) return
        lastMagnetometerUpdateNs = timestampNs
        val raw = magnetometer == MagnetometerKind.RAW
        // A calibrated field without an OS calibration has the full bias in it: skip it.
        if (!raw && accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE) return
        val start =
            filter
                ?: if (raw) {
                    val learned = learnedBias
                    val learnedSigma = learned?.sigmaUt((timestampNs - pausedNs) / 1e9)
                    val osBias =
                        Vector3(values[3].toDouble(), values[4].toDouble(), values[5].toDouble())
                    val sigma =
                        if (accuracy >= SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM)
                            RAW_BIAS_SIGMA_UT
                        else UNKNOWN_BIAS_SIGMA_UT
                    if (learned != null && learnedSigma != null && learnedSigma < sigma)
                        headingFilterStart(learned.biasUt, learnedSigma)
                    else headingFilterStart(osBias, sigma)
                } else {
                    headingFilterStart(Vector3(), CALIBRATED_BIAS_SIGMA_UT)
                }
        val field = Vector3(values[0].toDouble(), values[1].toDouble(), values[2].toDouble())
        try {
            set(
                headingFilterUpdateMagnetometer(
                    predicted(start),
                    q,
                    field,
                    observer,
                    System.currentTimeMillis() / 1000.0,
                )
            )
        } catch (_: IllegalArgumentException) {
            // An invalid quaternion or a singular update: skip this sample.
        }
    }

    /** Sets a fixed orientation and heading, for the demo mode of the store screenshots. */
    internal fun fix(q: Quaternion, fixed: HeadingEstimate) {
        deviceToFrame = q
        estimate = fixed
        show(fixed.offsetDeg)
    }

    /**
     * Combines a measurement with the filter, for example from a sun tap. It corrects a wrong lock
     * fully: the filter then starts again. A wrong lock also gives the filter a wrong bias of the
     * magnetometer, and with that bias, the heading would go back to the wrong one in some minutes.
     */
    fun apply(measurement: HeadingMeasurement) {
        val old = filter?.let { predicted(it) }
        pendingDtS = 0.0
        val start =
            old?.takeIf { !it.isWrongFor(measurement) }
                ?: begin(
                    if (magnetometer == MagnetometerKind.CALIBRATED) CALIBRATED_BIAS_SIGMA_UT
                    else UNKNOWN_BIAS_SIGMA_UT
                )
        set(update(start, measurement))
    }

    /** The state now, so [restore] can undo a calibration. */
    fun snapshot(): Snapshot =
        Snapshot(filter?.let { predicted(it) }, elapsedS, frameEpoch, shownOffsetDeg)

    /**
     * Puts the filter back to [snapshot], with the time since then as a prediction step. The view
     * goes back at once: the line of the ridge starts at [shownOffsetDeg], so it must not glide.
     * Nothing changes if the sensors started again after the snapshot, because its offset belongs
     * to an old frame.
     */
    fun restore(snapshot: Snapshot) {
        if (snapshot.frameEpoch != frameEpoch) return
        pendingDtS = 0.0
        val old = snapshot.filter
        if (old == null) {
            filter = null
            estimate = HeadingEstimate()
            show(snapshot.shownOffsetDeg)
            return
        }
        val dt = elapsedS - snapshot.elapsedS
        set(if (dt > 0) predict(old, dt) else old)
        show(estimate.offsetDeg)
    }

    /** Shows an offset without a glide. */
    private fun show(offsetDeg: Double) {
        glide.jump(offsetDeg)
        shownOffsetDeg = glide.offsetDeg
    }

    /** Sets a first state, for the tests. */
    internal fun start(f: HeadingFilter) = set(f)

    /** Lets [seconds] pass without a sensor, for the tests. */
    internal fun pass(seconds: Double) {
        pendingDtS += seconds
        elapsedS += seconds
    }

    private fun predicted(f: HeadingFilter): HeadingFilter {
        val dt = pendingDtS
        pendingDtS = 0.0
        return if (dt > 0) predict(f, dt) else f
    }

    private fun set(f: HeadingFilter) {
        // The first offset of the filter replaces the arbitrary offset 0 at once.
        if (filter == null) show(f.estimate.offsetDeg)
        filter = f
        estimate = f.estimate
    }

    private companion object {
        /** The error of the bias of the OS when the OS says that it is calibrated. */
        const val RAW_BIAS_SIGMA_UT = 10.0
        /** The error of a bias that nobody estimated: a hard-iron bias can be this large. */
        const val UNKNOWN_BIAS_SIGMA_UT = 50.0
        /** The error that is left in a field that the OS calibrated. */
        const val CALIBRATED_BIAS_SIGMA_UT = 5.0
    }
}

/** A fixed orientation and heading in place of the sensors, for example for a demo mode. */
data class FixedHeading(val deviceToEnu: Quaternion, val estimate: HeadingEstimate)

/**
 * Creates a [HeadingTracker] and connects it to the sensors while the activity is started, so the
 * sensors stop in the background. With [fixed] (for example the demo mode of the store
 * screenshots), the tracker has the fixed orientation and heading and no sensors.
 */
@Composable
fun rememberHeadingTracker(fixed: FixedHeading? = null): HeadingTracker {
    val context = LocalContext.current
    val tracker = remember {
        HeadingTracker().apply { fixed?.let { fix(it.deviceToEnu, it.estimate) } }
    }
    LifecycleStartEffect(context, fixed) {
        if (fixed != null) return@LifecycleStartEffect onStopOrDispose {}
        val manager = context.getSystemService(SensorManager::class.java)
        val game = manager?.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
        val rotation = game ?: manager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val raw = manager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD_UNCALIBRATED)
        val magnetometer = raw ?: manager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        tracker.frame =
            when {
                game != null -> OrientationFrame.GAME
                rotation != null -> OrientationFrame.MAGNETIC
                else -> OrientationFrame.NONE
            }
        tracker.magnetometer =
            when {
                raw != null -> MagnetometerKind.RAW
                magnetometer != null -> MagnetometerKind.CALIBRATED
                else -> MagnetometerKind.NONE
            }
        val listener =
            object : SensorEventListener {
                override fun onSensorChanged(event: SensorEvent) {
                    when (event.sensor.type) {
                        Sensor.TYPE_MAGNETIC_FIELD,
                        Sensor.TYPE_MAGNETIC_FIELD_UNCALIBRATED ->
                            // Not every device calls onAccuracyChanged, but each event has it.
                            tracker.onMagnetometer(event.values, event.accuracy, event.timestamp)
                        else -> tracker.onOrientation(event.values, event.timestamp)
                    }
                }

                override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit
            }
        tracker.restart()
        if (manager != null && rotation != null) {
            manager.registerListener(listener, rotation, SensorManager.SENSOR_DELAY_GAME)
            magnetometer?.let {
                manager.registerListener(listener, it, SensorManager.SENSOR_DELAY_UI)
            }
        }
        onStopOrDispose {
            manager?.unregisterListener(listener)
            tracker.onStop()
        }
    }
    return tracker
}
