# Changelog

The changes in the iOS app Sternstunde (starradar before) that a user notices. Each release has
the tag `sternstunde-ios-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

## 0.4.0 - 2026-12-21

- The panel at the bottom keeps its size and its place when the phone turns, when the time changes, or when another
  thing is in the ring. The shown date and time are always there.
- The name in the panel is calm: another thing must be in the ring for a moment before its name comes. While the panel is
  open, or while you look at another time, the panel stays with its thing. The cross lets it go.
- Facts: "About Sirius" in the panel shows how far away a star is, when its light left, its true brightness, and for the
  well-known stars their age. The sun, the moon, and the planets have facts too.
- Galaxies, nebulae, and star clusters, for example the Andromeda Galaxy, the Orion Nebula, and the Pleiades: in the sky,
  in the ring, and in the search, also by the number ("M31").
- The settings have their own button, the gear at the top right. They are on one sheet, with the red light first.
  The place button opens only the place.

## 0.3.0 - 2026-12-20

- A new frame for the sky: the place is at the top left, the compass at the top right, and one panel at the
  bottom. The row of six buttons is gone.
- Point at a bright star, a planet, or the moon, and its name is there: the object in the ring has its name, its kind, and its set in the
  panel, and its constellation gets brighter. A tap still names any other object, and an arrow leads to it.
- The night is a strip from dusk to dawn with the height of the object. Drag it to choose a time, or tap
  "Now". Pull the panel up to see where the object is in words, when it is the best, until when it is up, and its
  height over the year. A drag on the strip of the year chooses a day.
- "Go to its best time" shows the sky when the object is the highest.
- Find opens with what is up now, the highest first, with the height of each thing over the night.
- The compass tells you when it is rough: it turns yellow. One tap starts the new alignment: put the moon, a
  bright star, the ridge, or a landmark in the ring, hold still, done. "Undo" takes it back. The alignment with
  a tap is in the settings.
- The path of the sun, the moon, or a planet in the ring is always there.
- The first start asks one question: where you are. The app asks for your location only after the tap.
- The place and the settings are on one sheet, in the colors of the app. At night, the red light is the first switch, and the app offers it
  one time when it is fully dark. The red light also covers the sheets.
- If the camera or your location is not allowed, the app has a link to the settings, and the drawn sky stays.
- The red light also covers the maps.
- A new alignment corrects a wrong one fully, and the heading stays there.
- A day that you choose stays the same day when midnight passes.

## 0.2.0 - 2026-12-06

- A tap selects the object under the finger. Before, the tap was off by the top border of the
  screen (about 60 points on an iPhone with a Dynamic Island), so some stars could not be selected.
  Align had the same error.

## 0.1.0 - 2026-12-03

- The settings have a link to the privacy policy.
- On the iPad, the app also turns when the iPad is upside down.
- Align now finds the object that you tap in the camera image, also when the heading is far off.
  Before, it took the object that the app drew near the tap, so a wrong heading often gave
  "Tap a bright star" or an alignment with the wrong star. Select an object first (for example
  Find → Moon), and Align uses it. A tap before the camera is ready now shows a message.
- Tap the sun, the moon, or a planet, and choose "Show path (24 h)" to see its path from 12 hours
  before to 12 hours after the selected time, with the full hours. The parts behind the terrain or
  below the horizon are dashed. The settings have the same switch.
- The sky no longer jumps once per second while the compass calibrates itself after the start.
  The heading now glides to each new estimate in less than a second. The view still follows a
  turn of the phone at once.
- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the phone, else of the country of its region.
- The first version, with the features of the Android app: the stars to magnitude 6 (size from
  the brightness, color from the temperature), the 88 constellations with their lines and names,
  the planets, the moon with its phase, the sun, and the Milky Way, in the direction of the phone,
  also on the camera image. The sky gets dark with the twilight, so the stars come out in the order
  that the eye sees them.
- The real horizon: the terrain of the place hides the stars behind the mountains, and a tapped
  object shows its rise and set over the terrain.
- Tap a star, a planet, the moon, or a constellation for its name, brightness, height, and rise
  and set. "Find" searches the stars, the planets, and the constellations, and an arrow at the
  border of the screen leads to the object.
- "Align": tap a bright star, a planet, or the moon to correct the heading of the compass.
- Pinch to zoom the sky view, and tap two times to reset the zoom.
- The time panel, the place panel with the offline map and "Keep offline", and a red light that
  keeps the eyes adapted to the dark.
