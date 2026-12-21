# Changelog

The changes in the PWA of sternstunde that a user notices. Each release has the tag
`sternstunde-pwa-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

## 0.5.0 - 2026-12-21

- The panel at the bottom keeps its size and its place while the phone turns or the time changes. The
  open panel, too: it scrolls, and it shows the details, the night, and the year.
- The name in the panel is calm: another object must be in the ring for a quarter of a second. While the
  panel is open, or at another time than now, the object stays, and the ring follows it. An object from a
  tap or from the search stays until a tap on the cross.
- "About Sirius" folds out the facts: the distance, when its light left, the true brightness, and the
  age, if it is known. There are facts for the stars, the planets, the sun, and the moon.
- 15 galaxies, nebulae, and star clusters, for example the Andromeda Galaxy and the Orion Nebula: in the
  sky, in the ring, and in the search, also by their number ("M31").
- A new button at the top right opens the settings, with the red light first. Before, they were behind
  the place. The sheet of the place now has only the place.

## 0.4.0 - 2026-12-20

- A new design. The sky fills the screen, and the object in the ring gets its name without a tap: the
  panel at the bottom shows what it is and until when it is up. Its constellation is brighter.
- The time is the shape of the night, from dusk to dawn, with the height of the object. The user drags
  it. A pull up, or a tap on the name, shows the details: where it is (in words and in fists at the
  arm's length), the best time with one button to go there, and the date.
- The search opens with what is up now, the highest first. In the day, it shows what is up at dusk.
- A new alignment, "Line up": put the moon, a bright star, or a planet into the ring and hold the phone
  still for one and a half seconds. By day it is the sun. Without them, the app offers the line of the
  mountains or a landmark on the map. "Undo" takes a wrong result back.
- The compass button is yellow with the error while the direction is not sure.
- The first start asks one question, "Where are you?", and no permission before the tap.
- The settings are in the sheet behind the place, at night with the red light first. The app also
  offers the red light one time when the sky is fully dark. The path of the sun, the moon, or a planet
  in the ring is now always on. The alignment with a tap is under "Camera lens".
- All strips work with the keyboard and the screen reader. The arrow keys look around, and plus and
  minus zoom.
- "Line up" asks for a tap only where the camera cannot decide: a tap holds for 3 seconds. After
  "Undo", turn away and aim again. The texts are the same in the three apps and on the phones.
- "Line up" with a landmark uses the real error of your location, and it refuses a landmark that is too
  near. With a rough location, it does not offer the line of the mountains.
- The camera stops at once when you close the alignment early.
- The search says in words where an object is, and says if nothing has the name.
- The sheet behind the place has the privacy policy, and "Keep the terrain offline" as a button.
- "Line up" finds the sun or the moon in the ring also if the old direction is very wrong, and it then
  corrects the direction fully.
- "Line up with a tap" has a "Cancel" button, and it ends when the camera stops or the time changes.
- A chosen day stays at its date when midnight passes.
- The strips also work in Safari before version 16.

## 0.3.1 - 2026-11-28

- Align now finds the object that you tap in the camera image, also when the heading is far off.
  Before, it took the object that the app drew near the tap, so a wrong heading often gave
  "Tap a bright star" or an alignment with the wrong star. Select an object first (for example
  Find → Moon), and Align uses it. A tap before the view is ready now shows a message.

## 0.3.0 - 2026-11-09

- The path of the sun, the moon, or a planet: tap the body, then "Show path (24 h)" on its card.
  The path shows the 24 hours around the selected time, with a dot and the hour at each full hour
  of the place. The part below the horizon or behind the terrain is a faint dashed line. The
  setting "Path of the sun, the moon, or a planet" in the time panel also shows or hides it.

## 0.2.0 - 2026-11-07

- Without a location and without a last place, the app uses the most probable place: the main
  city of the time zone of the browser, else of the country of its language. Vienna is no longer the fixed
  default place.

## 0.1.0 - 2026-11-05

- The first version: the stars to magnitude 6 (size from the brightness, color from the
  temperature), the 88 constellations with their lines and names, the planets, the moon with its
  phase, and the Milky Way, in the direction of the phone or in a sky view that you drag. The sky
  gets dark with the twilight, so the stars come out in the order that the eye sees them.
- The real horizon: the terrain of the place hides the stars behind the mountains, and a tapped
  object shows its rise and set over the terrain.
- Tap a star, a planet, the moon, or a constellation for its name, brightness, height, and rise
  and set. "Find" searches the stars, the planets, and the constellations, and an arrow at the
  border of the screen leads to the object.
- "Align": tap a bright star, a planet, or the moon to correct the heading of the compass.
- The time panel: another date and time, the constellation lines, the terrain, and a red light
  that keeps the eyes adapted to the dark.
- The place panel of Sonnseite: search a place or tap it on the offline map, and keep the terrain
  of a place offline. The app works offline after the first visit.
- A tapped star without a proper name shows its number in the Bright Star Catalogue (HR). Before,
  it showed its place in the list of the app as an HR number, which was wrong.
