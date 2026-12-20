# AGENTS.md — the iOS apps

One XcodeGen project (`project.yml`, `Almucantar.xcodeproj`) for all iOS apps of the repository
(PLAN.md 14). The apps are in SwiftUI. They use the Swift package `Almucantar` (`core/apple`,
`Package.swift` at the root) and contain no C++. The Android apps (`android/`) are the reference
for the features and the behavior.

- `Shared/` is the code that the apps share. Each app target compiles these files, so the shared
  code needs no `public`. The framework target `AlmucantarShared` builds `Shared/` alone. It fails
  if the shared code uses a type of an app, and `AlmucantarSharedTests` tests it with
  `@testable import AlmucantarShared`.
- `Sonnseite/` is the app sonnseite (target `SonnseiteApp`, bundle `at.stefl.sonnseite`). `SonnseiteTests` tests
  the year at a mark.
- `Sternstunde/` is the app sternstunde (target `SternstundeApp`, bundle `at.stefl.sternstunde`, PLAN.md
  14.2): the stars, the constellations, the planets, the moon, and the Milky Way over the terrain.
  `SternstundeTests` tests its data code with `@testable import SternstundeApp`.
- `Alidade/` is the app alidade (target `AlidadeApp`, bundle `at.stefl.alidade`, PLAN.md 14.1): the photo
  planner. `AlidadeTests` tests the searches, the favorites, and the plan. The screens are in a `NavigationStack`
  (`Model.path`), which keeps the state of each screen on "back".
- A new app is a new application target with `sources: [Shared, <App>]`. Code goes to `Shared/`
  when a second app needs it, not before. `Shared/` never uses a type of an app: data that only an
  app knows goes in as a parameter, as `LocationProvider(loadsStoredPlace:)` does.

## Layout

