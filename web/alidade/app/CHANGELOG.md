# Changelog

The changes in the PWA alidade that a user notices. Each release has the tag
`alidade-pwa-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

## 0.4.0 - 2026-12-21

- A new button at the top right of the start page opens the settings: the lens of the camera, the
  privacy policy, and the sources. Before, they were below the kept shots.
- The panel of the live view does not change when "Now" comes and goes.

## 0.3.0 - 2026-12-20

- A new design. The plan is one sentence, for example "The moon behind Großglockner from where I am".
  A tap on an underlined word changes it, and the dates follow below at once.
- The shot fills the screen. A dial sets the focal length, and a strip with the light of the sky sets the
  time. One main button follows the plan: keep the shot, navigate, then the live view.
- The bookmark opens the kept shots and the kept places.
- The live view shows the path of the subject in the camera, the place where it meets the landmark, and
  the time until then. "Line up" aligns the compass with the sun, the moon, a planet, the mountains, or a
  landmark, and "Undo" takes a wrong result back.
- "Wherever it works" shows the line of the spots on the map. If there is no spot, the map says so.
- "Share" gives the photo with the time and the spot.
- The first start asks one question, "Where are you?", and no permission before the tap.
- The dial and the strips work with the keyboard and the screen reader.
- "Line up" asks for a tap only where the camera cannot decide: a tap holds for 3 seconds. After
  "Undo", turn away and aim again. The texts are the same in the three apps and on the phones.
- "Line up" with a landmark uses the real error of your location, and it refuses a landmark that is too
  near. With a rough location, it does not offer the line of the mountains.
- The camera stops at once when you close the alignment early.
- "Navigate" lets you choose the map app.
- The live view needs the location of the phone for the alignment. It does not use the spot of the shot.
- The sheet of the kept shots has the lens of the camera, the privacy policy, and the sources.
- "Line up" finds the sun or the moon in the ring also if the old direction is very wrong, and it then
  corrects the direction fully.
- "Where I am" follows the phone. If the app cannot look, it shows the nearest town and offers "Use my
  location".
- The motion sensors stop when you close the live view.
- The strips also work in Safari before version 16.

## 0.2.0 - 2026-11-07

- The map starts at the most probable place: the main city of the time zone of the browser, else
  of the country of its language. It does not start at Innsbruck.

## 0.1.0 - 2026-11-05

- The first version, a prototype of the photo planner. Every way ends in the shot: the photo from
  the spot in first person, with the real terrain, the landmark, the subject and its path, the
  stars, a time slider, and the frame of a lens, in the look of the website.
- "I have a landmark": the subject, the landmark on a map of the terrain, then "I know my spot"
  (the dates of the next 12 months as a contact sheet of photos, with a check of the view) or "Find
  me a spot" (a moment, then the spots on the map; a full dot has a clear view). Without a match,
  the app says if the subject never comes to that direction in the year.
- The eclipses: the next solar and lunar eclipses with what your place sees, the path of the
  shadow on the map of the Earth, the phases over the real terrain, and the eclipse in the shot:
  the moon in front of the sun, the corona at totality, or the red moon in the umbra.
- In the shot, drag to look around and pinch or scroll to zoom; the time is next to its slider.
- A high subject alone stays inside its small photo, also near the top.
- "From where I am" (the first way), now or on some days: the moon, the Milky Way, the sun, and the planets while
  they are over the real horizon of the place, and the peaks of the horizon that they pass.
- The hours on the path of the subject are the full hours of the spot, also in a time zone with an
  offset of 30 or 45 minutes.
- After a time offline, the map and the horizon load the missing terrain again.
- The map of an eclipse zooms out to the whole Earth, and the forward button of the browser keeps
  the screen.
- The shot follows a drag with less delay, and a failed search shows an error.
- A tap on a done step in the strip at the top goes back to that step.
- A thin crescent of the moon (3 to 10 % lit) is a shot when the sun is at least 3° below the
  horizon, in the twilight. A moon with less light is not a shot.
