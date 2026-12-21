# Changelog

The changes in the iOS app Sonnseite that a user notices. Each release has the tag
`sonnseite-ios-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

- The line of the time in the strip of the day ends at the curve of the sun, and no longer at the top
  of the strip. So its height is the height of the sun.

## 0.5.0 - 2026-12-21

- The panel at the bottom keeps its size and its place when the phone turns, or when the day or the time changes. In
  landscape, it stays on the left side and leaves the mark free.
- The time when the sun is above your mark is in a bar above the panel, not in a box beside the mark. A tap on the bar
  still opens the answer for the whole year.
- The panel of the year has the sunrise and the sunset, and the times over the mountains.
- The settings have their own button, the gear at the top right. They are on one sheet. The place button opens only the
  place.

## 0.4.0 - 2026-12-20

- A new frame for the sky: the place is at the top left, the compass at the top right, and the time at the
  bottom. The menus and the two rows of buttons are gone.
- The day is a strip with the height of the sun. Drag it to choose a time, or tap "Now". Pull the panel up
  for the strip of the year.
- The time when the sun is above your mark is in a bubble next to the mark. A tap on it shows the answer
  for the whole year: a chart with the two dates, and a button for each that shows it in the sky. If the sun is behind
  the mountains at that time, the bubble says so.
- The compass tells you when it is rough: it turns yellow, says the error in minutes, and the path of the
  sun becomes a soft band. One tap starts the new alignment: put the sun, the moon, a planet, the ridge, or a
  landmark in the ring, hold still, done. "Undo" takes it back. The alignment with a tap is in the settings.
- The first start asks one question: where you are. The app asks for your location only after the tap.
- The place and the settings are on one sheet, in the colors of the app. The paths of the longest and the shortest day
  have a switch, and the terrain that you keep offline has its own page.
- In landscape, the panel is in a corner on the side away from the sun. All panels follow the text size, and
  VoiceOver and a keyboard can move the strips.
- If the camera or your location is not allowed, the app has a link to the settings, and the drawn sky stays.
- A new alignment corrects a wrong one fully, and the heading stays there.
- A day that you choose stays the same day when midnight passes.

## 0.3.0 - 2026-12-19

- The box around the sun in the camera image is calm. It stays on the sun, it moves smoothly, and it
  no longer jumps to a reflection or flickers with the glare.
- The button "Camera" keeps its name and is dark while the camera is on. Before, it changed to "Sky".
  "Time" is dark while the sky shows a different time than now.
- An alignment shows only its own buttons, and the one with a landmark has "Cancel" too.
- Shorter and clearer texts, for example "Compass ±4°" in place of "Heading ±4°". The result of an
  alignment goes away after some seconds.

## 0.2.0 - 2026-12-06

- A tap on the sun or the moon for the alignment uses the point under the finger. Before, the tap
  was off by the top border of the screen (about 60 points on an iPhone with a Dynamic Island).

## 0.1.0 - 2026-12-03

- The settings have a link to the privacy policy.
- On the iPad, the app also turns when the iPad is upside down.
- The sky no longer jumps once per second while the compass calibrates itself after the start.
  The heading now glides to each new estimate in less than a second. The view still follows a
  turn of the phone at once.
- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the phone, else of the country of its region.
- The app has the bright look of the day of the website and the web app. Without the camera, the
  sky has the colors of the height of the sun, with a glow around the sun and a light ground below
  the horizon. The path of the sun has a dark edge. On a bright sky, the labels and the crosshair
  are dark, so they are easy to see. The panels are warm white with dark text, the buttons are
  capsules, and the Align button is sun yellow.

- The app has the name Sonnseite (sunradar before), the Austrian word for the sunny side of a
  valley, and the bundle ID `at.stefl.sonnseite`.

- The compass uses the magnetic declination of the place from the start. Before, it used the
  declination of Vienna when the app started with the last place or a dropped place, so the
  heading had an error of some degrees far from Vienna.

- The place panel looks like a map app. The map fills the screen. The search bar is at the top,
  with a back arrow and a clear button, and the results show the country below the name. The
  buttons zoom in, zoom out, and "Use my location" are on the right. A card at the bottom shows the
  place, its coordinates, the name of its time zone ("Central European Time"), "Keep offline", and
  the kept places. The place has a map pin, and the place names have a dark halo, so they stay
  readable over the lines.

- The terrain line ignores the terrain nearer than 2 km. The elevation data (Copernicus) includes
  buildings and forests, so a city showed a false wall of several degrees around you. In the centre
  of Vienna, the highest terrain is now 2.3° (the Kahlenberg, 8 km away) in place of 5.6°. The
  mountains stay: in Innsbruck the Nordkette is still 18.9° high. "Keep offline" uses the same rule.

- The terrain downloads much less where it does not matter. The app first downloads only the
  first part of each elevation tile (an overview of about 370 m, about 300 KB of the 2–5 MB of a
  tile) and shows this terrain line at once. Only if the terrain is 1° high or more, it also
  downloads the full tiles near the place (nearer than 25 km). A flat place now needs about 2.5 MB
  in place of about 44 MB, and Innsbruck about 7 MB. "Keep offline" keeps the same data.

- Keep the terrain of a place offline, to prepare a trip. "Keep offline" in the place panel
  downloads all elevation tiles of the place ("Downloading 3/9", then "Ready offline: 9 tiles,
  44 MB"). The download continues when the panel closes. If tiles fail, the panel shows "2 tiles
  missing, try again online". The list "Kept offline" shows each kept place with its tiles and
  their size. The cache never removes the tiles of a kept place, and they do not count toward the
  limit of 400 MB. "Remove" makes them normal cache tiles again.
- The place works fully offline. The new button "Place" opens a search of 7342 places and a map
  (Natural Earth, in the app, no network needed). A tap on the map drops the place. The app keeps
  the last place and starts with it, also offline and without a location permission. A dropped
  place stays until you choose "Use my location".
- All days and times use the time zone of the place: the day of the path, the hours, the time
  panel, the dates of the crosshair, and the sunrise and sunset. A dropped place gets the time
  zone of the nearest place on the map.
- The terrain horizon also loads for a dropped place and for the last place.

- The terrain horizon: a line of the mountains around you, from the Copernicus DEM GLO-90. The
  parts of the sun path behind the terrain are dashed, and the status panel shows the visible
  sunrise and sunset. The app downloads the elevation tiles of the place and keeps them for
  offline use. A setting switches it off. The new menu button (⋮) at the end of the button row
  opens the settings and the credits.

- The hour marks on the path use 24 hours in every locale, as on Android.
- The moon shows its phase. The lit part faces the sun.
- A camera permission reply cannot start capture after the camera view closes.
- Dragging the sky view follows the drag distance, independent of gesture event frequency.
- A sky view that follows the orientation of the phone. It shows the horizon, the cardinal
  points, the path of the sun on the selected day with the full hours, the sun now, and the
  paths at the solstices.
- The camera image below the sky view, with the field of view of the camera.
- The time when the sun is in the direction of the crosshair, with a vertical line from the
  horizon to the sun, and the dates when the sun is in the crosshair.
- A date slider and a time slider.
- A heading filter with the magnetometer. It estimates the error that the OS calibration of
  the magnetometer leaves, so an alignment with the sun, the moon, or a landmark stays and does
  not drift back to the compass heading.
- The moon, and an arrow at the border of the screen that points to the sun when it is not on
  the screen.
- An align menu: with the sun, with the moon, or with a landmark that you pick on a map. Each
  item says why it is not possible now.
- Sun detection: a box around the sun in the camera image. Tap the box to align the heading.
- Without motion sensors (the simulator), drag to look around.
