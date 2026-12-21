# Changelog

The changes in the PWA of Sonnseite (the name was Sunradar up to 0.1.0) that a user notices. Each
release has the tag `sonnseite-pwa-vX.Y.Z` (`sunradar-pwa-vX.Y.Z` up to 0.1.0). The rules are the
same as in `core/CHANGELOG.md`.

## Unreleased

- The line of the time in the strip of the day ends at the curve of the sun, and no longer at the top
  of the strip. So its height is the height of the sun.

## 0.6.0 - 2026-12-21

- The panel at the bottom keeps its size and its place while the phone turns or the time changes. The
  open panel, too. "Now" comes and goes in its own place.
- The answer is in a bar above the panel, and no longer in a box beside the mark. A tap on it shows the
  whole year, as before.
- A new button at the top right opens the settings. Before, they were behind the place. The sheet of the
  place now has only the place.
- The sky below high mountains has no gap.

## 0.5.0 - 2026-12-20

- A new design. The sky fills the screen, with a small set of buttons: the place, the compass, and
  the camera. The answer is at the mark in the middle of the screen: the time when the sun gets
  there. The time is the shape of the day at the bottom, and the user drags it. A pull up on this
  panel shows the year.
- A new alignment, "Line up": put the sun into the ring and hold the phone still for one and a half
  seconds. The app finds the sun in the camera image. Without the sun, the app offers the moon, a
  bright planet, the line of the mountains, or a landmark on the map. "Undo" takes a wrong result
  back.
- The compass button is yellow while the direction is not sure, and it shows the error in minutes of
  the sun. The path is then a soft band, and the time says "about".
- A tap on the answer shows the whole year: from when to when the sun is above the mark, and a button
  for each of these dates, the next one first.
- The first start asks one question, "Where are you?", and no permission before the tap.
- The settings are in the sheet behind the place: the mountains, the longest and the shortest day, and
  the lens of the camera. The alignment with a tap on the sun is there too.
- All strips work with the keyboard and the screen reader, and the arrow keys look around.
- "Line up" asks for a tap only where the camera cannot decide: a tap holds for 3 seconds. After
  "Undo", turn away and aim again. The texts are the same in the three apps and on the phones.
- "Line up" with a landmark uses the real error of your location, and it refuses a landmark that is too
  near. With a rough location, it does not offer the line of the mountains.
- The camera stops at once when you close the alignment early.
- The sheet behind the place has the privacy policy, and "Keep the terrain offline" as a button.
- "Line up" finds the sun or the moon in the ring also if the old direction is very wrong, and it then
  corrects the direction fully.
- "Line up with a tap" has a "Cancel" button, and it ends when the camera stops or the time changes.
- A chosen day stays at its date when midnight passes.
- The strips also work in Safari before version 16.
- With a rough compass, the answer gives no time for a sun that is behind the mountains.

## 0.4.0 - 2026-12-19

- The button "Camera" keeps its name and is dark while the camera is on. Before, it changed to "Sky".
- Shorter and clearer texts, for example "Compass ±4°" in place of "Heading ±4°".

## 0.3.0 - 2026-11-07

- The app has a bright look of the day, like the website: in the sky view the sky has the colors
  of the height of the sun, with a glow around the sun and a light ground. The panels are warm
  white with dark text, and the main button is sun yellow.
- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the browser, else of the country of its language. Vienna is no longer the fixed
  default place.

## 0.2.0 - 2026-11-05

- Sunradar has the new name Sonnseite, the Austrian word for the sunny side of a valley.
- The web app has a new address: <https://andiwand.github.io/almucantar/sonnseite/app/>, and the
  website is at <https://andiwand.github.io/almucantar/sonnseite/>. The repository has the new name
  almucantar, because it holds more than one app. An installed app from an old address does not
  update: install it again from the new address.

## 0.1.0 - 2026-11-03

- The Place panel looks like a map app: a full-screen map, a rounded search bar with a back arrow,
  results with the country, round map buttons, a pin, and a card with the place, its time zone, and
  "Keep offline".
- The terrain loads much less data: first coarse tiles (about 400 KB), and the detailed tiles near
  the place only where the terrain is higher than 1°. Berlin needs 0.4 MB, Vienna 1.4 MB, and no
  place needs the 9 MB of before.
- "Keep offline" in the Place panel: the app downloads the terrain of the place for a trip and
  keeps it. The cache does not remove these tiles, and "Remove" releases them.
- The Place panel: search a place or tap it on a map, also offline. The map is in the app
  (Natural Earth). The app keeps the last place, and the times use the time zone of the place.
- The terrain horizon: the sky view shows the mountains around the place, and the sun path is
  dimmer where the terrain hides the sun. The status shows when the sun comes over the terrain
  and goes behind it. The app downloads the elevation tiles (AWS Terrain Tiles) once and keeps
  them, also offline. A setting in the time panel switches the terrain off.
- The sky view shows the moon with its phase. The lit part faces the sun.
- The offline cache includes the scripts and WebAssembly on the first visit. A new version
  activates only when no page of the old version is open, so an open page keeps its cached
  assets. Cache cleanup removes the cache of earlier versions and preserves other apps on the
  same site.
- Location access works without orientation sensors and after a sensor permission denial.
- An uncalibrated compass on iOS (heading -1) no longer gives a wrong heading.
- Camera requests cannot overlap. A failed video start releases the camera.
- Alignment near the zenith or nadir shows a message. Crosshair dates refresh at midnight.
- The first version: the sky view with the path of the sun, the hours, the horizon, the
  solstice paths, and the time when the sun is in the direction of the crosshair, with the
  dates for the crosshair. A time panel for another date and time.
- Sensors: the absolute device orientation (Chrome on Android) or the compass heading (iOS).
  On a computer, drag to look around.
- The camera with a slider for the field of view, and the alignment of the heading with the
  sun.
- Works offline after the first visit.
