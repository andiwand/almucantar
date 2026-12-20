package at.stefl.alidade

import android.Manifest
import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.core.content.edit
import androidx.lifecycle.compose.LifecycleResumeEffect
import at.stefl.almucantar.core.Observer
import at.stefl.almucantar.core.Site
import at.stefl.almucantar.shared.BaseMap
import at.stefl.almucantar.shared.BaseMapStore
import at.stefl.almucantar.shared.Geo
import at.stefl.almucantar.shared.LocalSkin
import at.stefl.almucantar.shared.MilkyWay
import at.stefl.almucantar.shared.OnPermissionRead
import at.stefl.almucantar.shared.Skin
import at.stefl.almucantar.shared.deviceLocation
import at.stefl.almucantar.shared.fallbackPlace
import at.stefl.almucantar.shared.rememberLocationPermission
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import kotlin.math.max
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

// The state of alidade and the screens. The start page is the plan as one sentence: what, behind
// what, and from where. The dates follow it at once. Every way ends in the shot: the first-person
// photo from the spot, with the terrain, the landmark, and the subject.

/** A place that the user tapped, with the height of the ground once it is known. */
data class Point(
    val latitudeDeg: Double,
    val longitudeDeg: Double,
    val name: String,
    val groundM: Double?,
    /** The name that the user gave it, for example "Großglockner". */
    val label: String? = null,
) {
    val observer
        get() = Observer(latitudeDeg, longitudeDeg)

    fun site(aboveM: Double): Site? = groundM?.let { Site(latitudeDeg, longitudeDeg, it + aboveM) }
}

const val EYE_HEIGHT_M = 1.6

sealed interface Screen {
    /** The plan as a sentence, and its dates. */
    data object Home : Screen

    /** The kept shots and places. */
    data object Kept : Screen

    data object Landmark : Screen

    data object Spot : Screen

    /** The line of the spots at a moment, or at the next good one. */
    data class Spots(val moment: Double?) : Screen

    data class ShotView(val shot: Shot) : Screen

    data class ShotMapView(val shot: Shot) : Screen

    /**
     * The shot in first person through the camera. It opens at the time [unixUtc] that the user
     * chose, or null for now.
     */
    data class Live(val shot: Shot, val unixUtc: Double? = null) : Screen

    data class EclipseMap(val event: Eclipse) : Screen
}

/**
 * The state of the app: the choices of the user (kept on the disk), and the loaded data. If
 * [persistent] is false (the demo mode of the store screenshots), the model does not read or write
 * the choices.
 */
