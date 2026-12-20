package at.stefl.almucantar.shared

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.location.LocationRequest
import android.os.Build
import android.os.CancellationSignal
import android.os.SystemClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import androidx.core.location.LocationManagerCompat
import androidx.core.util.Consumer
import at.stefl.almucantar.core.Observer
import java.time.ZoneId
import java.util.Locale
import kotlin.coroutines.resume
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.lastOrNull
import kotlinx.coroutines.suspendCancellableCoroutine

/** Where the place comes from. */
enum class PlaceSource {
    /** The location of the device, with its accuracy. */
    DEVICE,
    /**
     * A place that the user dropped on the map or found in the search. It stays until the user
     * chooses "Use my location".
     */
    MANUAL,
    /** The device location of an earlier start of the app, until a new location arrives. */
    LAST,
    /** The main city of the device time zone. The error can be hundreds of kilometres. */
    TIME_ZONE,
    /**
     * Nothing is known: the time zone and the country of the device are not in the table. The app
     * uses the meridian of the offset of the time zone, at the equator.
     */
    DEFAULT,
}

/** The place of the user. */
data class Place(
    val observer: Observer,
    val source: PlaceSource,
    /** The accuracy of a device location in metres (68 %), if the device gives it. */
    val accuracyM: Double? = null,
    /** The nearest town, if it is known. */
    val name: String? = null,
    /**
     * The time zone of the place. Null is the time zone of the device: a device location is where
     * the device is, so its time zone is the zone of the device.
     */
    val zone: ZoneId? = null,
) {
    /**
     * True if the user is at this place or chose it, so the terrain of the place is useful. The
     * city of the time zone and the default place can be far away from the user.
     */
    val isKnown: Boolean
        get() =
            source == PlaceSource.DEVICE ||
                source == PlaceSource.MANUAL ||
                source == PlaceSource.LAST
}

/** Vienna, for the scenes of the demo modes. It is not a fallback. */
val VIENNA = Place(Observer(48.2082, 16.3738), PlaceSource.DEFAULT, name = "Vienna")

/**
 * The most probable place without a location: the main city of the time zone of the device, else
 * the main city of the country of the locale, else the meridian of the offset of the time zone. The
 * time zone comes first, because it tells where the device is, and the locale tells only the
 * language and the region that the user chose.
 */
fun fallbackPlace(context: Context, zone: ZoneId = ZoneId.systemDefault()): Place {
    TimeZonePlaces.find(context, zone.id)?.let {
        return Place(it.observer, PlaceSource.TIME_ZONE, name = it.city)
    }
    val offset = zone.rules.getOffset(java.time.Instant.now()).totalSeconds
    val country = localeCountry()
    if (country.isNotEmpty()) {
        TimeZonePlaces.findCountry(context, country, offset)?.let {
            return Place(it.observer, PlaceSource.TIME_ZONE, name = it.city)
        }
    }
    return Place(Observer(0.0, (offset / 240.0).coerceIn(-180.0, 180.0)), PlaceSource.DEFAULT)
}

/** The country of the locale, also the likely one of a locale without a country ("de" is DE). */
private fun localeCountry(): String =
    try {
        android.icu.util.ULocale.addLikelySubtags(
                android.icu.util.ULocale.forLocale(java.util.Locale.getDefault())
            )
            .country
    } catch (_: RuntimeException) {
        java.util.Locale.getDefault().country
    }

/**
 * The last place in the shared preferences, so the app starts at that place also offline and
 * without the location permission. The store keeps the zone also for a device location, because the
 * device can be in another zone at the next start.
 */
object PlaceStore {
    private const val PREFERENCES = "place"

    fun save(context: Context, place: Place, deviceZone: ZoneId) {
        if (!place.isKnown) return
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit {
            putString("latitude", place.observer.latitudeDeg.toString())
            putString("longitude", place.observer.longitudeDeg.toString())
            putString("name", place.name)
            putString("accuracy", place.accuracyM?.toString())
            putString("zone", (place.zone ?: deviceZone).id)
            putBoolean("manual", place.source == PlaceSource.MANUAL)
        }
    }

