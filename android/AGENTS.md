# AGENTS.md — the Android apps

One Gradle project for all Android apps of the repository (PLAN.md 14). The modules:

| Module | What |
|---|---|
| `shared/` | An Android library with the code that the apps share: the place and the offline base map, the maps, the terrain and its cache, the camera, the heading tracker, the line-up, the controls, the moon phase, the sun detector, and the drawing helpers. Package `at.stefl.almucantar.shared`. |
| `sonnseite/` | The app sonnseite (`at.stefl.sonnseite`): the sky view, the settings, and the demo mode. |
| `sternstunde/` | The app sternstunde (`at.stefl.sternstunde`, PLAN.md 14.2): the stars, the constellations, the planets, the moon, and the Milky Way over the terrain. |
| `alidade/` | The app alidade (`at.stefl.alidade`, PLAN.md 14.1), the photo planner: the shot in first person from a spot, behind a landmark, from a place, or of an eclipse. The PWA `web/alidade/app/` is the reference. |

The modules use the AAR `at.stefl.almucantar:core-android` from source: `settings.gradle.kts`
includes `../core/android` as a composite build. The apps contain no C++ and no JNI code. Read
[`../core/android/AGENTS.md`](../core/android/AGENTS.md) for the API of the AAR.

A new app is a new application module next to `sonnseite/`, with
`implementation(project(":shared"))`. Code goes to `shared/` when a second app needs it, not
before.

## Layout

In each table, `.../` is the Kotlin package directory of the module, for example
`shared/src/main/kotlin/at/stefl/almucantar/shared/`.

### `shared/`

