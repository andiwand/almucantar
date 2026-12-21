# Changelog

The changes in the Android app Sonnseite (the name was Sunradar up to 0.2.0) that a user notices.
Each release has the tag `sonnseite-android-vX.Y.Z`. The rules are the same as in
`core/CHANGELOG.md`.

## Unreleased

- The line of the time in the strip of the day ends at the curve of the sun, and no longer at the top
  of the strip. So its height is the height of the sun.
- The kept lens correction in the settings is readable: its text was black on the dark sheet.

## 0.8.0 - 2026-12-21

- The panel at the bottom keeps its size. It does not grow or shrink when you turn the phone or change
  the day or the time. In landscape, it stays at the left.
- The time at your mark is now in a bar above the panel, and not beside the mark. Tap it to see the
  whole year.
- The settings have their own button at the top right, the gear. The panel of the place has only the
  place.

## 0.7.0 - 2026-12-20

- A new look: the sky has the whole screen. The place is at the top left, the compass at the top
  right, and the time is in a panel at the bottom.
- The day is a strip with the height of the sun. Drag it to go to another time. Pull the panel up to
  see the year and to go to another day. "Now" goes back to the present.
- The time when the sun is at your mark stands beside the mark. Tap it to see the whole year: from
  when to when the sun is above your mark, and the two dates when it goes through it.
- A new alignment: tap the compass, put the sun in the ring, and hold still. There is nothing else to
  tap. The app takes the moon, a bright planet, the mountains, or a landmark if it cannot use the
  sun. If the camera cannot find the target, you tap "It's in the ring". "Undo" goes back to the
  direction before.
- The compass is yellow when it needs an alignment, and it tells the error in minutes of the sun. The
  path is then a soft band, and the time at your mark is rounded.
- The first start asks where you are, and it asks for a permission only after your tap.
- The settings are in the panel of the place. You can switch off the paths of the longest and the
  shortest day. The lens check is now under "Camera lens, privacy, sources", and also the old
  alignment, as "Line up with a tap".
- The time at your mark also tells when the sun is behind the mountains.
- The strips work with a screen reader and with a keyboard.
- "Use my location" asks for the precise location, for the alignment with the ridge or a landmark. The
  app also works with the approximate one. The location stays on your phone.
- A new alignment corrects a wrong one fully, and "Undo" always goes back to the heading before it.
- A chosen day stays the same day when midnight passes.

## 0.6.0 - 2026-12-19

- The sky points in the right direction after you leave the app and open it again. Before, it could be
  wrong by any angle, also by 180°. Align again after you open the app, because Android can forget
  the direction of the alignment.
- The box around the sun in the camera image is calm. It stays on the sun, it moves smoothly, and it
  no longer jumps to a reflection or flickers with the glare.
- The button "Camera" keeps its name and is dark while the camera is on. Before, it changed to "Sky".
  "Time" is dark while the sky shows a different time than now.
- An alignment shows only its own buttons, and the one with a landmark has "Cancel" too.
- Shorter and clearer texts, for example "Compass ±4°" in place of "Heading ±4°". The result of an
  alignment goes away after some seconds.
- The alignment with a landmark switches the camera on.
- Lens check: after an alignment with the sun or the moon, turn the phone so the sun or the moon
  is near an edge or a corner of the image, and tap it again, at a few places. The app fits the
  focal length and the roll of the camera image, so the path stays in place up to the edges.
  Done keeps the result if the taps are far enough apart and agree. The settings show the
  correction, with "Reset". A tap on the box of the detected sun also starts the lens check.
- The camera overlay now uses the lens values of each camera frame: the focal length for the
  current focus, and the real mode of the distortion correction, because some phones correct the
  distortion although the app asks them not to.

## 0.5.2 - 2026-11-15

No changes that a user notices.

## 0.5.1 - 2026-11-09

- The sky no longer jumps once per second while the compass calibrates itself after the start.
  The heading now glides to each new estimate in less than a second. The view still follows a
  turn of the phone at once.

## 0.5.0 - 2026-11-07

- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the phone, else of the country of its language. Vienna is no longer the fixed
  default place.

## 0.4.0 - 2026-11-06

- The settings have a link to the privacy policy.
- The name of your location comes from the offline map of the app ("near" the nearest town), not
  from the geocoder of the phone. So the app sends your location to no service.

## 0.3.0 - 2026-11-06

- Sonnseite has the bright look of the day of the website. Without the camera, the sky has the
  colors of the height of the sun, with a glow around the sun and a light ground. The path of the
  sun has a dark edge, and by day the labels and the crosshair are dark, so they are easy to see.
  The panels are warm white with dark text, and the main button is sun yellow.
- Sunradar has the new name Sonnseite, the Austrian word for the sunny side of a valley. The app
  has the new ID `at.stefl.sonnseite`, so Android installs it as a new app: remove Sunradar
  yourself. The stored place and the settings do not move to the new app.

## 0.2.0 - 2026-11-03

- The place panel looks like a map app: a rounded search bar with a back arrow, results with the
  country, round map buttons, a pin, and a card with the place, its time zone, and "Keep offline".
- The icons of the system bars are always light, also when the system uses its light theme.
- The terrain horizon ignores the terrain nearer than 2 km. The elevation data of Copernicus
  includes buildings and forests, so a city gave a false wall of several degrees around you (5.6°
  in the centre of Vienna). Now the centre of Vienna shows the Wienerwald in the northwest at 2.3°.
  The check that decides about the full data and "Keep offline" use the same rule.