    /** The stored place: [PlaceSource.MANUAL], or [PlaceSource.LAST] for a device location. */
    fun load(context: Context): Place? {
        val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        val latitude = preferences.getString("latitude", null)?.toDoubleOrNull() ?: return null
        val longitude = preferences.getString("longitude", null)?.toDoubleOrNull() ?: return null
        if (latitude !in -90.0..90.0 || longitude !in -180.0..180.0) return null
        return Place(
            Observer(latitude, longitude),
            if (preferences.getBoolean("manual", false)) PlaceSource.MANUAL else PlaceSource.LAST,
            preferences.getString("accuracy", null)?.toDoubleOrNull(),
            preferences.getString("name", null),
            zoneOrNull(preferences.getString("zone", null)),
        )
    }
}

/** The place, and the actions of the place panel. */
class PlaceState(initial: Place) {
    var place by mutableStateOf(initial)
        internal set

    /** True after "Use my location": the next device location replaces also a manual place. */
    internal var wantsDevice by mutableStateOf(false)

    /** True while the device looks for its location after "Use my location". */
    val locating: Boolean
        get() = wantsDevice

    /** Counts the requests of "Use my location", so each one asks for a new location. */
    internal var deviceRequests by mutableIntStateOf(0)

    /** Uses a place that the user dropped. A device location does not replace it. */
    fun drop(observer: Observer, name: String, zone: ZoneId) {
        // A request of "Use my location" that is not done yet does not replace this place.
        wantsDevice = false
        place = Place(observer, PlaceSource.MANUAL, name = name, zone = zone)
    }

    /** Uses the device location again ("Use my location"). */
    fun useDevice() {
        wantsDevice = true
        deviceRequests++
    }
}

/**
 * Gives the place of the user. The core needs the place only to about 1 km (PLAN.md, section 2), so
 * the approximate location is sufficient for it; the ridge and the landmarks of the alignment need
 * the precise one. The app starts with the last place. Without it, the place is the city of the
 * time zone. A device location replaces them, but not a place that the user dropped. The name comes
 * from the offline base map ("near" its nearest place). If [persistent] is false (the demo mode),
 * the app does not read or write the last place.
 */
@Composable
fun rememberPlace(
    locationGranted: Boolean,
    deviceZone: ZoneId,
    persistent: Boolean,
    onMessage: (String) -> Unit,
): PlaceState {
    val context = LocalContext.current
    val state = remember {
        PlaceState(
            (if (persistent) PlaceStore.load(context) else null)
                ?: fallbackPlace(context, deviceZone)
        )
    }
    val message by rememberUpdatedState(onMessage)
    // A new time zone gives a new fallback city, but a known place stays.
    LaunchedEffect(deviceZone) {
        if (!state.place.isKnown) state.place = fallbackPlace(context, deviceZone)
    }
    LaunchedEffect(state.place, persistent) {
        if (persistent) PlaceStore.save(context, state.place, deviceZone)
    }
    LaunchedEffect(locationGranted, state.deviceRequests) {
        if (!locationGranted || !hasLocationPermission(context)) {
            if (state.wantsDevice) {
                state.wantsDevice = false
                message("No access to the location. Choose a place instead.")
            }
            return@LaunchedEffect
        }
        suspend fun use(location: Location) {
            // A place that the user dropped stays, until the user asks for the device location.
            if (state.place.source == PlaceSource.MANUAL && !state.wantsDevice) return
            state.wantsDevice = false
            val observer = Observer(location.latitude, location.longitude)
            val accuracy = if (location.hasAccuracy()) location.accuracy.toDouble() else null
            state.place = Place(observer, PlaceSource.DEVICE, accuracy)
            townName(context, observer)?.let {
                if (state.place.observer == observer) state.place = state.place.copy(name = it)
            }
        }
        // The last known location comes at once, but it can be old. So the app shows it first,
        // and a current location replaces it when it arrives.
        val last = lastKnownLocation(context)
        last?.let { use(it) }
        var found = last != null
        currentLocations(context).collect {
            found = true
            use(it)
        }
        if (!found && state.wantsDevice) {
            state.wantsDevice = false
            message("No location found. Try again, or choose a place.")
        }
    }
    return state
}

/**
 * The location of the device with its accuracy: the last known location if it is at most [maxAgeS]
 * old, else one current location, else the old one. Null without the permission or without an
 * enabled provider.
 */
