# AGENTS.md — the PWA of sternstunde

The web app sternstunde (PLAN.md 14.2): the stars, the constellations, the planets, the moon, and
the Milky Way in the direction of the phone, over the terrain. Vite, TypeScript, the core
`@almucantar/core`, and the shared code `@almucantar/web-shared`. It is a package of the npm
workspace `web/` (see [`../../AGENTS.md`](../../AGENTS.md)). GitHub Pages serves it under
`/sternstunde/app/`.

## Layout

| Path | What |
|---|---|
| `src/main.ts` | The app: the markup of the screens, the star data, the sky at the selected time (`computeSky`, again once per second), the frame (projection and drawing), the galaxies, nebulae, and star clusters, the dock with the object in the ring, its details, and its facts, the strip of the night, the search, "Line up", and the settings. |
| `src/focus.ts` | The object in the ring: its radius from the field of view, and `pickFocus` with a hysteresis, so the name does not flicker. The rule is in section 7 of the design. Pure, tested in `test/focus.test.ts`. |
| `src/ringHold.ts` | Which object the panel shows (section 8 of the design): another object needs 0.25 s in the ring, an empty ring 0.6 s; the object stays while the dock is open, at another time than now, and for 0.8 s after a drag; a tapped or found object stays until the cross. Pure, tested in `test/ringHold.test.ts`. |
| `src/facts.ts` | The facts of a star from its distance, its magnitude, and the year of the shown time. `test/facts.test.ts` compares the texts with `assets/stars/facts-cases.json`, which all platforms share. |
| `src/words.ts`, `src/night.ts` | Pure functions: the words for a star and a planet; the dusk and the dawn of the strip of the night. |
| `src/path.ts` | The path of the sun, the moon, or the planet in the ring, in the 24 hours around the selected time: the samples every 10 minutes, the split at the visible horizon (`splitAtHorizon`), and the full hours in the time zone of the place. The functions are pure, so `test/path.test.ts` tests them without the core. |
| `src/align.ts` | The old alignment with a tap ("Camera lens"): `pickAlignTarget` finds the tapped object from the direction of the tap (a good altitude, an azimuth with the error of the heading), not from the drawn objects; a selected object comes first. Pure, tested in `test/align.test.ts`. |
| `src/style.css` | The colors of the night, the search, and the red light (`#night`). The frame is `@almucantar/web-shared/frame.css`. |
| `public/` | The manifest, the icon (`assets/sternstunde-logo.svg`), and the service worker (cache prefix `sternstunde:`). |
| `index.html` | The page: the video, the sky, and a `#ui` that `main.ts` fills. |
| `test/` | The start of the app with a mock of the core, the offline cache of the service worker, the object in the ring, and the path of a body. |

The star data is `assets/stars/stars.json` (see `assets/stars/README.md`). `@almucantar/web-shared/stars`
decodes it, and gives the size, the color, and the faintest magnitude of the sky.

## Build and test

Run these commands in `web/` (the workspace):

```sh
npm ci
npm test -w sternstunde/app
npm run build -w sternstunde/app
npm run format:check -w sternstunde/app
```

`npm run dev -w sternstunde/app` serves the app. Build `core/wasm` first.

## Notes

- A frame calls `projectPoints()` once for all stars (about 0.6 ms) and draws the stars down to
  `limitingMagnitude()` of the altitude of the sun. `starPositions()` runs once per second (about
  1 ms), because the stars move 0.004° per second.
- A constellation segment needs both stars on the screen (a valid projection). This is simpler and
  faster than clipping each line, and the eye does not miss a cut segment at the border.
- An object below the horizon or behind the terrain is dim, not hidden, so the user can find it.
- The settings are in localStorage with the prefix `sternstunde-`, and the terrain cache has its own
  names (`sternstunde-terrain`), because the apps of the site share localStorage.
- The path of a body has 145 samples and about 24 hours, so the app calculates it again only for
  a new target, place, terrain, time zone, or step of 10 minutes. A frame only projects it.
- A tapped object and an object from the search stay in the panel until a tap on the cross. An arrow
  leads to an object that is not on the screen.
- Nothing moves by itself: each line of the dock has a fixed height, and the open part has a fixed
  height and scrolls. A new row must have its place for each object, also without a value.
- The settings are behind the gear at the top right (`settingsSheet.ts` of the shared package).
- The alignment takes only objects to magnitude 2.5, because the user must see them in the sky.
