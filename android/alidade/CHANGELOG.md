# Changelog

The changes in the Android app Alidade that a user notices. Each release has the tag
`alidade-android-vX.Y.Z`. The rules are the same as in `core/CHANGELOG.md`.

## Unreleased

## 0.6.0 - 2026-12-21

- The settings have a button at the top right, the gear. They have the privacy policy, and now also the
  sources of the data.

## 0.5.0 - 2026-12-20

- The start page is one sentence: "The moon behind Großglockner from where I am." A tap on an
  underlined word changes it, and the dates follow at once. The three ways and the numbered steps
  are gone. Without a landmark, the sentence says "over the horizon", and the list shows what rises
  over the real horizon of your place in the next days.
- "Wherever it works" draws the line of the places on the map where the subject is behind your
  landmark, for the next good moment or for a time that you choose.
- The shot fills the screen. A dial sets each focal length from 24 to 600 mm, and a strip with the
  colors of the sky sets the time. One button shows the next step: keep the shot, navigate to the
  spot, or open the live view when you are there. Share, the map, and the details are behind the three
  dots.
- The live view counts the time until the subject meets the landmark, and an arrow leads to the
  place in the sky.
- The compass button turns yellow when the direction is rough. "Line up" puts it right with the
  sun, the moon, a planet, the ridge of the mountains, or a landmark. It needs the location of your
  phone and asks for it.
- The bookmark opens your kept shots and places, with the next shot first. You can give a landmark
  its own name.
- The app asks "Where are you?" at the first start, and it asks for the location only when you tap
  "Use my location".
- The app is dark, with the colors of the dusk. It works on its side, with large text, and with a
  screen reader.
- "Use my location" asks for the precise location, for the alignment with the ridge or a landmark and
  to see if you are at the spot. The app also works with the approximate one. The location stays on
  your phone.
- A new alignment corrects a wrong one fully, and "Undo" always goes back to the heading before it.
- "Where I am" follows your phone, also when you come back to the app. Without your location, the
  sentence has the name of the place. The app tells when it looks for your location, and when it finds
  none.

## 0.4.0 - 2026-12-19

- The live view points in the right direction after you leave the app and open it again. Before, it
  could be wrong by any angle, also by 180°.
- The camera overlay now uses the lens values of each camera frame: the focal length for the
  current focus, and the real mode of the distortion correction, because some phones correct the
  distortion although the app asks them not to.
- The photo of a solar eclipse now shows the right part of the sun covered, also when the sun is high
  in the sky.

## 0.3.2 - 2026-11-15

No changes that a user notices.

## 0.3.1 - 2026-11-09

- The live view no longer jumps once per second while the compass calibrates itself after the start.
  The heading now glides to each new estimate in less than a second. The view still follows a
  turn of the phone at once.

## 0.3.0 - 2026-11-07

- "Back" from a shot shows the dates, the moments, or the shots of a place at once, at the same
  scroll position. The app keeps the results of the searches and the small photos in memory.
- Keep a shot or a place with its star. The start page shows your shots and your places, and the
  map of the spot shows your places as chips.
- "Live view" shows the shot in first person, as Sonnseite and Sternstunde do: the terrain of the
  spot, the path of the subject with the hours, the landmark, and an arrow to the subject, on a
  drawn sky. The chip "Camera" puts it on the camera image.
- "Share" sends a card of the shot: the photo with the frame of the lens, and the time, the place,
  the elevation, and the direction of the subject.
- The buttons, the chips, and the back arrow are the ones of Android, and the logo in the bar is
  larger.
- The map starts at the location of the phone, else at the main city of its time zone or of the
  country of its language. It does not start at Innsbruck.
- The choices of the days are two rows that do not scroll.

## 0.2.0 - 2026-11-06

- The start page has a link to the privacy policy.
- The name of your location comes from the offline map of the app ("near" the nearest town), not
  from the geocoder of the phone. So the app sends your location to no service.

## 0.1.0 - 2026-11-06

- The first version, the photo planner of the PWA as an app. Every way ends in the shot: the photo
  from the spot in first person, with the real terrain, the landmark, the subject and its path, the
  stars, a time slider, and the frame of a lens, in the look of the website.
- "From where I am": the place on the map or the location of the phone, now or on some days. The
  app shows the moon, the Milky Way, the sun, and the planets while they are over the real horizon
  of the place, and the peaks of the horizon that they pass.
- "I have a landmark": the subject, the landmark on the map, then "I know my spot" (the dates of
  the next 12 months as a contact sheet of photos, with a check of the view) or "Find me a spot" (a
  moment, then the spots on the map; a full dot has a clear view).
- The eclipses: the next solar and lunar eclipses with what your place sees, the path of the
  shadow on the map of the Earth, the phases over the real terrain, and the eclipse in the shot.
- In the shot, drag to look around, pinch to zoom, and double tap to aim again. "Navigate" opens
  the spot in the map app of the phone.