| Path | What |
|---|---|
| `project.yml` | The XcodeGen project. `xcodegen generate` writes `Almucantar.xcodeproj`, which is not in Git. |
| `Sonnseite/SonnseiteApp.swift` | The entry point. |
| `Sonnseite/SkyScreen.swift` | The sky view: the drawing, the bar with the answer at the mark (`MarkText`), and the dock with the hill of the day, the band of the year, and the times of the sun. |
| `Sonnseite/YearAtMark.swift` | When the sun is above the mark, for the whole year, and the sheet behind the bar. |
| `Sonnseite/SunLook.swift` | The bright look of the day of Sonnseite, the same as the PWA: the sky view without the camera (`SunLook.drawSkyView`: the sky colors of `DemoSkyDrawing.skyColors`, the glow of the sun, and the ground) and its colors. |
| `Shared/SkyDrawing.swift` | The drawing helpers of the sky views (`SkyDrawing`): the point and the lines of a projection, upright labels (with a dark shadow, or a light halo with `shadow:`), the arrow at the border of the screen, the terrain fill, and the moon with its phase. `SkyOrientation` gives the screen rotation and the upright device of the drag view. |
| `Shared/AimHold.swift` | The hold of the alignment (`AimHold`), the frames that can start a hold (`AimEntry`: the detection that counts, the tap "It's in the ring" (`AimTap`), and leaving the ring after an undo), and the state of the compass button (`CompassTrust`). Pure code: the caller gives the time and the observation. The numbers are in `design/2026-12-20-implementation.md`, and Android and the PWA have the same ones. |
| `Shared/LineUpTargets.swift`, `Shared/LineUpView.swift` | The choice of the target (none without a known place; a landmark with an error above 5° is refused, and the ridge is not offered then), the view "aim, hold still, done" of all three apps, and its texts (`LineUpText`, the table of the contract). |
| `Shared/LineUpDemo.swift` | The fixed scenes of the alignment for the simulator (debug builds only): `-LineUpDemo aim`, `hold`, `sun`, `cloud`, `star`, `tap`, `landmark`, `ridge`, or `live` (`sun` with 60 orientations per second, as on a phone; `SonnseiteUITests/LineUpLockTests.swift` needs its lock). `tap` (a star) and `landmark` wait for the tap "It's in the ring". |
| `Shared/SkyControls.swift` | The controls over the sky: the dark glass (`skyGlass()`, in the color of the environment value `glassColor`, which alidade sets), the round and the wide buttons, the texts and the "Now" button that keep their space (`SlotText`, `NowButton`), the place chip, the compass button, the gear (`SettingsButton`), the handle of a dock, the strip (`TimeStrip`: a hill, a band, or the light), the sideways drag of the strips and the dial (`sidewaysDrag`, `DragAxis`), the color of a sheet (`skyList`, `skyRows`), and the first start. |
| `Shared/PlaceSheet.swift` | The sheet behind the place chip: the place, the times of the day, and the page "Keep the terrain offline". It has no settings. |
| `Shared/SettingsSheet.swift` | The one sheet behind the gear of sonnseite and sternstunde: the first section of the app, "This view", "Camera lens", and "About". |
| `Shared/ChosenTime.swift` | `ChosenTime`: the time that the strips choose, on the wall clock of the place. The day is a date, so it stays when midnight passes. |
| `Shared/MapPicker.swift` | The MapKit map to pick a landmark. |
| `Shared/BaseMap.swift` | The offline base map (`assets/basemap/basemap.json`, Natural Earth, a resource of the app): the decode, the search, the nearest place and its time zone, and Web Mercator (`MapViewport`). `BaseMapStore` decodes it once, off the main thread. |
| `Shared/PlacePanel.swift` | The place panel: the search and the offline map, drawn with a `Canvas` (`BaseMapDrawing`), where a tap drops the place. It also has "Keep offline" and the list of the kept places. |
| `Shared/KeptPlaces.swift` | "Keep offline" (`PLAN.md` 13.3): it downloads the same data as the terrain (the prefix files of the tiles of `elevationTiles(place, 100 km)`, and the full near tiles if the threshold applies) and keeps the state and the list of the kept places. `SkyScreen` owns it, so the download continues when the panel closes. |
| `Shared/PlaceTime.swift` | The calendar, the day, and the text of the times in the time zone of the place. |
| `Shared/SunDetector.swift` | The saturated regions of a luminance image (the same algorithm as on Android). |
| `Shared/SunTrack.swift` | The sun in the camera image over time: it stays on one region, smooths it, and has a hysteresis, so the box does not flicker (the same rules as on Android). |
| `Shared/Geo.swift` | The bearing, the distance, the angle between two directions, and `horizonAt`, the terrain altitude for a frame. |
| `Shared/MoonPhase.swift` | The lit part of the moon and its direction to the sun. |
| `Sonnseite/ScreenshotMode.swift` | The demo mode of the store screenshots (debug builds only) and its scenes. |
| `Sonnseite/DemoSky.swift` | The drawn sky of the demo mode: the sky of the website, in the projection of the app. |
| `Shared/ElevationSource.swift` | The source of the elevation tiles (`ElevationSource`): the name, the attribution, `isSurfaceModel`, the URL of a tile, the coarse level, the full level, and the distance of the full tiles. `CopernicusSource` (Copernicus GLO-90) is the only source now. `horizonOptions` gives the options of the profile: `nearClearanceM` (2000 m) for a surface model, else 0. The PWA has the same idea (`web/shared/src/terrain.ts`). |
| `Shared/DemCache.swift` | The persistent cache of the tiles of an `ElevationSource` (`DemCache.defaultSource`, Copernicus GLO-90) in Application Support/`dem`: the full files (`<tile>.tif`) and the prefix files (`<tile>.l2.tif`, HTTP Range), with the JSON index, the revalidation after 180 days, the eviction over 400 MB, and the kept places (`KeptPlace`). `HTTPClient` is the HTTP layer that the tests replace. |
| `Shared/TerrainHorizon.swift` | The terrain horizon of the place: it loads the tiles in two steps (the coarse check, then the full near tiles if the terrain is high), calculates the profile off the main thread, and gives the lines of the terrain. |
| `Sonnseite/TerrainDay.swift` | The hidden parts of the sun path and the visible sunrise and sunset (`TerrainDay`, `TerrainDayCache`). |
| `Shared/Privacy.swift` | `PrivacyLink`: the link to the privacy policy in the settings of each app (the App Store asks for it). |
| `Shared/PrivacyInfo.xcprivacy` | The privacy manifest of each app. A new use of a "required reason API" needs an entry here. |
| `Shared/Settings.swift` | The keys of the settings in UserDefaults. |
| `Sonnseite/SettingsView.swift` | What sonnseite puts in `SettingsSheet`: the solstice paths, the old taps under "Camera lens", and the sources. |
| `Sternstunde/SternstundeApp.swift` | The entry point of sternstunde: it reads `stars.json` (`assets/stars/`, a resource of the app) and keeps the screen on. |
| `Sternstunde/StarScreen.swift` | The sky view of sternstunde: the drawing of the sky, the ring, the dock with the object in the ring (or the pinned one after a tap), the strips of the night and of the year, the pinch zoom, and the red light. |
| `Sternstunde/Ring.swift` | `RingPicker`: the object in the ring, with the score of the contract in degrees and a hysteresis. `RingHold`: the calm rules over time, and the thing that the dock follows (pure code: the caller gives the time). `HitList`: the objects of the last frame. |
| `Sternstunde/Details.swift` | The parts of the dock with a fixed height: `DockHead` (three lines), `DockTime`, and `ThingDetails` (the rows and the facts). `DeepLook` is the glow of a galaxy, a nebula, or a star cluster. |
| `Sternstunde/Facts.swift` | The facts of a thing. `StarFacts` has the same rules as `star_facts` in `scripts/stars/build_stars.py`, also its rounding; `FactsTests` compares it with `assets/stars/facts-cases.json`. |
| `Sternstunde/Night.swift` | The night from dusk to dawn, the height of an object over the night and over the year, the constellation of a star, and the words for an object (`StarWords`). |
| `Sternstunde/FindPanel.swift` | Find: the list of what is up now, and the search. |
| `Sternstunde/Align.swift` | The old alignment with a tap, in the settings under "Camera lens": `Align.pick` finds the tapped object from the direction of the tap (a good altitude, an azimuth with the error of the heading), not from the drawn objects; a selected object comes first. The same rules as Android and the PWA. Tested in `SternstundeTests/AlignTests.swift`. |
| `Sternstunde/Sky.swift` | `SkyAt`: the sky at one time (`starPositions` for the stars, the names of the constellations, and the Milky Way, once per second in `SkyCache`), and the targets (`Target`) with their name, direction, and rise and set (samples every 10 minutes). `BodyPath` is the path of the sun, the moon, or a planet (`hasPath`) in the 24 hours around a time, with the full hours of the place (`PathHour`). `splitAtHorizon` splits it into the visible and the hidden parts. |
| `Shared/StarData.swift` | The decoder of `stars.json`, the planets with their colors (`planetStyles`), and `StarLook` (size, color, limiting magnitude, twilight), the same rules as Android and `web/shared/src/stars.ts`. |
| `Shared/MilkyWay.swift` | The points of the Milky Way in the galactic system, with `JavaRandom`, so the points are the same as on Android. |
| `Sternstunde/SettingsView.swift` | What sternstunde puts in `SettingsSheet` (the red light, the constellation lines, the old alignment, the sources), and the keys of the settings of sternstunde (`StarSettings`). |
| `SternstundeTests/` | The tests of the star data, the look of the stars, the Milky Way, the random numbers, the rise and set with its text, `horizonAt`, the path of a body and `splitAtHorizon` (`SkyTests.swift`), the tap, the alignment (`AlignTests.swift`), the sky color, the ring, the hold of the ring (`RingHoldTests.swift`), the facts (`FactsTests.swift`), the night, and the search. |
| `SharedTests/` | The unit tests of the hold and the line-up (`AimHoldTests.swift`, `LineUpTests.swift`), of the detector, of `Geo`, of `MoonPhase`, of `OffsetGlide`, of the DEM cache (with a fake HTTP layer), of the two steps of the terrain and "Keep offline" (`TerrainLoadTests.swift`), and of the base map, the search, and the time zones (`PlaceTests.swift`). `TestServer.swift` has a fake server with Range requests and a writer of small GeoTIFF tiles. |
| `Sternstunde/ScreenshotMode.swift` | The demo mode of the store screenshots of sternstunde (debug builds only) and its scenes. |
| `Alidade/Model.swift` | The screens (`Screen`), the choices of the user and the rules between them (`choose`), the favorites, the horizons (calculated once for each place), and `DeviceLocation` (one location with its accuracy (`Here`), when the user asks for it). |
| `Alidade/Search.swift` | The subjects and the searches: the dates, the moments, the shots from a place, and the eclipses. The same rules as Android (`Search.kt`) and the PWA. |
| `Alidade/Horizon.swift` | The terrain in four bands of distance, the peaks of the skyline, and `Grids`, the elevation grids in memory. |
| `Alidade/Photo.swift`, `Alidade/Frames.swift` | The photo of a shot: the painter, and the frame at a time with a lens. The same colors as `web/shared/src/photo.ts`. |
| `Alidade/Favorites.swift` | The places and the shots as they are stored. |
| `Alidade/Home.swift` | The start page: the sentence (`Sentence`), the sheets of its words, the results, the first start, and what the user keeps. |
| `Alidade/Screens.swift` | The parts that the pages share: the page, the art of a subject, the small photo, and the state of the horizon. |
| `Alidade/MapScreens.swift`, `Alidade/ShotScreen.swift`, `Alidade/LiveScreen.swift` | The screens on the map (MapKit), the shot with the dial, the strip, and the share card, and the live view. |
| `Alidade/SettingsView.swift` | The sheet behind the gear of the start page: the camera lens, the privacy policy, and the sources. |
| `Alidade/Theme.swift` | The colors of the evening, the fonts, and the small controls of alidade. |
| `Alidade/ScreenshotMode.swift` | The demo mode of the store screenshots of alidade (debug builds only) and its scenes. |
| `SonnseiteUITests/`, `SternstundeUITests/`, `AlidadeUITests/` | The UI test of each app that takes the store screenshots. `SteadyDockTests` (sonnseite and sternstunde) measures that the bar and the dock do not move. |
| `SharedUITests/` | `Snapshots.swift`, the handoff with fastlane snapshot, and `SteadyDock.swift`, the steps and the measurement of `SteadyDockTests`. |
| `fastlane/` | The lanes `screenshots` and `upload_listing`, the lanes `build` and `upload_build` of `ios-release.yml` (TestFlight), and the lane `listing`, which uploads the texts of `metadata/<app>/`. |
| `Shared/MotionTracker.swift` | CoreMotion (`xArbitraryCorrectedZVertical`) and the heading filter of the core, with the magnetometer at 1 Hz. `OffsetGlide` gives `shownOffsetDeg`, the heading offset that the views draw with: it glides to the offset of the filter, so the sky does not jump once per second. |
| `Shared/LocationProvider.swift` | The place: CoreLocation (an accuracy of 100 m), a manual place, and the last place (`StoredPlace` in UserDefaults). |
| `Shared/CameraView.swift` | The AVFoundation preview, the camera model in the points of the view, and the frames for the sun detection. |

