# Changelog

The changes in the PWA of sternstunde that a user notices. Each release has the tag
`sternstunde-pwa-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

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