| Path | What |
|---|---|
| `.../HeadingTracker.kt` | The game rotation vector, the magnetometer (once per second), and the heading filter of the core. `apply()` takes a calibration, for example a sun tap, and corrects a wrong lock fully: it starts a new filter (`isWrongFor`). The screens draw with `shownOffsetDeg`, not with `estimate.offsetDeg`. Each start of the sensors can have a new orientation frame, so `restart()` drops the offset and keeps the bias of the magnetometer, and `onStop` tells the screen to drop an alignment in progress. |
| `.../AimHold.kt` | The hold of an alignment, the rules of section 1 of `design/2026-12-20-implementation.md`: each frame gives the true and the measured direction, and 1.5 s of good frames give one measurement for the heading filter. It has no clock and no sensors. The same rules are on iOS and on the web. Tested in `shared/src/test/`, as the next three files. |
| `.../AimEntry.kt` | Which frames can start a hold: a detected sun or moon, else only after the tap "It's in the ring", which is good for one hold. After an undo, a detected body must leave the ring one time. |
| `.../AimAttempt.kt` | One attempt of an alignment: the hold with its entry. `aimRuns` stops it after a lock and behind the map of the landmarks, and `aimChoice` keeps the target of a lock. Tested in `shared/src/test/`. |
| `.../AimTarget.kt` | The targets that work now, in their order: the sun, the moon, a star or a planet, the ridge, a landmark. |
| `.../AimText.kt` | The texts of the alignment, the table of the same design file. The message with the sun has the warning "Look at the screen, not at the sun" in each state until the lock. |
| `.../LineUp.kt` | The screen of the alignment, the same in the three apps: the ring, the message, the buttons, the drag of the ridge, and "Undo" (a snapshot of the heading tracker). An app gives it only its stars and the drawing of its sky. `LineUpDemo` is a fixed state for the demo modes. |
| `.../CameraSky.kt` | What the screens over the camera share: the views (with and without the lens correction), the camera image, and the sun or the moon in it (`SunTrack`). |
| `.../LensScreen.kt` | The lens check of the settings ("Camera lens"), with the taps on the sun, the moon, or a star. It is also the old alignment. |
| `.../CompassTrust.kt` | When the compass button is yellow (above 5°, until below 3°), the error in words (minutes of the sun or degrees), and directions in words. Tested in `shared/src/test/`. |
| `.../CompassButton.kt` | The compass button, yellow with "Line up" and the error, or quiet. |
| `.../Skin.kt` | The look of the redesign: `Skin` (the colors of an app, in `LocalSkin`), the round buttons, the dock, the texts with a fixed slot (`SlotText`, `NowButton`), the controls at the top (`TopBar`: the place, the compass, the gear), the sheets with their rows and switches, the message `Note`, and `rememberPermission`, which asks for a permission only after a tap. |
| `.../Strip.kt` | An adjustable strip (time, year, focal length): the drag, the keys, and the actions of a screen reader. The app draws its content. |
| `.../PlaceSheet.kt` | The sheet of the place (the settings are behind the gear), and `FirstStart` ("Where are you?"). |
| `.../OffsetGlide.kt` | The shown heading offset: it glides to each new offset of the filter (0.4 s), so the sky does not jump once per second. Tested in `shared/src/test/`. |
| `.../SkyDrawing.kt` | Drawing helpers: upright labels, the arrow at the screen border, dashed lines. |
| `.../MapPicker.kt` | A small OpenStreetMap tile map to pick a landmark. It follows the OSM tile policy: a User-Agent that names the app, the attribution, and tiles in memory only. It needs the network. `OsmTiles` (the tiles in memory of the process) and the Web Mercator functions are public, so the map of alidade uses them too. |
| `.../BaseMap.kt` | The offline base map (`assets/basemap/basemap.json`, Natural Earth): a small JSON reader for its format, the Web Mercator functions, the search of the places (without accents, the largest first), the nearest place, and the time zone of a dropped place. Pure Kotlin, tested in `shared/src/test/` with the real asset. |
| `.../PlacePanel.kt` | The place panel: the search and the Natural Earth map (move, zoom, tap to drop the place), and "Use my location". It works offline. `BaseMapStore` decodes the asset once, when the panel opens. |
| `.../Geo.kt` | Bearing and distance on a sphere. |
| `.../SunDetector.kt` | Finds saturated regions in the Y plane of a camera frame. Pure Kotlin, tested in `shared/src/test/`. `CameraPreview.kt` runs it in an `ImageAnalysis` and maps the regions to the view with sensorToView * (sensorToBuffer)^-1. |
| `.../SunTrack.kt` | The sun in the camera image over time, for the box of sonnseite: it stays on one region of `SunDetector`, smooths it, and has a hysteresis, so the box does not flicker. Tested in `shared/src/test/`. The same rules are in `ios/Shared/SunTrack.swift`. |
| `.../Location.kt` | The place: the device location (the precise or the approximate one, `rememberLocationPermission` in `Skin.kt` asks for both), a place that the user dropped (manual), the last place (`PlaceStore`, in the shared preferences), else the most probable place (`fallbackPlace`): the main city of the device time zone, else the main city of the country of the locale, else the meridian of the offset of the time zone at the equator. There is no fixed default place. The name of a device location is "near" the nearest place of the offline base map; the app does not use the geocoder, because it sends the location to its provider. `deviceLocation()` gives one location of the device with its accuracy, for an app with its own place (alidade). |
| `.../TimeZonePlaces.kt` | Reads `zone.tab` (IANA, public domain; `assets/tzdata/` at the root, an assets directory in `shared/build.gradle.kts`): the main city of a time zone, and of a country (the zone with the offset of the device first). The PWAs read the same file. Tested in `shared/src/test/` with the real file. |
| `.../CameraPreview.kt` | The CameraX preview. It switches the distortion correction off, reads the Camera2 calibration and the lens values of each frame (a session capture callback), and gives the camera model after each change of the sensor-to-view transform. `tintable = true` draws the preview inside the view, so a tint over it (the red light of sternstunde) also tints the image. |
| `.../CameraCalibration.kt` | Converts the Camera2 calibration and `PreviewView.getSensorToViewTransform()` to a `Camera` in view pixels. `withFrame` takes the lens values of a frame (`FrameLens`). Pure Kotlin, tested in `shared/src/test/`. |
| `.../LensCheck.kt` | The lens check after an alignment (PLAN.md 5.5), for sternstunde and sonnseite: `LensCorrection` (a scale of the focal length and a roll of the image, in the shared preferences of the app), `fitLens` (a least squares fit of the heading, the scale, and the roll to the taps; the heading of the views is ignored, because the first tap changes it), `finishLensCheck` (the guards and the new heading), `LensStore`, and `LensCorrectionRow` of the settings. Tested in `shared/src/test/`. |
| `.../MoonPhase.kt` | The lit part of the moon: the direction toward the sun and the outline of the phase. Tested in `shared/src/test/`. |
| `.../ElevationSource.kt` | The source of the elevation tiles: `ElevationSource` (name, attribution, `isSurfaceModel`, the coarse level, the full level, the distance of the full tiles, the tile URL, the size of the coarse part, and the reader), `Copernicus` (the only implementation), and `TERRAIN_SOURCE` (the source of the app). `horizonOptions(source)` gives the options of the profile: a surface model ignores the terrain nearer than `NEAR_CLEARANCE_M` (2 km), because buildings and forests give a false wall in a city. The coarse check, the profile, and "Keep offline" use these options. The names are those of `web/shared/src/terrain.ts`. A new source (for example a bare-earth model) changes only this file, and it needs a new directory of the cache. |
| `.../DemCache.kt` | The persistent cache of the tiles of an `ElevationSource` (Copernicus GLO-90 in the app) in `noBackupFilesDir/dem`: for each tile the full file (`N47_00_E011_00.tif`) or its coarse part (`N47_00_E011_00.l2.tif`: the first bytes up to the overview at level 2, from HTTP Range requests and `elevationGeotiffPrefixSize`), and `index.json` (ETag, Last-Modified, time of the check and of the last use, size, sea flag). It evicts the least recently used tiles above 400 MB, checks a tile with the server after 180 days, treats 404 as the sea, and downloads a file that the core cannot read again one time. The index also has the kept places (`KeptPlace`: id, name, latitude, longitude, tile names; index version 2, a version 1 index loads without them). The eviction never deletes a kept tile, and the kept tiles do not count toward the 400 MB. `fetch()` puts a full file on the disk without a read. `loadCoarse()` uses the full file if it is in the cache, else the coarse part. A tile has at most one of the two files: the cache deletes the coarse part when it stores the full file. All Range parts must have the same ETag; a server that sends the whole file (200) gives only the part to the cache. The lock covers only the entries in memory and the index: a download and the read or the write of a tile run without it, so a slow download does not block the other calls. Pure Kotlin with a replaceable HTTP layer (`TileHttp`), tested in `shared/src/test/`. |
| `.../TerrainLoader.kt` | The two steps of the terrain (PLAN.md 14.3): the coarse part of all tiles of `elevationTiles(place, 100 km)`, then, only if the coarse profile reaches `FULL_TERRAIN_MIN_ALTITUDE_DEG` (1°), the full files of the tiles nearer than `fullDistanceM` of the source (25 km). The levels, the distance, and the options of the profile (`options`, from `horizonOptions`) come from the source of the cache. Generic in the grid type, tested in `shared/src/test/` with a fake server and a fake bare-earth source (`FakeTileServer.kt`, `FakeSource`). |
| `.../OfflinePlaces.kt` | "Keep offline" (PLAN.md 13.3): keeps the same data as the terrain (`keepTerrain`, with a `TerrainLoader`): the coarse parts of `elevationTiles(place, 100 km)`, and the full files of the near tiles if the terrain matters. It runs in a scope of the process, so the download continues when the place panel closes. One download at a time. `PlacePanel` shows its progress, the kept places, and "Remove". The demo mode does not show it. |
| `.../Terrain.kt` | The terrain horizon: `rememberTerrain` loads the tiles with a `TerrainLoader` (the coarse profile first, at level 2; then level 0 nearer than 25 km if the terrain matters) and calculates the profile with `horizonOptions(TERRAIN_SOURCE)` in the background, again after a move of 500 m or a new tile. `TerrainLines` (the line and the fill) is the data of the drawing. `TerrainDay` of the app adds the sun. A device location, a manual place, and the last place get a terrain. The most probable place and the demo mode get none. `TerrainStore.cache()` (the cache of the tiles, one for the process) is public, so alidade reads its own bands from the same cache. |
| `.../MilkyWay.kt` | The points of the Milky Way in the galactic system, the same picture as `web/shared/src/milkyway.ts`. sternstunde and alidade use it. Tested in `shared/src/test/`. |
| `.../PlaceTime.kt` | The local time of a place: `wallClockTime`, `localDate`, and `dayBounds`. |
| `.../DeviceState.kt` | The rotation of the display and the time zone of the device, as Compose state. |
| `.../Upright.kt` | `upright`: the view of a device held upright, as a quaternion, for the demo modes of the store screenshots. |
| `.../SystemBars.kt` | `drawBehindSystemBars`: the app goes behind the system bars, with light or dark icons. It replaces `enableEdgeToEdge()` of androidx.activity, because that calls the window APIs that Android 15 deprecates (Google Play warns). The theme `AppTheme` of each app (`res/values/themes.xml`) makes the bars transparent and sets the cutout mode before Android 15. Do not call `enableEdgeToEdge()` or `Window.setStatusBarColor`. |
| `.../Privacy.kt` | `AboutGroup`, the last group of the settings of each app: the link to the privacy policy (`PRIVACY_POLICY_URL`, Google Play asks for it) and the sources of the data. |
| `.../UserAgent.kt` | The User-Agent of the HTTP requests. Each app calls `UserAgent.init()` at the start, because the tile policy of OpenStreetMap asks that it names the app. |
| `shared/src/main/AndroidManifest.xml` | The permissions of the shared code (location, network, camera). The manifest merger gives them to each app. |
| `shared/src/test/` | JVM unit tests of the shared code. |