class Model(context: Context, private val persistent: Boolean = true) {
    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("alidade", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    var plan by mutableStateOf(Plan())
        private set

    /** The open sheet of the sentence. */
    var word by mutableStateOf<Word?>(null)
    var landmark by mutableStateOf<Point?>(null)
    var extraM by mutableIntStateOf(0)
    var spot by mutableStateOf<Point?>(null)

    /** True if the spot is the location of the phone: the sentence says "where I am". */
    var spotIsHere by mutableStateOf(false)

    /**
     * False if the app cannot look for the phone, so it does not know if the spot is still where
     * the user is.
     */
    private var hereIsKnown by mutableStateOf(true)

    /** True if the app says "where I am" and not the name of the place. */
    val showsHere: Boolean
        get() = spotIsHere && hereIsKnown

    /** True while the phone looks for its location after "Use my location". */
    var locating by mutableStateOf(false)
        private set

    /** The days of a plan over the horizon: the first day, or null for now. */
    var fromDay by mutableStateOf<LocalDate?>(null)
    var days by mutableIntStateOf(14)
    /** The map. Without a saved map, it shows the most probable place (see [load]). */
    val map = MapState(0.0, 0.0, 2.0)

    /** True while the map shows a guessed place and the user has chosen no place yet. */
    private var mapGuessed = false

    var baseMap by mutableStateOf<BaseMap?>(null)
    var sky by mutableStateOf<Sky?>(null)

    val stack = mutableStateListOf<Screen>(Screen.Home)

    /** The time of the demo mode, or null for the clock of the device. */
    var clockUtc by mutableStateOf<Double?>(null)

    /** Now, in seconds since 1970. All screens take the time from here. */
    fun now(): Double = clockUtc ?: (System.currentTimeMillis() / 1000.0)

    /** The day of [now] in [zone]. */
    fun today(zone: ZoneId): LocalDate =
        Instant.ofEpochSecond(now().toLong()).atZone(zone).toLocalDate()

    /**
     * The results of the searches (the dates, the moments, the shots of a place, the eclipses), so
     * "back" from a shot shows them at once. A result that uses the time "now" is kept one hour.
     */
    val results = ResultCache(48, 3600.0, ::now)

    /** The frames of the small photos of the contact sheets, for the same reason. */
    val frames = ResultCache(240, 3600.0, ::now)

    /** The favorite places, the newest first. */
    val favoritePlaces = mutableStateListOf<Point>()

    /** The favorite shots, the newest first. */
    val favoriteShots = mutableStateListOf<Shot>()

    /** False until [loadData] has read the favorites, so a change cannot overwrite them. */
    var favoritesLoaded by mutableStateOf(false)
        private set

    /** The progress of the horizons that are in work: the bands that are ready, by key. */
    val progress = mutableStateMapOf<String, Int>()
    private val horizons = mutableMapOf<String, Deferred<Horizon>>()

    init {
        if (!load() && persistent) {
            // No saved map: the main city of the time zone or of the country of the device. The
            // location of the phone replaces it (centerOnDevice).
            map.center(fallbackPlace(app).observer, 9.0)
            mapGuessed = true
        }
    }

    /**
     * Moves a guessed map to the location of the phone (the last known one first), if the user has
     * chosen no place yet.
     */
    suspend fun centerOnDevice() {
        if (!mapGuessed) return
        val at = deviceLocation(app)?.observer ?: return
        if (mapGuessed && spot == null && landmark == null) {
            map.center(at, 11.0)
            save()
        }
        mapGuessed = false
    }

    fun go(screen: Screen) {
        stack += screen
    }

    fun back() {
        if (stack.size > 1) stack.removeAt(stack.lastIndex)
    }

    fun home() {
        stack.clear()
        stack += Screen.Home
    }

    /** Changes the plan. [changed] is the word that the user changed. */
    fun change(changed: Word, next: Plan) {
        // A request for the location that is not done yet does not replace a new choice.
        if (changed == Word.FROM) locating = false
        plan = settle(next, changed)
        save()
    }

    /**
     * Sets the spot and loads its height. With [chosen], the user wants this spot, else the app
     * follows the phone, and the plan stays.
     */
    fun setSpot(at: Observer, name: String, here: Boolean = false, chosen: Boolean = true) {
        if (chosen) locating = false
        spot = Point(at.latitudeDeg, at.longitudeDeg, name, null)
        spotIsHere = here
        if (here) hereIsKnown = true
        mapGuessed = false
        plan = planAtSpot(plan, chosen)
        save()
        scope.launch(Dispatchers.Main) { loadGrounds() }
    }

    fun setLandmark(at: Observer, name: String) {
        landmark = Point(at.latitudeDeg, at.longitudeDeg, name, null)
        save()
        scope.launch(Dispatchers.Main) { loadGrounds() }
    }

    /** True if the height of the spot or of the landmark did not load. */
    var groundsFailed by mutableStateOf(false)
        private set

    /** Loads the heights that are missing. */
    suspend fun loadGrounds() {
        groundsFailed = false
        var failed = false
        landmark?.let { p ->
            if (p.groundM == null) {
                val g = ground(p.observer)
                if (landmark?.observer == p.observer) landmark = landmark?.copy(groundM = g)
                failed = g == null
            }
        }
        spot?.let { p ->
            if (p.groundM == null) {
                val g = ground(p.observer)
                if (spot?.observer == p.observer) spot = spot?.copy(groundM = g)
                failed = failed || g == null
            }
        }
        groundsFailed = failed
        save()
    }

    /**
     * The location of the phone becomes the spot. Returns false if there is none, and null if the
     * user chose another spot during the search.
     */
    suspend fun useDevice(): Boolean? {
        locating = true
        val at =
            try {
                deviceLocation(app, MAX_LOCATION_AGE_S)?.observer
            } catch (e: CancellationException) {
                locating = false
                throw e
            }
        if (!locating) return null
        locating = false
        if (at == null) return false
        map.center(at, max(map.zoom, 11.0))
        setSpot(at, nameNear(at), here = true)
        return true
    }

    /**
     * "Where I am" follows the phone: at the start and when the app comes back, the spot is where
     * the phone is. If the app cannot look ([allowed] is false, or there is no location), the
     * sentence has the name of the place.
     */
    suspend fun followDevice(allowed: Boolean) {
        val last = spot?.observer
        if (!spotIsHere || last == null) return
        val phone = if (allowed) deviceLocation(app, MAX_LOCATION_AGE_S) else null
        // The user can choose another spot during the search.
        if (!spotIsHere || spot?.observer != last) return
        hereIsKnown = phone != null
        val at = phone?.observer ?: return
        if (!atSpot(Geo.distanceM(at, last), phone.accuracyM))
            setSpot(at, nameNear(at), here = true, chosen = false)
    }

    /** Opens a kept place: what is over its horizon. */
    fun openPlace(p: Point) {
        locating = false
        spot = p
        spotIsHere = false
        change(
            Word.BEHIND,
            plan.copy(
                what = if (plan.what == What.ECLIPSE) What.ALL else plan.what,
                behindLandmark = false,
                wherever = false,
            ),
        )
        home()
        if (p.groundM == null) scope.launch(Dispatchers.Main) { loadGrounds() }
    }

    fun isFavorite(p: Point) = favoritePlaces.any { placeKey(it) == placeKey(p) }

    fun isFavorite(s: Shot) = favoriteShots.any { shotKey(it) == shotKey(s) }

    fun toggleFavorite(p: Point) {
        if (!favoritesLoaded) return
        val key = placeKey(p)
        if (!favoritePlaces.removeAll { placeKey(it) == key }) favoritePlaces.add(0, p)
        saveFavorites()
    }

    fun toggleFavorite(s: Shot) {
        if (!favoritesLoaded) return
        val key = shotKey(s)
        if (!favoriteShots.removeAll { shotKey(it) == key }) favoriteShots.add(0, s)
        saveFavorites()
    }

    private fun saveFavorites() {
        if (!persistent) return
        val text = favoritesJson(favoritePlaces, favoriteShots)
        prefs.edit { putString(FAVORITES_KEY, text) }
    }

    /** The landmark in the sentence. */
    val landmarkWord: String
        get() {
            val l = landmark ?: return "a landmark"
            return l.label ?: if (l.name.isEmpty()) "my landmark" else "the landmark near ${l.name}"
        }

    /** The name of the landmark in a shot. */
    val landmarkTitle: String
        get() {
            val l = landmark ?: return "Landmark"
            return l.label ?: if (l.name.isEmpty()) "Landmark" else "Landmark near ${l.name}"
        }

    /** The spot in the sentence. */
    val spotWord: String
        get() {
            val s = spot
            return when {
                s == null -> "where?"
                showsHere -> "where I am"
                s.name.isEmpty() -> "my spot"
                else -> "near ${s.name}"
            }
        }

    /** The time zone of a place: all dates and times of a shot use the zone of its spot. */
    fun zoneAt(at: Observer?): ZoneId =
        at?.let { baseMap?.timeZoneAt(it, ZoneId.systemDefault()) } ?: ZoneId.systemDefault()

    fun nameNear(at: Observer): String = baseMap?.nearest(at)?.name ?: ""

    private fun key(at: Observer) = "%.5f,%.5f".format(Locale.ROOT, at.latitudeDeg, at.longitudeDeg)

    /** The horizon of a place, calculated once. [progress] shows the bands that are ready. */
    suspend fun horizon(at: Observer): Horizon {
        val k = key(at)
        val job =
            synchronized(horizons) {
                horizons.getOrPut(k) {
                    scope.async {
                        computeHorizon(app, at) { done, _ ->
                            scope.launch(Dispatchers.Main) { progress[k] = done }
                        }
                    }
                }
            }
        return try {
            job.await()
        } catch (e: Exception) {
            // A failed job goes, so the next call tries again. A cancelled caller keeps the job.
            if (job.isCompleted) synchronized(horizons) { horizons.remove(k, job) }
            throw e
        }
    }

    fun progressOf(at: Observer): Int = progress[key(at)] ?: 0

    /** The horizon of a place if it is already calculated, else null. It does not wait. */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun horizonIfReady(at: Observer): Horizon? {
        val job = synchronized(horizons) { horizons[key(at)] } ?: return null
        return if (
            job.isCompleted && !job.isCancelled && job.getCompletionExceptionOrNull() == null
        )
            job.getCompleted()
        else null
    }

    /** The ground at a point, from the terrain tiles; null offline. */
    suspend fun ground(at: Observer): Double? = withContext(Dispatchers.IO) { groundAt(app, at) }

    suspend fun summit(at: Observer, radiusM: Double): Observer? =
        withContext(Dispatchers.IO) { summitNear(app, at, radiusM) }

    suspend fun loadData() {
        withContext(Dispatchers.IO) {
            val stars =
                try {
                    Stars.decode(
                        app.assets.open("stars.json").bufferedReader().use { it.readText() }
                    )
                } catch (_: Exception) {
                    null
                }
            val milkyWay = MilkyWay.create()
            val map = BaseMapStore.load(app)
            // An eclipse in a favorite shot needs the core, so the favorites load here.
            val favorites =
                if (persistent) prefs.getString(FAVORITES_KEY, null)?.let(::favoritesOf) else null
            withContext(Dispatchers.Main) {
                sky = Sky(stars, milkyWay)
                baseMap = map
                favorites?.let {
                    favoritePlaces.addAll(it.places)
                    favoriteShots.addAll(it.shots)
                }
                favoritesLoaded = true
            }
        }
        // The heights of the saved points come back once their tiles are on the disk.
        loadGrounds()
    }

    fun save() {
        if (!persistent) return
        val json =
            JSONObject().apply {
                put("what", plan.what.name)
                put("subject", plan.subject.name)
                put("behindLandmark", plan.behindLandmark)
                put("wherever", plan.wherever)
                put("spotIsHere", spotIsHere)
                landmark?.let { put("landmark", pointJson(it)) }
                put("extraM", extraM)
                spot?.let { put("spot", pointJson(it)) }
                put("lat", map.latitudeDeg)
                put("lon", map.longitudeDeg)
                put("zoom", map.zoom)
                fromDay?.let { put("fromDay", it.toString()) }
                put("days", days)
            }
        prefs.edit { putString(STATE_KEY, json.toString()) }
    }

    /** Reads the saved choices. Returns false if there are none. */
    private fun load(): Boolean {
        if (!persistent) return false
        val text = prefs.getString(STATE_KEY, null) ?: return false
        return try {
            val json = JSONObject(text)
            landmark = json.optJSONObject("landmark")?.let(::pointOf)
            extraM = json.optInt("extraM", 0)
            spot = json.optJSONObject("spot")?.let(::pointOf)
            map.center(
                Observer(json.getDouble("lat"), json.getDouble("lon")),
                json.getDouble("zoom"),
            )
            fromDay = json.optString("fromDay").takeIf { it.isNotEmpty() }?.let(LocalDate::parse)
            days = json.optInt("days", 14)
            spotIsHere = json.optBoolean("spotIsHere")
            // The versions before 0.5.0 had no sentence: a landmark was the way through the app.
            val behind = json.optBoolean("behindLandmark", landmark != null)
            plan =
                Plan(
                    What.valueOf(
                        json.optString("what", if (behind) What.SUBJECT.name else What.ALL.name)
                    ),
                    SubjectId.valueOf(json.optString("subject", "MOON")),
                    behind,
                    json.optBoolean("wherever"),
                )
            true
        } catch (_: Exception) {
            // A damaged entry: start again.
            false
        }
    }

    private companion object {
        const val STATE_KEY = "state-v1"
        const val FAVORITES_KEY = "favorites-v1"
    }
}

/** The colors of the controls of alidade: the dusk of its logo, and serif titles. */
val AlidadeSkin =
    Skin(
        glass = Color(0xE01C1530),
        sheet = Color(0xFF32264A),
        ink = Shade.ink,
        soft = Shade.inkSoft,
        accent = Shade.accent,
        onAccent = Shade.onAccent,
        titleFont = FontFamily.Serif,
    )

/** The location of the phone for the screens. */
class Here(
    /** True if the user allowed the location. */
    val allowed: Boolean,
    /** What went wrong, for the user. */
    val message: String?,
    /** Makes the location the spot. The app asks for the permission at this tap, not before. */
    val use: () -> Unit,
    /** Counts the locations that became the spot after [use]. */
    val found: Int,
    /** Asks for the location without a change of the spot, for the live view. */
    val ask: () -> Unit,
    /** Changes with each answer to [ask], so a screen looks for the location again. */
    val asked: Int,
    /** True if the user did not allow the location after [ask]. */
    val refused: Boolean,
)

@Composable
fun AlidadeApp(locationAllowed: Boolean, scene: ScreenshotScene? = null) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // The demo mode of the store screenshots: a fixed time and a fixed stack of screens.
    val model = remember { Model(context, persistent = scene == null).also { scene?.apply(it) } }
    var allowed by remember { mutableStateOf(locationAllowed) }
    var message by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        model.loadData()
        if (allowed && scene == null) model.centerOnDevice()
    }
    var resumes by remember { mutableIntStateOf(0) }
    LifecycleResumeEffect(Unit) {
        resumes++
        onPauseOrDispose {}
    }
    // After the load, because the name of the place comes from the base map.
    LaunchedEffect(resumes, model.favoritesLoaded, allowed) {
        if (scene == null && model.favoritesLoaded) model.followDevice(allowed)
    }
    // A new choice makes an old message wrong.
    LaunchedEffect(model.spot?.observer, model.plan) { message = null }
    var found by remember { mutableIntStateOf(0) }
    val use = rememberLocationPermission { granted ->
        allowed = granted
        if (!granted) message = "No access to the location. Choose a place instead."
        else if (!model.locating) {
            message = null
            scope.launch {
                when (model.useDevice()) {
                    true -> found++
                    false -> message = "The phone has no location now. Choose a place instead."
                    null -> {}
                }
            }
        }
    }
    var asked by remember { mutableIntStateOf(0) }
    var refused by remember { mutableStateOf(false) }
    val ask = rememberLocationPermission { granted ->
        allowed = granted
        refused = !granted
        asked++
    }
    // The user can also change the permission in the settings of Android.
    OnPermissionRead(Manifest.permission.ACCESS_COARSE_LOCATION) { allowed = it }
    val here = Here(allowed && scene == null, message, use, found, ask, asked, refused)
    val screen = model.stack.last()
    BackHandler(enabled = model.stack.size > 1) { model.back() }
    // Each screen of the stack keeps its saved state (for example the scroll position of a list)
    // while a screen on top of it is open. The state goes with the screen.
    val states = rememberSaveableStateHolder()
    val keys = model.stack.mapIndexed { i, s -> stateKey(i, s) }
    val known = remember { mutableSetOf<String>() }
    LaunchedEffect(keys) {
        for (k in known - keys.toSet()) states.removeState(k)
        known.clear()
        known += keys
    }
    CompositionLocalProvider(LocalSkin provides AlidadeSkin) {
        ShotTheme {
            Box(Modifier.fillMaxSize().background(Shade.paper)) {
                states.SaveableStateProvider(keys.last()) { ScreenOf(model, screen, here, scene) }
            }
        }
    }
}

/** The key of the saved state of the screen at [index] of the stack. */
private fun stateKey(index: Int, screen: Screen) = "$index:${screen.hashCode()}"

@Composable
private fun ScreenOf(model: Model, screen: Screen, here: Here, scene: ScreenshotScene?) {
    when (screen) {
        Screen.Home ->
            // Each shot needs a spot, so the first start asks for it.
            if (model.spot == null && !model.plan.wherever) StartScreen(model, here)
            else HomeScreen(model, here)
        Screen.Kept -> KeptScreen(model)
        Screen.Landmark -> LandmarkScreen(model)
        Screen.Spot -> SpotScreen(model, here)
        is Screen.Spots -> SpotsScreen(model, screen.moment)
        is Screen.ShotView -> ShotScreen(model, screen.shot, here)
        is Screen.ShotMapView -> ShotMapScreen(model, screen.shot)
        is Screen.Live -> LiveScreen(model, screen.shot, screen.unixUtc, here, scene?.live)
        is Screen.EclipseMap -> EclipseScreen(model, screen.event)
    }
}