## Build and run

1. Build the xcframework: `python3 core/apple/build_xcframework.py` at the root.
2. Make the project: `xcodegen generate` in `ios/`.
3. Build for the simulator. For sternstunde, use the scheme `SternstundeApp`:

   ```sh
   xcodebuild -project Almucantar.xcodeproj -scheme SonnseiteApp \
     -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd build
   ```

4. Run the tests: use the scheme `AlmucantarShared`, `SonnseiteApp`, `SternstundeApp`, or `AlidadeApp`, replace `build` with `test`, and give a simulator as the destination, for example
   `-destination 'platform=iOS Simulator,name=iPhone 15'`.
5. Install it with `xcrun simctl install booted build/dd/Build/Products/Debug-iphonesimulator/Sonnseite.app`
   (or `Sternstunde.app`).

The simulator has no motion sensors and no camera. The app then shows a sky view that you
move with a drag. Set the location with `xcrun simctl location booted set <lat>,<lon>`.

## Rules

- The module names of the apps are `SonnseiteApp`, `SternstundeApp`, and `AlidadeApp`. `View` is in both SwiftUI and the package
  `Almucantar`, so write `SwiftUI.View` and `Almucantar.View`.
- The interface orientation gives the `ScreenRotation`: `landscapeRight` is `rotation90` (the
  top of the device is on the left), and `landscapeLeft` is `rotation270`. This is the same
  convention as `Display.getRotation()` on Android.