### `sternstunde/`

`.../` is `sternstunde/src/main/kotlin/at/stefl/sternstunde/`.

| Path | What |
|---|---|
| `.../MainActivity.kt` | The activity: the User-Agent and the star data (`assets/stars/stars.json`, an assets directory in `sternstunde/build.gradle.kts`). It asks for no permission. |
| `.../StarScreen.kt` | The screen: the sky, the place, the compass button, and the dock with the name of the object in the ring and the strip of its height over the night. It also has the pages over the sky: the search, the place, the settings, the line-up, the lens check, and the first start. The red light covers all of them. |
| `.../StarDrawing.kt` | The drawing of the sky: the Milky Way, the constellation lines, the glow of the galaxies and the clusters, the stars, the names, the planets, the moon, the sun, the horizon, and the terrain, with the drawn objects for a tap (`Hit`). |
| `.../Night.kt` | One night from dusk to dawn (from noon to noon in a polar day and a polar night): the height of an object over it, its best time, what is in the ring (`pickInRing`, with a hysteresis, so the name does not flicker), and the texts about an object. Tested in `sternstunde/src/test/`. |
| `.../RingHold.kt` | Keeps the thing in the ring calm: the time that another thing must be there, and when the dock follows its thing (section 8 of `design/2026-12-20-implementation.md`). It has no clock and no sensors. Tested in `sternstunde/src/test/`. |
| `.../Facts.kt` | The facts about a thing: the calculated ones of a star (`starFacts`, the same rules as `star_facts` of `scripts/stars/build_stars.py`, tested with `assets/stars/facts-cases.json`), and the written ones of `stars.json`. |
| `.../FindPage.kt` | The search (by the name, and by the id of an object), and the list of what is up now or in the coming night. |
| `.../Align.kt` | The taps of the lens check: `pickAlignTarget` finds the tapped object from the direction of the tap (a good altitude, an azimuth with the error of the heading), not from the drawn objects. Tested in `sternstunde/src/test/`. |
| `.../Sky.kt` | `SkyAt`: the sky at one time (`starPositions` for the stars, the names of the constellations, and the Milky Way, once per second), and the targets (`Target`) with their name, direction, and rise and set (samples every 10 minutes). `path` is the path of the sun, the moon, or a planet in the 24 hours around a time, split at the horizon or the terrain (`splitAtHorizon`, tested in `sternstunde/src/test/`). |
| `.../StarData.kt` | The decoder of `stars.json` with the distances, the objects that are not stars, and the facts, the planets with their colors, and `StarLook` (size, color, limiting magnitude), the same rules as `web/shared/src/stars.ts`. Tested in `sternstunde/src/test/`. |
| `.../Settings.kt` | The settings (constellation lines, terrain, red light, the facts folded out), and the sheet "Settings" with the camera lens, the privacy policy, and the credits of the data. `demoSettings` gives the fixed settings of the demo mode. |
| `.../ScreenshotScene.kt` | A fixed scene of the demo mode for the store screenshots (view, place, time, selection, red light). |
| `sternstunde/src/debug/.../ScreenshotMode.kt` | The demo mode: the scenes of `screenshots/README.md`, chosen with the intent extra `sternstunde.screenshot`. The release build has a no-op version in `sternstunde/src/release/`. |
| `sternstunde/src/androidTest/.../ScreenshotTests.kt` | Takes the store screenshots. It runs only with the instrumentation argument `device`. |

