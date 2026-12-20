# The redesign: the rules for all platforms

The pictures are in [`2026-12-20-redesign.html`](2026-12-20-redesign.html). This file has the
rules that must be the same on Android, on iOS, and on the web. If the picture and this file
disagree, this file wins. Each platform uses its own controls and its own idioms.

## 1. The hold (`AimHold`)

`AimHold` is pure code in the shared part of each platform, with unit tests. It has no clock and no
sensors: each frame gives it the time and the observation. All measured directions are in the
orientation frame (a heading offset of 0), so a change of the heading does not disturb a hold.

| Name | Value | Meaning |
|---|---|---|
| `HOLD_S` | 1.5 | The time of a full hold. |
| `RING_DEG` | 4 | The largest distance of a detected body from the center of the ring. |
| `STILL_DEG` | 1.5 | Without a detection: the largest distance of the center from the mean of the hold. |
| `ALTITUDE_GATE_DEG` | 5 | The largest difference of the measured and the true altitude. |
| `GRACE_S` | 1 | The progress stays for this time after the target is lost. |
| `DRAIN_S` | 3 | After that, a full ring drains in this time. |
| `MIN_SAMPLES` | 15 | A lock needs this number of samples. |
| `MAX_SCATTER_DEG` | 1.5 | A hold with a larger scatter does not lock. It drains. |
| `MAX_TARGET_ALTITUDE_DEG` | 75 | A higher target is not offered, because its azimuth is badly defined. |

- A sample is `wrap180(trueAzimuth − measuredAzimuth)`. The true azimuth is the one at the time of
  the frame. The measured direction is the detected region (`SunTrack`) for the sun and the moon,
  else the direction of the center of the ring.
- The distance to a detected body is an angle on the sky, not a difference of azimuths.
- Progress grows with `dt / HOLD_S` while the observation is good. `dt` is at most 0.1 s, so a
  pause does not complete a hold.
- When the progress drains to 0, the samples go away.
- At full progress, the result is the circular mean of the samples. The scatter is their standard
  deviation, multiplied by the cosine of the altitude. The error of the result is
  `sqrt(floor² + scatter²)`, and the variance of the heading is `(error / cos(altitude))²`.
  The floor is 0.3° if the camera found the target in each sample, else 0.7°. The altitude is the
  true one, or for a landmark the mean of the measured ones.
- `assets/aimhold/holds.json` has the same holds for the tests of each platform. The script
  `scripts/aimhold.py` calculates the correct answers on its own.
- The result goes into the heading filter as one measurement. The app never gives it a fixed error.
- **Undo** puts back the state of the heading filter from before the lock, with the time since then
  as a prediction step. Undo is possible until the panel closes.
- **A target that the camera does not find needs a tap.** Without a detection, the app cannot know
  that the target is in the ring: a phone that is still at the correct height would lock on nothing.
  So the button "It's in the ring" starts the hold for a star, a planet, a landmark, and a moon that
  the camera does not find. When the ring is empty again, the user taps again.
- The camera looks for the sun and for the moon (`SunTrack`). A found moon needs no tap.
- After an undo, a detected body must leave the ring one time before a new hold starts. For the other
  targets, the user taps again.
- The state says why it waits: `searching`, `holding`, `moving`, `lost`, `wrongHeight`, `locked`.

Test cases for each platform: a still hold locks after 1.5 s with the correct offset; samples on
both sides of 360° average correctly; a loss of 0.8 s keeps the progress; a loss of 5 s clears it;
a height that is 6° wrong never locks; one long frame does not lock; a scatter of 3° does not lock;
the error of a noisy hold is larger than that of a still hold.

## 2. The targets

The app offers the first target that is available now. "I can't see it" goes to the next one, and
after the last one to the first one.

1. The sun, at 2° altitude or more.
2. The moon, at 5° or more and at least 10 % lit.
3. A bright star or planet, if the sun is below −6°: the brightest one from 15° to 65° altitude with
   no other object of magnitude 2.5 or brighter nearer than 5°. Sonnseite and Alidade use it only if
   they have the star data already; else they use the planets.