- Labels stay upright relative to the horizon, the same as on Android.
- The frames for the sun detection stay in the orientation of the sensor, so a point of a frame,
  divided by the size of the frame, is a capture device point. `layerPointConverted` maps it to the view.
- The camera model has no distortion, because AVFoundation gives no lens distortion for the
  preview.
- The demo mode makes `TerrainHorizon` without a cache, so it never downloads a tile and shows no
  terrain.
- The place (`PLAN.md` 13.3) is the device location, a manual place, or the last place, in
  `LocationProvider`. A device location does not replace a manual place; "Use my location" ends it.
  The app stores the last place and starts with it. Without it, the place is the most probable
  place (`ProbablePlace`: the main city of the time zone, else of the country of the locale, from
  `assets/tzdata/zone.tab`). The most probable place gets no terrain; every other place does. The PWA (`web/shared/src/basemap.ts`) has the same behavior.
- All days and times use the time zone of the place, not of the device: use the `calendar` of
  `SkyScreen` and the functions of `PlaceTime`, never `Calendar.current` or `Date.formatted()`
  without a time zone.
- The demo mode does not read or write the stored place.
- The index of `DemCache` is `{"tiles": {...}, "kept": [...]}`. An index of an older version is only
  the dictionary of the tiles; the cache still reads it. The eviction never deletes a tile of a kept
  place, and these tiles do not count toward the limit of 400 MB. The revalidation after 180 days
  applies to all tiles. "Remove" only deletes the record, so its tiles become normal cache tiles.