### `alidade/`

`.../` is `alidade/src/main/kotlin/at/stefl/alidade/`. The rules of the search are the same as in
`web/alidade/app/src/search.ts`.

| Path | What |
|---|---|
| `.../MainActivity.kt` | The activity: the User-Agent and the system bars. It asks for no permission. |
| `.../App.kt` | `Model`: the time of the app (`now()`, which the demo mode fixes), the sentence (`plan`) in the shared preferences with the migration of the old state, the favorites, the caches of the results, the base map, the stars, the horizons once per place, and the stack of the screens with the back gesture. `AlidadeApp` shows the screen of the stack. |
| `.../Plan.kt` | The sentence (what, behind what, from where) and what follows from it: the parts with their words, `settle` (which words go together), `nextStep` (keep, navigate, live view), `atSpot` (300 m, or the accuracy of the location if that is larger), and the dial. Pure Kotlin, tested in `alidade/src/test/`. |
| `.../Home.kt` | The first start and the start page: the sentence with the words to tap, and its results (dates, what rises over the horizon, moments, eclipses). The gear opens the settings (the privacy policy and the sources). |
| `.../Words.kt` | The sheets that change a word: what, behind what, from where, and how many days. |
| `.../Kept.kt` | The kept shots and places, the next shot first. |
| `.../Search.kt` | The subjects and the searches: `datesFor`, `momentsFor`, `peakTargets`, `shotsFromPlace`, `skyFromPlace`, `noMatchReason`, and the eclipses (`upcomingEclipses`, `localEclipse`, `lunarUmbra`, `discCoverage`). The core finds the alignments and the eclipses; this file chooses and sorts. `Home.kt` chooses the search from the sentence. Tested in `alidade/src/test/`. |
| `.../Horizon.kt` | The horizon of a spot in four bands of distance (250 m to 90 km, at 0.2°): the full grids of GLO-90 for the near bands, the coarse grids for the far bands, from the shared `TerrainStore`. The skyline, `findPeaks`, the ground and the summit near a tap, the grids along a line, and the margin of the target for `lineOfSight`. Tested in `alidade/src/test/`. |
| `.../Photo.kt` | `PhotoPainter`: the photo of `web/shared/src/photo.ts` on the Android canvas, with the same colors: the sky, the stars and the Milky Way, the path, the sun, the moon, the eclipses, the terrain in layers, the label of the landmark, the frame of the lens, and the viewfinder. |
| `.../Frames.kt` | `frameOf`: the frame of a shot at a time, with a lens and a pan, and the formats of the dates and the numbers. |
| `.../ShotMap.kt` | The map of OpenStreetMap tiles (the shared `OsmTiles`) with a continuous zoom (a tile is 256 dp), the marks of the app, the lines (a band in meters, across the date line), and the gestures. |
| `.../Theme.kt` | The look of alidade: the dark colors of the dusk, the prints, the chips, the buttons, and the data rows. The icons are drawn in code, so the app needs no icon library. |
| `.../Screens.kt` | The parts that the pages share: the picture of a subject, the horizon of a place, the photo cards, and the rows with a small photo. |
| `.../MapScreens.kt` | The screens on the map, with the search and a card: the landmark and its name, the spot, the line of the spots, the map of a shot, and the path of an eclipse on the map of the Earth. |
| `.../ShotScreen.kt` | The shot over the whole screen: the pan and the zoom, the dial of the focal length (24 to 600 mm), the strip of the light, the button with the next step (`nextStep` in `Plan.kt`), and the sheet with "Share", the map, the live view, the way to the spot, and the data (`shotRows`). |
| `.../LiveView.kt` | The live view of a shot: the heading tracker of `shared/`, with the terrain of the spot, the path of the subject, the landmark, the time until the shot, the compass button with the line-up, and an arrow, on a drawn sky or on the camera image. |
| `.../ShareCard.kt` | The card of a shot (the photo, the title, the rows of data, the logo) as a PNG in `cacheDir/share`, given to the share sheet with the `FileProvider` of the manifest. |
| `.../Cache.kt` | `ResultCache` (the least recently used results, for one hour of `Model.now()`) and `rememberCached`: the searches and the small photos come back at once on "back". Tested in `alidade/src/test/`. |
| `.../Favorites.kt` | The favorite places and shots as JSON (`favorites-v1` in the shared preferences). An eclipse is stored as the time of its peak, and the core finds it again on load. Tested in `alidade/src/test/`. |
| `.../ScreenshotScene.kt` | A fixed scene of the demo mode for the store screenshots: the time (`Model.clockUtc`), the choices, and the stack of screens of the example of the website. |
| `alidade/src/debug/.../ScreenshotMode.kt` | The demo mode: the scenes of `screenshots/README.md`, chosen with the intent extra `alidade.screenshot`. The release build has a no-op version in `alidade/src/release/`. |
| `alidade/src/androidTest/.../ScreenshotTests.kt` | Takes the store screenshots. It runs only with the instrumentation argument `device`. |