suspend fun deviceLocation(context: Context, maxAgeS: Double = Double.MAX_VALUE): Place? {
    val last = lastKnownLocation(context)
    val age = last?.let { (SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos) / 1e9 }
    val fresh = last?.takeIf {
        // Any location that is there at once, or a new and good one.
        maxAgeS == Double.MAX_VALUE || (age != null && age <= maxAgeS && isGoodEnough(context, it))
    }
    val location = fresh ?: currentLocations(context).lastOrNull() ?: last
    return location?.let {
        Place(
            Observer(it.latitude, it.longitude),
            PlaceSource.DEVICE,
            if (it.hasAccuracy()) it.accuracy.toDouble() else null,
        )
    }
}

/** The enabled location providers, the best first. */
private fun providers(manager: LocationManager): List<String> = buildList {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) add(LocationManager.FUSED_PROVIDER)
    add(LocationManager.NETWORK_PROVIDER)
    add(LocationManager.GPS_PROVIDER)
}
    .filter { manager.isProviderEnabled(it) }

/** The newest last known location, or null. */
private fun lastKnownLocation(context: Context): Location? {
    val manager = context.getSystemService(LocationManager::class.java) ?: return null
    return try {
        providers(manager).mapNotNull { manager.getLastKnownLocation(it) }.maxByOrNull { it.time }
    } catch (_: SecurityException) {
        // The user can remove the permission at any time. Then the fallback stays.
        null
    }
}

/** An error below this is good for the ridge and for "you are at the spot". */
private const val GOOD_ACCURACY_M = 100f

/** How long the app waits for one current location. */
private const val CURRENT_LOCATION_MS = 30_000L

/** True if a better location is not possible or not useful. */
private fun isGoodEnough(context: Context, location: Location) =
    !hasPreciseLocationPermission(context) ||
        (location.hasAccuracy() && location.accuracy <= GOOD_ACCURACY_M)

/**
 * The current location from the best enabled provider. If the user allows the precise location and
 * the first one is not good, the satellites give a second one, if it is better. That can take half
 * a minute, so the first one comes at once.
 */
private fun currentLocations(context: Context): Flow<Location> = flow {
    val manager = context.getSystemService(LocationManager::class.java) ?: return@flow
    val provider = providers(manager).firstOrNull() ?: return@flow
    val first = currentLocation(context, manager, provider)
    first?.let { emit(it) }
    if (first != null && isGoodEnough(context, first)) return@flow
    if (!hasPreciseLocationPermission(context) || provider == LocationManager.GPS_PROVIDER)
        return@flow
    if (!manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) return@flow
    val second = currentLocation(context, manager, LocationManager.GPS_PROVIDER) ?: return@flow
    val better =
        first == null ||
            !first.hasAccuracy() ||
            (second.hasAccuracy() && second.accuracy < first.accuracy)
    if (better) emit(second)
}

/** One current location from [provider], or null. */
private suspend fun currentLocation(
    context: Context,
    manager: LocationManager,
    provider: String,
): Location? =
    try {
        suspendCancellableCoroutine { continuation ->
            val cancel = CancellationSignal()
            continuation.invokeOnCancellation { cancel.cancel() }
            val executor = ContextCompat.getMainExecutor(context)
            val take = Consumer<Location?> { if (continuation.isActive) continuation.resume(it) }
            if (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    hasPreciseLocationPermission(context)
            ) {
                // The default quality of the fused provider does not use the satellites, and far
                // from a town it can find nothing.
                val request =
                    LocationRequest.Builder(0)
                        .setQuality(LocationRequest.QUALITY_HIGH_ACCURACY)
                        .setDurationMillis(CURRENT_LOCATION_MS)
                        .build()
                manager.getCurrentLocation(provider, request, cancel, executor) { take.accept(it) }
            } else
                LocationManagerCompat.getCurrentLocation(manager, provider, cancel, executor, take)
        }
    } catch (_: SecurityException) {
        null
    }

/**
 * The name of a device location: "near" the nearest place of the offline base map, or null. The app
 * does not use the geocoder of the device, because the geocoder sends the location to its provider.
 */
private suspend fun townName(context: Context, observer: Observer): String? =
    BaseMapStore.load(context)?.nearest(observer)?.let { "near ${it.name}" }

/** True with the approximate or the precise location. */
internal fun hasLocationPermission(context: Context) =
    hasPreciseLocationPermission(context) ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

internal fun hasPreciseLocationPermission(context: Context) =
    ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED
