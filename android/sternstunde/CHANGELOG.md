# Changelog

The changes in the Android app Sternstunde that a user notices. Each release has the tag
`sternstunde-android-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

## 0.5.1 - 2026-12-19

- The sky points in the right direction after you leave the app and open it again. Before, it could be
  wrong by any angle, also by 180°. Align again after you open the app, because Android can forget
  the direction of the alignment.
- The lens check works after a large correction of the heading. Before, the first tap still had
  the heading from before the alignment, so the taps did not agree and Done kept nothing.
- The lens check keeps nothing if all taps are near one place in the image, because such taps
  cannot measure the lens.

## 0.5.0 - 2026-11-28

- Lens check: after an alignment, tap more bright objects in the camera image, best near the
  edges and the corners. The app fits the focal length and the roll of the camera image, and
  shows how far off the objects are with the heading alone and with the fit. Done keeps the
  correction if the taps agree. The settings show the correction and can reset it.
- The camera overlay now uses the lens values of each camera frame: the focal length for the
  current focus, and the real mode of the distortion correction, because some phones correct the
  distortion although the app asks them not to.
- Align now finds the object that you tap in the camera image, also when the heading is far off.
  Before, it took the object that the app drew near the tap, so a wrong heading often gave
  "Tap a bright star" or an alignment with the wrong star. Select an object first (for example
  Find → Moon), and Align uses it. A tap before the camera is ready now shows a message.

## 0.4.1 - 2026-11-15

No changes that a user notices.

## 0.4.0 - 2026-11-09

- Tap the sun, the moon, or a planet, and choose "Show path (24 h)" to see its path from 12 hours
  before to 12 hours after the selected time, with the full hours. The parts behind the terrain or
  below the horizon are dashed. The settings have the same switch.
- The sky no longer jumps once per second while the compass calibrates itself after the start.
  The heading now glides to each new estimate in less than a second. The view still follows a
  turn of the phone at once.

## 0.3.0 - 2026-11-07

- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the phone, else of the country of its language. Vienna is no longer the fixed
  default place.

## 0.2.0 - 2026-11-06

- The settings have a link to the privacy policy.
- The name of your location comes from the offline map of the app ("near" the nearest town), not
  from the geocoder of the phone. So the app sends your location to no service.

## 0.1.0 - 2026-11-06

- The first version: the stars to magnitude 6 (size from the brightness, color from the
  temperature), the 88 constellations with their lines and names, the planets, the moon with its
  phase, the sun, and the Milky Way, in the direction of the phone, also on the camera image. The
  sky gets dark with the twilight, so the stars come out in the order that the eye sees them.
- The real horizon: the terrain of the place hides the stars behind the mountains, and a tapped
  object shows its rise and set over the terrain.
- Tap a star, a planet, the moon, or a constellation for its name, brightness, height, and rise
  and set. "Find" searches the stars, the planets, and the constellations, and an arrow at the
  border of the screen leads to the object. The end of a pinch does not select an object.
- "Align": tap a bright star, a planet, or the moon in the camera image to correct the heading of
  the compass. "Align" switches the camera on, because the alignment compares the drawn object
  with the real one, and it sets the time back to now.
- A star without a proper name shows its number in the Bright Star Catalogue, for example
  "HR 4731".
- The time panel, the place panel with the offline map and "Keep offline", and a red light that
  keeps the eyes adapted to the dark.