### `sonnseite/`

`.../` is `sonnseite/src/main/kotlin/at/stefl/sonnseite/`.

| Path | What |
|---|---|
| `.../MainActivity.kt` | The activity. It asks for no permission. |
| `.../SkyScreen.kt` | The screen: the sky, the place, the compass button, the bar with the time at the mark (above the dock), and the dock with the strip of the day. It also has the pages over the sky: the year, the place, the settings, the line-up, the lens check, and the first start. |
| `.../SkyDrawing.kt` | The drawing of the sky: the horizon, the terrain, the cardinal points, the path (a soft band while the compass is rough), the hours, the paths of the longest and the shortest day, the sun, and the moon. |
| `.../ChosenTime.kt` | The day (a date) and the minute that the user chose, and the places of the days on the strip of the year. Tested in `sonnseite/src/test/`. |
| `.../YearSheet.kt` | The year at the mark: the strip of the year and the dates when the sun goes through the mark. Tested in `sonnseite/src/test/`. |
| `.../SkyDay.kt` | The data of one local day, calculated once per day and place. |
| `.../Settings.kt` | The settings in the shared preferences, the sheet "Settings" with the camera lens, the privacy policy, and the credits of the data (OpenStreetMap, Natural Earth, and the attribution of `TERRAIN_SOURCE`). |
| `.../ScreenshotScene.kt` | A fixed scene of the demo mode for the store screenshots (view, place, time, heading). |
| `.../TerrainDay.kt` | The sun path behind the terrain on one day, and the visible sunrise and sunset. |
| `.../SkyView.kt` | The sky view without the camera, as `drawSkyView` of the web app: the sky in the colors of the sun altitude (`skyColors`, the table of `web/shared/src/panorama.ts`), the glow around the sun, and the ground. `DemoSky` uses the same table. |
| `.../Look.kt` | The look of sonnseite, as `web/sonnseite/app/src/style.css`: the colors, the Material theme, the warm white panels, the pill buttons, and the dark labels of a bright sky view. The shared code keeps its own look. |
| `.../DemoSky.kt` | The drawn sky of the demo mode, in place of the camera image: the sky of `web/sonnseite/site/src/sky.ts`. |
| `sonnseite/src/debug/.../ScreenshotMode.kt` | The demo mode: the scenes of `screenshots/README.md`, chosen with the intent extra `sonnseite.screenshot`. The release build has a no-op version in `sonnseite/src/release/`. |
| `sonnseite/src/test/` | JVM unit tests. |
| `sonnseite/src/androidTest/.../ScreenshotTests.kt` | Takes the store screenshots. It runs only with the instrumentation argument `device`. |
| `fastlane/` | The lanes `screenshots` and `upload_listing` (of any app, with `app:`; Sonnseite is the default), `listing` (the texts, the icon, and the feature graphic of `fastlane/metadata/<app>/` for any app; the service account needs "Manage store presence"), and `deploy` (the app bundle of any app to a track of Google Play, for `android-release.yml`). `scripts/screenshots/listing.py` makes the icon and the feature graphic from the logo. |

