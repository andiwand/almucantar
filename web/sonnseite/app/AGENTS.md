# AGENTS.md — the PWA of sonnseite

The web app sonnseite: Vite, TypeScript, the core as the npm package `@almucantar/core`
(`core/wasm`), and the shared code `@almucantar/web-shared` (`../shared`). It is a package of the
npm workspace `web/` (see [`../AGENTS.md`](../../AGENTS.md)). GitHub Pages serves the app under
`/app/` of the website.

## Layout

| Path            | What                                                                                                   |
| --------------- | ------------------------------------------------------------------------------------------------------ |
| `src/main.ts`   | The app: the markup of the screens, state, the frame (projection and drawing), the strips, the sheets. |
| `src/mark.ts`   | The text of the bar above the dock: the answer for the mark.                                           |
| `src/year.ts`   | The answer for the whole year: the seasons with the sun above the mark.                                |
| `src/style.css` | The colors of the day and the answer. The frame is `@almucantar/web-shared/frame.css`.                 |
| `public/`       | The manifest, the icon (`assets/sonnseite-logo.svg`), and the service worker.                          |
| `index.html`    | The page: the video, the sky, and a `#ui` that `main.ts` fills.                                        |

## Build and test

Run these commands in `web/` (the workspace), not here:

```sh
npm ci
npm test -w sonnseite/app
npm run build -w sonnseite/app
npm run format:check -w sonnseite/app
```

`npm run dev -w sonnseite/app` serves the app. The camera and the sensors need HTTPS (or `localhost`).

## Notes

- The orientation comes from `deviceorientationabsolute` (Chrome on Android) or from
  `deviceorientation` with `webkitCompassHeading` (iOS, after a permission prompt). Both are
  magnetic, so the heading offset starts at the declination, and "Line up" corrects it through the
  heading filter of the core (`lineUp.ts`, `aimHold.ts`, and `heading.ts` of the shared package).
- The browser gives no camera calibration, so the field of view is a slider ("Camera lens" in the
  settings, behind the gear).
- Nothing moves by itself: the bar `#answer` and the dock keep their size and their place while the
  phone turns, the time changes, or the terrain arrives. Only a pull or a tap on the dock opens `#fold`.
- Without sensors (a computer), the user drags or uses the arrow keys to look around.
- The app asks for a permission only after a tap: the location and the sensors at the first start,
  the camera at the camera button or at "Line up".
- The core runs on the main thread. A frame needs less than a millisecond; the
  year of the mark is slower, and it runs only when the user opens it. The values are plain
  objects, so a Web Worker is possible later.
- The terrain uses the Terrarium tiles, not the Copernicus tiles of the native apps, because
  the Copernicus bucket sends no CORS headers. The tile cache has its own Cache Storage name, so
  the service worker does not delete it when a new build activates.
- The place is the location of the device, a place that the user dropped on the map (the Place
  panel), or the last place (in `localStorage`). A dropped place stays until the user presses
  "Use my location". All days and times use the time zone of the place (`zone.ts` of the shared package); a dropped
  place gets the time zone of the nearest place of the base map.
- `vite.config.ts` allows the repository root, because the app reads the WASM build of the core,
  `assets/basemap/`, and `web/shared/`.
- Formatting: prettier (`npm run format`).