4. The ridge, if the terrain profile is there and it has at least 2° between its lowest and its
   highest point. The user drags the line to the real ridge and taps "Lock it". The error is 1°.
5. A landmark on the map. The existing map picker, then aim and hold.

- The sun and the ridge need a known place. Without one, the app asks for the place first.
- Lining up uses the real sky. The selected time goes to now, and comes back after the panel closes.
- Lining up turns the camera on, and puts it back afterwards. The app asks for the camera at the
  first time that the user lines up, not before. Without the camera, the ridge and the landmark work.
- The message with the sun always says "Look at the screen, not at the sun".

### The texts

| When | Title | Second line |
|---|---|---|
| The target is not in the ring | Put the sun in the ring | Look at the screen, not at the sun |
| The same, for another target | Put Sirius in the ring | Two fists up, southeast |
| It holds | Hold still | For the sun: Look at the screen, not at the sun |
| The phone moves | Hold a little stiller | Keep the sun in the ring |
| The target is gone | The sun went away | Hold on, it continues when the sun is back |
| The height is wrong | That isn't the sun | It is too high or too low |
| The ridge | Drag the line onto the ridge | |
| Locked | Locked | The path was 11° off, about 38 minutes |

While the target is the sun, "Look at the screen, not at the sun" is always there until the lock. If
the table gives another second line, the warning is a third line.

The buttons are "It's in the ring", "I can't see the sun" (with the name of the target), "Lock it",
"Undo", and "Done". The apostrophes are as written here.

## 3. The compass button

One button, top right. Its state comes only from the error of the heading filter (the square root of
the variance): yellow above 5°, quiet again below 3°. It never hides a problem: without an estimate
it is yellow. Without motion sensors, the button is not there.

Yellow shows "Line up" and the error. Sonnseite gives minutes, `error × minutes per degree`, from
the azimuth speed of the sun at the shown time from the core. Above 90 minutes, or with the sun below
the horizon, it gives degrees. Sternstunde and Alidade give degrees.

While the button is yellow, Sonnseite draws the path as a soft band with the width of the error, and
the time in the bar is rounded to 5 minutes with "about".

## 4. The screens

- **Sonnseite.** Place (top left), compass (top right), the settings (the gear, at the right border),
  the bar with the time at the mark, and the dock: the time, the date, the camera, and the day as a
  strip. A pull on the dock opens the year. A tap on the bar opens the answer for the whole year.
- **Sternstunde.** The same frame. The object in the ring has its name in the dock, with a
  hysteresis, so the name does not flicker. The strip is its height over the night. The magnifier
  opens the list of what is up now. The settings have the red light (first), the
  constellation lines, and the terrain.
- **Alidade.** One sentence (what, behind what, from where) replaces the three ways and the steps.
  The dates follow it at once. The shot fills the screen, with a dial for the focal length and a
  strip for the light. One main button follows the plan: keep, navigate, live view. "Wherever it
  works" opens the map with the line of spots. The bookmark opens the kept shots and places. The
  eclipses start from the word "eclipse". The searches do not change.
- **First start.** One question, "Where are you?", with "Use my location" and "Choose a place". The
  app does not ask for a permission before that tap. A stored place skips this screen.
- **The lens check** goes to the settings as "Camera lens". It keeps the old taps on the sun, so
  the old alignment stays reachable until the hold has proved itself outdoors.
- Every function of today stays reachable. The table "Every button" of the proposal says where.

## 5. For everyone

- Each strip and dial is an adjustable control for the screen reader and the keyboard.
- The yellow compass also changes its shape and its words. A lock gives a short vibration.
- Large text and landscape must not cut off a control.
- The demo modes of the store screenshots still work. They use fixed values and no sensors.

## 6. Still to prove outdoors

The limits in section 1 are first guesses. Ten locks in a row must agree within 1° on two phones
before the old taps go away. An emulator or a simulator cannot prove this.