- The terrain horizon downloads much less data where the terrain does not matter. First the app
  downloads only the first part of each tile (about 300 KB, with samples about 370 m apart) and
  shows this coarse terrain at once. Only if the terrain reaches 1° above the horizon somewhere, it
  downloads the full data of the tiles nearer than 25 km. A flat place needs about 3 MB in place of
  about 44 MB, Vienna about 12 MB, and Innsbruck about 7 MB. "Keep offline" keeps the same data.
- "Keep offline" in the place panel downloads the elevation data of the place (100 km around it),
  so you can prepare a trip. The panel shows the progress ("Downloading 3/9") and the result
  ("Ready offline: 9 tiles, 44 MB"). The download continues when you close the panel. The list of
  the kept places shows the name, the number of tiles, and the size. The app never removes the data
  of a kept place, and this data does not count toward the limit of 400 MB. "Remove" makes the data
  a normal part of the cache again.
- The alignment with a landmark also works with a dropped place, for example offline without GPS.
- The place works offline. The new button "Place" (or a tap on the place in the status) opens a
  search of 7342 places and a map of Natural Earth that is in the app. A tap on the map drops the
  place. The app keeps the last place and starts with it, also offline and without the location
  permission. A dropped place stays until you choose "Use my location".
- All days and times use the time zone of the place, not of the device: the path, the hour labels,
  the time panel, the crosshair dates, and the sunrise and sunset. The status shows the zone if it
  is not the zone of the device.
- The terrain horizon also works for a dropped place and for the last place.
- The settings button (⋮) is the last button of the bottom row.
- The terrain horizon: the app downloads the elevation data of Copernicus DEM GLO-90 for 100 km
  around the device location and draws the mountains as a line on the sky and on the camera
  image. The parts of the sun path behind the mountains are dim and dashed. The status shows the
  visible sunrise and sunset over the terrain. The app keeps the data (at most 400 MB) and checks
  it with the server after 180 days; it works offline with the data that it has. The new
  settings (⋮) can switch the terrain horizon off, and show the credits of the data.
- The moon shows its phase. The lit part faces the sun.
- The sun path, hour labels, and crosshair dates refresh when the device time zone changes.
- Alignment near the zenith or nadir shows a message instead of closing the app.
- The landmark map keeps polar locations within its bounds.
- Sun detection connects adjacent pixels in images with one sampled column.
- The heading filter estimates the bias of the magnetometer. After an alignment with the sun,
  the moon, or a landmark, the heading stays aligned and does not drift back to the compass
  heading. The app reads the raw magnetometer and calibrates it itself; the OS calibration is
  only the first guess.
- The heading accuracy is more realistic: the compass alone shows about ±5–10°, and better
  values need an alignment or some rotation of the phone.

## 0.1.0 - 2026-11-01

- A sky view without camera. It follows the orientation of the phone (rotation vector
  sensor) and shows the horizon, the cardinal points, the path of the sun today with the
  full hours, and the sun now.
- Auto mode: the crosshair shows the time when the sun is there today, or "The sun does not
  pass here today".
- The place comes from the coarse location. Without it, the app uses the main city of the
  time zone, and it says so. The app shows the nearest town and the error of the location
  as a power of ten, with the error that it causes on the sky.
- Camera mode: the "Camera" button shows the overlay on the image of the back camera. The
  overlay uses the lens calibration of the device (`LENS_INTRINSIC_CALIBRATION` and
  `LENS_DISTORTION`, with the distortion correction of the camera switched off), or else the
  focal length and the size of the sensor. The status shows which one.
- The app rotates with the screen, and the overlay stays correct in landscape. The activity
  handles the rotation itself, so the camera does not restart.
- Lines no longer flicker when the phone turns.
- The heading comes from a filter: the game rotation vector (no magnetometer, so steel does
  not disturb it), one magnetometer measurement per second, and an alignment with the sun:
  in camera mode, tap "Align with the sun" and then the sun. The status shows the heading
  accuracy in color.
- A new layout: readable panels on the camera image, labels that stay upright relative to
  the horizon, ticks on the horizon, sunrise and sunset marks, a dashed night path, and an
  arrow at the border of the screen when the sun is outside the view.
- A vertical line through the crosshair shows the direction, and the readout gives the time
  when the sun is in that direction, with its height. When the phone lies flat, the line
  is hidden. If the crosshair is in the band that the sun reaches in a year, the readout
  also lists the dates when the sun is in the crosshair.
- Time and date: the "Time" panel moves the view to another date (±6 months) and time.
  The paths of the solstices show as faint guide lines.
- Sun detection: in camera mode, a box marks the sun in the image ("Sun ✓" when the overlay
  agrees within 1°, else "Sun · tap to align"). A tap on the box aligns the heading.
- "Align" explains each option ("The sun is below the horizon", "Needs your location"), and
  the alignment with the sun or the moon switches the camera on by itself.
- The vertical line goes from the horizon to the crossing with the path.
- The camera preview now follows a rotation of the screen without a restart (the target
  rotation of the use cases was not set before).
- Align with the moon (tap it), or with a landmark: pick it on an OpenStreetMap map, point
  the crosshair at it, and press "Aligned". The moon shows on the overlay.
- The crosshair no longer shows "The sun does not pass here today". Instead, the app marks
  the point of today's path that is nearest to the crosshair and shows its time large, with
  the angle to the crosshair.
- The status shows the magnetic declination, the accuracy of the compass, and the times of
  sunrise and sunset.