## The place

PLAN.md 13.3 (fully offline). The PWA has the same behavior (`web/shared/src/basemap.ts`, `web/shared/src/zone.ts`).

- The place is the device location, a place that the user dropped (manual), or the last place. The
  app stores the last place (latitude, longitude, name, accuracy, time zone, manual flag) and starts
  with it, also offline and without the location permission.
- A manual place stays until the user chooses "Use my location". A new device location does not
  replace it.
- All days and times use the time zone of the place (`Place.zone`, null is the zone of the device):
  the day of the path, the hour labels, the strips, the crosshair dates, and the sunrise and
  sunset. A dropped place gets the zone of the nearest place of the base map that has one, or the
  zone of the device if java.time does not know that zone.
- The app takes `basemap.json` from `../assets/basemap` and `zone.tab` from `../assets/tzdata` (assets
  directories in `shared/build.gradle.kts`, without their `README.md`). Do not copy them into
  `android/`.
- The demo mode does not read or write the last place.

## Build and test

Run these commands in `android/`. The composite build builds the native library of the AAR
with Conan, unless `ALMUCANTAR_ABIS` is empty.

```sh
./gradlew :shared:testDebugUnitTest :shared:lintDebug :sonnseite:assembleDebug :sonnseite:testDebugUnitTest \
  :sonnseite:lintDebug :sternstunde:assembleDebug :sternstunde:testDebugUnitTest :sternstunde:lintDebug :alidade:assembleDebug :alidade:testDebugUnitTest :alidade:lintDebug \
  spotlessCheck
```

