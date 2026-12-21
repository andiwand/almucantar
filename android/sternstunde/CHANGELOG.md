# Changelog

The changes in the Android app Sternstunde that a user notices. Each release has the tag
`sternstunde-android-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

- The kept lens correction in the settings is readable: its text was black on the dark sheet.

## 0.7.0 - 2026-12-21

- The panel at the bottom keeps its size. It does not grow or shrink when you turn the phone, change the
  day or the time, or find another star. In landscape, the details open beside it.
- The name in the panel is calm: another star must stay in the ring for a moment. While the panel is
  open, or while you look at another time, the panel stays with its star until you tap the cross.
- Facts about the stars, the planets, the sun, and the moon: how far away they are, when their light
  left, how bright they really are, and for the well-known ones the age or the size. Pull the panel
  up and tap "About".
- 15 galaxies, nebulae, and star clusters, for example the Andromeda Galaxy, the Orion Nebula, and the
  Pleiades. The search also finds them by their number, for example "M31".
- The settings have their own button at the top right, the gear. The panel of the place has only the
  place.
- A star behind the mountains now shows when it rises, not until when it is up.

## 0.6.0 - 2026-12-20

- A new look: the sky has the whole screen. The place is at the top left, the compass at the top
  right, and the rest is in a panel at the bottom.
- Point the phone at something, and the panel tells its name, what it is, and until when it is up. Its
  constellation is brighter than the others. A tap holds a star; the cross goes back to the ring.
- The time is a strip with the height of the star over the night, from dusk to dawn. Drag it to go to another time. Pull
  the panel up to see where the star is, when it is best, and the year. "Go to its best time" shows
  the sky at that moment.
- The search opens with what is up now, the highest one first, or with the coming night by day.
- A new alignment: tap the compass, put the star that the app names in the ring, tap "It's in the
  ring", and hold still. The camera finds the sun and the moon without that tap. "Undo" goes back to the
  direction before.
- The compass is yellow when it needs an alignment.
- The red light is the first switch in the panel of the place at night, and the app offers it once
  when it is dark. It also covers the settings now.
- The path of the sun, the moon, and a planet is always visible when it is in the ring.
- The first start asks where you are, and it asks for a permission only after your tap.
- The lens check is now under "Camera lens, privacy, sources" in the panel of the place, and also the
  old alignment, as "Line up with a tap".
- The strips work with a screen reader and with a keyboard.
- "Use my location" asks for the precise location, for the alignment with the ridge or a landmark. The
  app also works with the approximate one. The location stays on your phone.
- A new alignment corrects a wrong one fully, and "Undo" always goes back to the heading before it.
- One step of the date is always one night, also near dawn.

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