## 7. The details that are the same everywhere

The review of the three versions found these differences. This section decides them.

### The alignment

- **The place.** All targets need a known place. In Alidade, the spot of a shot is not the place of
  the phone: without a device location, the app asks for it. It never assumes that the phone is at
  the spot. The place keeps its real accuracy.
- **A landmark** is refused if its error is above 5° (a near landmark with a rough place): "Pick
  something farther away". The center of the ring must be below 25° altitude.
- **The ridge** also needs a good place, because the terrain line is the one of that place. Its error
  is `hypot(1°, atan(error of the place / 10 km))`. Above 5° the ridge is not offered.
- **A cancel** in the landmark map goes back to the alignment. It never opens the map again.
- **The tap** "It's in the ring" ends after 3 s if no hold starts.
- **A detection** counts only in the ring and at the correct height. A lamp beside the moon does not
  hide the button, and it does not stop a hold with a tap.
- **Leaving the ring** after an undo means: a detection outside the ring, or 0.5 s without one.
- **The moon** is also a neighbor: a star or a planet nearer than 5° to it is not offered.
- **The first lock.** If the error was above 90°, the text is "The app knows the direction now".
- **After an undo**, the text is "The old heading is back", and the ridge line and the sky go back at
  once.
- The result is "The path was 11° off, about 38 minutes" in Sonnseite, and "The sky was 11° off" in
  the other two. Below 1° it is "It was right already".
- The compass button says "Line up" and, with an error of 90° or more, "no direction yet".
- The error of the compass keeps its state (yellow or quiet) when another page covers the sky.

### Controls

- A strip or a dial changes with a sideways drag, or with a tap when the finger goes up. A vertical
  pull that starts on it belongs to the dock or to the page.
- The sheets have the color of the app, never the grey of the system.
- The place button has the name of the nearest town.
- The place sheet: the name; "From your location", "The place you chose", or "A guess from your time
  zone"; the times of the day; "Another town"; "Use my location"; "Choose on the map"; "Keep the
  terrain offline" (the status and the kept places first). It has no settings: section 8 has them.
- The red light is always the first row of the settings, so no row moves. Its
  second line is "Keeps your eyes used to the dark". The switches have the accent color of the app.
- "Camera lens" has the tool of the platform (the lens check, or the field of view), and the old
  alignment with the name "Line up with a tap".

### Sonnseite

- The bar: "sun at your mark" within 0.5°, else "sun above your mark" or "sun below your mark".
  Behind the terrain it is "sun behind the mountains", and below 0° "sun below the horizon". These two
  come before the text of a rough compass: "32 min either way", or "the compass is too rough".
- The year page has the two dates on the curve, "The sun is above your mark from 3 April to 9
  September." and one button for each date: "Show 9 September, 17:14". The date that comes next is the
  first button, and it has the accent color.

### Sternstunde

- The ring takes a star with a name to magnitude 4.5, a planet, the moon, the sun, or the center of the
  Milky Way. It never takes a constellation or a star without a name; a tap can take them.
- The thing in the ring: `R = min(5°, 8 % of the shorter field of view)`. The score of a thing is
  `distance / R + 0.18 × magnitude` (the magnitude from −3 to 6), and the smallest score wins. A thing
  comes into the ring at `R` and leaves it at `1.4 R`. Another thing must be better by 0.25. A thing
  below the horizon or behind the terrain is not in the ring.
- The colors of the stars (B−V): blue below −0.02, white below 0.3, yellow below 1, orange below 1.6,
  else red. The planets say "for binoculars" from magnitude 5.3.
- Without an object in the ring: "Night" and "The moon is up, 66% lit" or "The moon is down". By day:
  "Day".
- The strip goes from dusk to dawn. The time is in the dock only if it is not now.
- The rows of the search: "Southeast, four fists up", with ", for binoculars" or ", 67% lit" if it
  applies. Without a result: "Nothing has this name".