## Rules

- The alignment, the compass button, and the first start follow
  `design/2026-12-20-implementation.md`. Change that file and all platforms together.
- Ask for a permission only after a tap that needs it, with `rememberPermission`.
- A dock and a bar never change their size or their place by themselves. A text that changes is a
  `SlotText`, and a part that can be away keeps its space (`NowButton`).
- Each strip is a `Strip` with a name and steps, so it works with a screen reader and the keyboard.
- The apps call the core only through the Kotlin API of the AAR.
- `shared/` never depends on an app module. Data that only an app knows (for example the scene of
  its demo mode) goes in as a parameter, as `FixedHeading` does for the heading tracker.
- Calculate per day what does not change in a day (`SkyDay`). A frame only projects.
- Install on an emulator with `ANDROID_SERIAL=emulator-5554`, not on a connected phone,
  unless the user asks for it.
- Kotlin is formatted with ktfmt in the kotlinlang style (`./gradlew spotlessApply`).
- A change that a user notices gets an entry in the `CHANGELOG.md` of the app module.

## Screenshots

The store screenshots come from `ScreenshotTests` in the demo mode (see `screenshots/README.md` at
the root). Run them on an emulator with API 35 or later:

```sh
ANDROID_SERIAL=emulator-5554 bundle exec fastlane screenshots
ANDROID_SERIAL=emulator-5554 SONNSEITE_SCREENSHOT_DEVICE=tablet bundle exec fastlane screenshots
```

- The demo mode exists only in the debug build. It uses no sensors, no location, and no camera,
  and it draws the sky (`DemoSky`) in place of the camera image. Do not put screenshot code in the
  release behavior: a scene is null in a release build.
- `MORE` in each `ScreenshotMode.kt` has more scenes, to look at a screen during the development: the
  first start, the sheets, a rough compass, the line-up. The store does not show them:
  `adb shell am start -n at.stefl.alidade/.MainActivity --es alidade.screenshot first`.
- The demo mode uses the screen rotation 0, because its view is a device held upright in
  portrait, also on a tablet whose natural orientation is landscape.
- The test enters the demo mode of the status bar again before each screen, because a slow
  emulator can restart the system UI, which ends the demo mode.