- The terrain loads in two steps (`PLAN.md` 14.3). The PWA and Android have the same steps:
  1. The coarse check: for each tile, the cache downloads only the prefix that level 2 needs
     (`elevationGeotiffPrefixSize`): first `bytes=0-16383`, then the rest of the prefix. A size of 0
     gets a header that is 4 times longer. 404 is the sea. A 200 for a Range request is the whole
     file; the cache keeps only the prefix. The app shows the coarse profile at once.
  2. If the coarse profile reaches `TerrainHorizon.fullTerrainMinDeg` (1°), the full files of the
     tiles nearer than `ElevationSource.fullResolutionM` (25 km), and the profile again with
     `fullLevel` (0) for these tiles. Below 1°, the app downloads nothing more.
- The facts of the data come from the `ElevationSource` of the cache (`cache.source`), never from
  constants in the terrain logic. Copernicus is a surface model: its heights include buildings and
  forests, so a city gives a false wall of several degrees around the observer. Both steps and
  "Keep offline" use `source.horizonOptions`, which ignores the terrain nearer than
  `nearClearanceM` (2000 m) for a surface model. The coarse check against 1° must use the same
  options as the full profile, or a city downloads the full tiles for a wall that the full profile
  does not show. The PWA uses the same clearance (`NEAR_CLEARANCE_M`).
- The cache keeps the tiles by their name, not by their source. A new source needs a new directory
  of the cache, or the cache gives the files of the old source.
- A full file also serves level 2, so the cache downloads no prefix if it has the full file, and it
  deletes the prefix file when it stores the full file. The revalidation of a prefix file is a
  conditional Range request (If-None-Match and Range): 304 keeps the file, 206 or 200 replaces it.
- A kept place keeps the tile names. The eviction protects both entries of each kept tile (the full
  file and the prefix file), because the terrain uses the one that the cache has.
- `calculateProfile` sorts the grids, because the core takes the first tile with data at the edge
  of two tiles. Without a fixed order, the same grids can give a slightly different profile.
- `TerrainHorizon` and `KeptPlaces` use the same actor, `DemCache.shared`, because both write the
  index. Do not make a second `DemCache` for the same directory.
- `TerrainHorizon` tries the missing tiles of the place again every 60 s (`retryInterval`), the same
  as Android. A new place or the setting off stops it. A move of more than 5 km (`keepProfileM`)
  removes the old profile at once. If the tile at the observer is the sea, or the core has no data at
  the observer, the profile is at sea level (`useGridElevation` false, `observerElevationM` 0).
