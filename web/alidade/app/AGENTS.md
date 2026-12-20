# AGENTS.md — the PWA of alidade

The web app alidade, the photo planner (PLAN.md 14.1): the moon, the Milky Way, the sun, or a
planet behind a landmark. Vite, TypeScript, the core `@almucantar/core`, and the shared code
`@almucantar/web-shared`. It is a package of the npm workspace `web/` (see
[`../../AGENTS.md`](../../AGENTS.md)). GitHub Pages serves it under `/alidade/app/`.
The Android app (`android/alidade/`) has the same search.

## The workflow

The start page is the plan as **one sentence**, for example "The *moon* behind *Großglockner* from
*where I am*". Each underlined word opens its choices in a sheet, and the dates follow below at once
(`sentence.ts`). `settle()` keeps the plan inside the searches that exist:

- **Behind a landmark, from a spot.** The landmark comes from the map (a tap snaps to the highest
  point within 14 pixels, at most 300 m) or from the kept places. `findAlignments()` gives the dates of
  the next 12 months; `lineOfSight()` checks the view. Without a match, the app compares the
  declination of the landmark with the range of the subject in that year (`noMatchReason`).
- **Behind a landmark, from wherever it works.** A moment (the next times when the subject is low
  over the horizon, near the full moon or in a dark sky, or a time of the user), then the line of
  `alignmentLine()` on the map, with the spots (a full dot has a clear view). A spot opens its shot.
- **Over the horizon, from a spot**, in some days (from now: 14 days; or a first day and a number of
  days). The app calculates the horizon of the place and gives two lists: each subject while it is
  over the real terrain (`terrainEvents()` with the skyline) and the sky is dark enough for it
  (`darkWindows()`), and the subjects that pass the prominent peaks (`findPeaks`,
  `findAlignments()`). "Everything" shows the first night of each subject and "N more nights".
- **The eclipses, from a spot.** The next solar eclipses (10 years) and lunar eclipses (5 years), with
  what the place sees of each. An eclipse opens the map of the Earth: the central line and the band
  of the umbra of a solar eclipse (`eclipseCentralLine()`), or the line inside which the moon is up
  at the peak of a lunar eclipse; a tap on the map changes the place. The shot shows the sun and the
  moon at their radii (from the contacts), the covered part of the sun (`discCoverage`), the corona and
  the dark sky at totality, and the moon red in the umbra (`lunarUmbra`).

Every way ends in **the shot**: the first-person photo from the spot (`@almucantar/web-shared/photo`,
the same drawing as the website) on the full screen. A drag turns the view, a pinch or the wheel
zooms it, and a double tap aims it again. A dial sets the focal length, and the strip of the light
sets the time. The **one main button** follows the plan: "Keep this shot", then "Navigate", then
"Live view" when the phone is within 300 m of the spot (or within the error of its location). "More"
has "Share", "On the map", and "Details" (the numbers, and all three actions at any time). The bookmark on the start page opens the kept shots and places, and the gear next to it opens the
settings (the lens of the camera, the privacy policy, and the sources).

The **live view** is the frame of the other apps (`@almucantar/web-shared/frame.css`): the camera or a
drawn sky, the path of the subject, a ring where it meets the landmark, and the time until then. The
compass button opens the shared alignment (`lineUp.ts`). The alignment uses the location of the phone,
never the spot of the shot, and asks for the location if it is not known.

A moon below 10 % lit is not a shot, and each subject has a limit of the light of the sky (the
Milky Way at −15°, the planets at −4° to −8°).

The spot "where I am" follows the phone: the app looks at the start and when it comes back, if the
permission is there (`followPhone()`). If it cannot look, the sentence has the name of the nearest town,
and the page offers "Use my location". The sensors stop when the live view closes.

## Layout

| Path | What |
|---|---|
| `src/main.ts` | The start page, the sheets, the maps, the shot, and the navigation (a stack of screens with the history of the browser). |
| `src/sentence.ts` | Pure functions: the plan as a sentence with words to change, and the plans that have a search (`settle`). |
| `src/kept.ts` | The kept shots and places in `localStorage` (`alidade-kept-v1`). A kept eclipse has only its time; the app calculates the rest again. |
| `src/words.ts` | Pure functions: the words for the light and the moon, the titles (with escaped names), the distance to the spot, and the links to the map apps. |
| `src/live.ts` | The live view. |
| `src/lightStrip.ts` | The strip of the light: the time of the shot over the colors of the sky. |
| `src/search.ts` | The searches without the screens: the subjects, `datesFor`, `momentsFor`, `peakTargets`, `shotsFromPlace`, `skyFromPlace`, `noMatchReason`, and the eclipses (`upcomingEclipses`, `localEclipse`, `lunarUmbra`). |
| `src/horizon.ts` | The horizon of a spot: four bands of distance (0.25 to 2.5 km, to 9 km, to 30 km, to 90 km) of `horizonProfile()` with their own tiles, the skyline, and the peaks of a skyline. |
| `src/tiles.ts` | The Terrarium tiles: the cache, the decoded tiles, the height of the ground, the summit near a tap, and the grids of the core. |
| `src/mapview.ts` | The map: the shaded relief, the base map with a light style, the gestures, and the marks (the landmark, the spot, lines, and dots). |
| `src/relief.ts` | Pure functions: the Terrarium height, the latitude of a tile row, and the shaded relief of a tile. |
| `src/style.css` | The colors of the dusk and the serif sentence, over the shared frame. |
| `public/` | The manifest, the icon (`assets/alidade-logo.svg`), and the service worker (cache prefix `alidade:`). |
| `index.html` | The page of the start, and the element that `main.ts` fills with the screens. |
| `test/` | The sentence, the kept shots, the first start, the relief, the horizon and the peaks, the umbra of a lunar eclipse, the full hours of a time zone, and the offline cache of the service worker. |

## Build and test

Run these commands in `web/` (the workspace):

```sh
npm ci
npm test -w alidade/app
npm run build -w alidade/app
npm run format:check -w alidade/app
```

`npm run dev -w alidade/app` serves the app. Build `core/wasm` first.

## Notes

- The map tiles and the grids of the core are Terrarium tiles in the cache of
  `@almucantar/web-shared/terrain` (`alidade-terrain`), so a second visit works offline. The map
  draws the tiles of the nearest whole zoom (2 to 13) and scales them; while a tile loads, a part of
  a tile of a lower zoom stands in.
- The grids of the core have zoom 11 (about 50 m per pixel in the Alps). The line, the spots, and
  "wherever it works" use the tiles within 30 km of the landmark; the line of
  sight of one spot uses the tiles around the middle of the way, up to 40 km. The line of
  sight ignores the ground just before the landmark (`targetMarginM`, 8 % of the distance, 300 m
  to 1.5 km), because a DEM smooths a summit.
- The horizon of a spot takes about a second in WebAssembly, so the app keeps it for each spot and
  shows its progress. The photos of a list are drawn one after the other.
- Terrarium is a surface model in many places (buildings and forests), so a spot in a forest can be
  "blocked" by the trees of the model.
- All dates and times of a shot are in the time zone of its spot (the nearest place of the base
  map).