- The details: Where, Best, Until, Brightness, and the strip of the year.
- The center of the Milky Way is "In Sagittarius". A thing that stays down "does not rise today".
- The offer of the red light: "It is fully dark", with a cross to close it.
- The paths of the sun, the moon, and the planets always show for the thing in the ring. There is no
  switch for them.

### Alidade

- The sentence says "moon", because the search also finds other phases.
- The live view has the sky of its time, the violet ground, and the docks of the app. Its labels do not
  cover each other.
- A hold corrects a wrong lock fully. If a new hold (or a new ridge or tap lock) differs from the
  heading by more than three times the combined error, `hypot(sigma of the heading, sigma of the
  hold)`, the old heading is wrong: the app starts a new heading filter and updates that.
  A wrong lock also teaches the filter a wrong bias of the magnetometer, and that bias would pull the
  heading back by up to 28° in 15 minutes (simulated with the core). On the web, there is no bias, so
  it is sufficient to forget the variance. Else the update is the normal one. "Undo" goes back to the heading before, as always.
- The search for the sun or the moon in the camera image never uses the heading: it starts at the
  middle of the ring.
- "Where I am" follows the phone: at the start and when the app comes back, if the permission is
  there. If the app cannot look, it shows the name of the place and not "where I am".
- The chosen day is a date. It does not move when midnight passes.
- "Everything" is the word for all subjects, and "Everything in the sky" is its row. Each subject can
  also go "over the horizon".
- The subjects are in this order: moon, sun, Milky Way, eclipse, Venus, Jupiter, Saturn, Mars. They
  have no second line.
- The results are one large photo, then rows.
- The light is "Daylight", "Dusk", "Night", or "Dawn". The exact twilight is only in the details.
- The moon is "full moon" from 97 %, "thin crescent" below 10 %, else "78% lit".
- The title is "Moon behind Großglockner". The live view says "until the moon meets Großglockner". The
  countdown follows the clock.
- The phone is at the spot within 300 m, or within the accuracy of the location if that is larger.
  The app looks again when it comes back to the front.
- "Navigate" opens a route, or the pin in the map app that the user chooses. A shared link goes to
  OpenStreetMap.
- The menu of a shot: "Share", "On the map", "Details", and "Don't keep this shot" for a kept one.
- The first start says "Alidade shows what rises over the mountains of your place, and when. Your
  location stays on this phone."

## 8. After the first days with the apps

The first use on a phone showed four problems: the dock changed its size all the time, the box beside
the mark was at an odd place, the settings were hidden behind the place, and the stars had no facts.
If this section disagrees with a section before it, this section wins.

### Nothing moves by itself

A control changes its size or its position only after a tap or a pull of the user on it. The motion
of the phone, the time, the date, and data that arrives later never change it. This is true for the
closed dock and for the open one, in portrait and in landscape, and with large text.

- A part that can be away keeps its space: "Now" is invisible (and not there for the screen reader)
  while the app shows the time now. A text that is not calculated yet is "…" or stays empty in its
  line. A text of a fixed slot has one line and ends with an ellipsis. Times have digits of one width.
- Data of the thing or the day before stays until the new data is ready, if it has no text that is
  wrong then. So the hill of a strip never goes flat for a moment.

**The dock of Sternstunde** has from the top:

1. Three lines with a fixed height: the name, what it is ("Red star in Orion"), and when ("Up until
   06:36", "Rises 19:20", "Never sets"). Without a thing at night: "Night" or the phase of the
   twilight ("Civil twilight"), "The moon is up, 66% lit" or "The moon is down", "Put a star in the
   ring to see its name". By day: "Day", "Drag the strip to the night", and the line about the moon.
   The cross beside it can come and go: it does not change the height.
2. The shown date and time, always, with the slot of "Now".
3. The strip of the night.
4. In the open dock, a part with a fixed height that scrolls: the details and the year. Each row of
   the details stays for each thing: "Not in this night" without a best time, and "–" without a
   magnitude. "Go to its best time" is there but off without a best time. Without a thing, the part has
   one sentence: "Put a star in the ring, or tap one."

**The dock of Sonnseite** has the time, the date, the slot of "Now", the camera, and the strip. In the
open dock, the year and then two lines: the sunrise and the sunset, and the times over the terrain.
The second line keeps its space while the terrain is switched on, also before the data is there.

### The thing in the ring stays calm

- Another thing must be the better one (by the rule of section 7) for 0.25 s before its name comes.
  The name goes away when the ring is empty for 0.6 s. The first name comes at once.
- **Follow.** While the dock is open, or while the app shows another time than now, the dock stays with
  its thing: it is the thing that was in the ring when the dock opened or when the first change of the
  time began. The cross lets it go, and then the ring is free again until the next change of the time.
  When the dock is closed and the time is now, the ring is free again.
- While the user drags a strip, and 0.8 s after it, the ring takes no new thing.
- A thing that the user tapped or found stays until the cross, as before. It comes before a followed
  thing. A tap on the empty sky lets both go.
- This logic is pure code with unit tests (`RingHold`): each update has the time, the result of
  `pickInRing`, "open", "other time", and "dragging".

### The bar of Sonnseite

The box beside the mark is gone. A bar is directly above the dock, 8 dp away, with the width of the
dock: the symbol of the mark (the ring with the point), the time (18 sp, bold) over the second line
("sun at your mark" and so on), and the chevron. Its height and its place are fixed, also without a
time ("No sun here" over "on this day"; above 75° "Aim at the sky" over "to see when the sun gets
there"). The texts do not change. A tap opens the year of the mark. In landscape, it is above the dock
in the same column, at the left side. The dock does not change its side with the sun. The dotted line
and the small ring on the path stay.

### The settings

- A round button with a gear is at the top right in each app, at the border; the compass is at its
  left. It is not there in the first start. Its name for the screen reader is "Settings".
- The gear opens the sheet "Settings". In Sonnseite and Sternstunde it has: the red light (first),
  "This view" with the switches, "Camera lens" with its rows, and "About" with the privacy and the
  sources. This is one sheet; there is no second one behind it.
- In Alidade, the gear is at the top right of the home screen, and the sheet has what the platform has
  today in other places: the lens of the camera, the privacy, and the sources. They go away there.
- The place button opens only the place. The name of the place can be shorter when the compass is wide.

### The facts

`assets/stars/stars.json` has new parts: `stars.ly`, `objects`, and `facts`
(`scripts/stars/build_stars.py` describes them). A reader ignores the parts that it does not need.

- The details have a row "About Sirius" after "Brightness", with the distance as its short text. A tap
  folds the facts out below it, and the state stays for the next thing and for the next start. The row is
  there for each thing except a constellation; a constellation has the row without facts and off, so the
  height stays.
- The facts of a star: first the calculated ones (`star_facts` in `build_stars.py`: "Distance", "Its
  light left", "True brightness"; the year is the one of the shown time), then the ones of `facts` by the
  name of the star. The tests compare with `assets/stars/facts-cases.json`. The facts of the sun, the
  moon, the planets, and the center of the Milky Way are in `facts`, those of an object in `objects`.
- **Objects** are things as the stars are: a tap, the ring, the search (by the name and by the id:
  "M31"), the strip, the rise and the set, and the year. The kind is "Galaxy in Andromeda". An object
  comes into the ring if its magnitude is below the limit of the sky (not below 4.5). "Up now" lists them
  after the rule of the stars, and also the Pleiades, the Andromeda Galaxy, and the Orion Nebula. From
  magnitude 5.3, a row of a list says "for binoculars".
- An object is a soft round glow with the color (200, 215, 255), without a border: the radius is half of
  its width on the sky, at least 7 dp and at most 60 dp, the opacity is 0.35 in the middle and 0 at the
  border, and it fades out to the limit of the sky as a star. Its name shows as the name of a star does,
  if its magnitude is below 4.5, or if it is the shown thing. It is behind the stars.