- `DemCache` downloads an entry only once at the same time: a second request waits for the running
  download (`pending`) and gets its result.
- `terrainAltitudeDeg()` converts the whole profile for each call. Call it when the profile or the
  day changes (`TerrainDayCache`), not for each frame. A frame of sternstunde needs the terrain for
  each star, so it uses `horizonAt`, the same interpolation in Swift. A test compares the two.
- The sky of sternstunde changes once per second (`SkyCache`). A frame only projects it with
  `projectPoints()`. The stars of the same brightness and color go into one path, because one fill
  for each of 5000 stars is slow.
- The alignment is `LineUpView` in all apps. It measures in the orientation frame (a heading offset of 0) and
  shows the real sky of now, also if the app shows another time. Only a detected sun or moon starts a hold
  alone, and only in the ring and at the correct height. For every other target, the user taps "It's in the ring",
  and taps again when the ring is empty.
- All targets of the alignment need a known place with its real accuracy. The spot of a shot in alidade is not the
  place of the phone: without a location, `LineUpView` asks for it.
- A sheet with a list uses `skyList()` and `skyRows()` (in alidade, `Shade.paper` and `Shade.print`), never the grey
  of the system.
- **Nothing moves by itself** (section 8 of the rules in `design/`): the bar and the dock change their size only after a
  tap or a pull on them. Use `SlotText` for a text that changes, `opacity` and not `if` for a part that can be away, and
  no `ViewThatFits` that depends on a text. Messages are in their own layer. Run `SteadyDockTests` after a change of a
  dock, also with a large text (`xcrun simctl ui <device> content_size accessibility-extra-extra-extra-large`).
- The texts and the hills of the dock of sternstunde are calculated at once and kept (`Latest`), because an answer that
  comes later shows as a flicker while the user drags a strip.
- A vertical pull that starts on a strip or a dial belongs to the dock (the environment value `pullDock`) or to the
  page. The dock sets `pullDock`.
- The sensors publish 60 times per second, and each time SwiftUI makes the views again. So a timer publisher of a view is
  a `@State`: a `let` would start again each time and never fire.
- If a measurement of the user differs from the heading by more than three combined errors, the heading was wrong:
  `MotionTracker.apply` starts the filter again, because a wrong lock also taught it a wrong bias of the magnetometer.
- The search for the sun in the camera image never uses the heading. It starts at the middle of the view.
- A screen that opens from a screen with the red light uses `nestedRedLight()`.
- The camera switches on with `CameraButton`: without the permission, the drawn sky stays and a link to the settings
  shows (`OpenSettings`).
- A lock goes into the heading filter as one measurement (`MotionTracker.lock`). `undoLock` puts back the state
  from before. `keepLock` ends the time for an undo, when the view closes.
- The app asks for the location and the camera only after a tap of the user, never at the start.
- Each strip and each dial is adjustable for VoiceOver and has the arrow keys. A dock clamps its text size, so a
  large text cuts off no control.
- The old alignment of sternstunde (a tap on an object) sets the time to now and takes the direction of the object now,
  because the user points at the real sky.

## Screenshots

The store screenshots follow [`../screenshots/README.md`](../screenshots/README.md). The short
version:

1. Build the xcframework, and install the gems (`bundle install` at the root) and the `.venv`.
2. Run `bundle exec fastlane screenshots` in `ios/` (`app:sternstunde` for sternstunde). Set `SONNSEITE_SCREENSHOT_DEVICE=iphone` or
   `ipad` for one device.
3. The lane runs `xcodegen generate`, builds the scheme `<App> Screenshots` one time, and runs
   snapshot for each device on the newest runtime that has the device. Then it frames the images
   with storeframe (see `../screenshots/README.md`).

The UI test of sonnseite starts the app with `-SonnseiteScreenshot <screen>` and `TZ=Europe/Vienna`. The demo
mode fixes the place, the time, the view, and the heading, and draws the sky in place of the camera.
It sets the accessibility identifier `sonnseite-screenshot-ready` when the dates of the crosshair
are ready. `03-align` is the line-up view: the test starts the app with
`-LineUpDemo hold` and waits for the message "Hold still" (the identifier `lineup-message`).
