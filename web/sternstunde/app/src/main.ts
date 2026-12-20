// The Sternstunde PWA: the stars, the constellations, the planets, the moon, and the Milky Way in the
// direction of the phone, over the real horizon of the terrain. The object in the ring gets its
// name without a tap. The core comes from @almucantar/core (WebAssembly); the frame of the screen,
// the place, the terrain, and the orientation come from @almucantar/web-shared.

import { GALACTIC_CENTER, load } from "@almucantar/core";
import type { HorizonProfile, Horizontal, Planet, View } from "@almucantar/core";
import { angleBetweenDeg, compassWord, fistsUp } from "@almucantar/web-shared/angles";
import { Clock } from "@almucantar/web-shared/clock";
import { COMPASS_HTML, setupCompassButton } from "@almucantar/web-shared/compassButton";
import {
  firstStartHtml,
  locate,
  locationAllowed,
  setupFirstStart,
} from "@almucantar/web-shared/firstStart";
import { Heading } from "@almucantar/web-shared/heading";
import { icon } from "@almucantar/web-shared/icons";
import { LINE_UP_HTML, setupLineUp } from "@almucantar/web-shared/lineUp";
import { offText } from "@almucantar/web-shared/aimText";
import { showMessage } from "@almucantar/web-shared/message";
import { litOutline, towardSun } from "@almucantar/web-shared/moon";
import type { MoonAt } from "@almucantar/web-shared/moon";
import { screenAngleDeg, screenRotation, upright } from "@almucantar/web-shared/orientation";
import {
  gpsPlace,
  loadPlace,
  placeErrorM,
  placeLabel,
  withTown,
} from "@almucantar/web-shared/place";
import type { StoredPlace } from "@almucantar/web-shared/place";
import { PLACE_PANEL_HTML, setupPlacePanel } from "@almucantar/web-shared/placePanel";
import type { PanelStart } from "@almucantar/web-shared/placePanel";
import {
  TERRAIN_SWITCH,
  lensSheetHtml,
  placeSheetHtml,
  placeSource,
  setupPlaceSheet,
  setupSwitch,
  switchRow,
} from "@almucantar/web-shared/placeSheet";
import { CameraView, Sensors } from "@almucantar/web-shared/sensors";
import { onDockPull, onPull, setupSheet } from "@almucantar/web-shared/sheet";
import {
  PLANETS,
  darkness,
  decodeStars,
  limitingMagnitude,
  starColor,
  starRadius,
} from "@almucantar/web-shared/stars";
import type { StarsJson } from "@almucantar/web-shared/stars";
import { Strip, drawCurve, drawHandle } from "@almucantar/web-shared/strip";
import {
  Terrain,
  TileCache,
  cacheStorageStore,
  decodePng,
  localStorageIndex,
} from "@almucantar/web-shared/terrain";
import { TapMode } from "@almucantar/web-shared/tapMode";
import { terrainLine } from "@almucantar/web-shared/terrainLine";
import { townAt } from "@almucantar/web-shared/towns";
import { setupYearStrip } from "@almucantar/web-shared/yearStrip";
import baseMapUrl from "../../../../assets/basemap/basemap.json?url";
import zoneTab from "../../../../assets/tzdata/zone.tab?raw";
import starsUrl from "../../../../assets/stars/stars.json?url";
import { ALIGN_MAX_MAG, pickAlignTarget } from "./align";
import type { AlignCandidate } from "./align";
import { pickFocus, ringDeg } from "./focus";
import { planetKind, starColorWord } from "./words";
import { SUNSET_DEG, between, crossings } from "./night";
import { PATH_STEP_S, bodyPath } from "./path";
import type { BodyPath } from "./path";

const almucantar = await load();
const stars = decodeStars((await (await fetch(starsUrl)).json()) as StarsJson);
const starCount = stars.catalog.raDeg.length;
// The labels of the constellations as a small catalogue, so the core moves them with the stars.
const labelCatalog = {
  raDeg: stars.constellations.map((c) => c.labelRaDeg),
  decDeg: stars.constellations.map((c) => c.labelDecDeg),
};
/** The constellation of a star that is on its lines. */
const constellationOf = new Map<number, number>();
stars.constellations.forEach((c, i) => {
  for (const star of c.lines.flat()) if (!constellationOf.has(star)) constellationOf.set(star, i);
});

// --- The page -----------------------------------------------------------------------------------

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

$("ui").innerHTML = `
<div class="top-bar frame">
  <button id="place" class="pill">${icon("pin")}<span id="place-name"></span></button>
  ${COMPASS_HTML}
</div>
<div id="dock" class="glass">
  <button id="pull" class="grip" aria-label="Details and date"></button>
  <div class="dock-head">
    <div class="grow"><button id="name"><b id="object-name"></b><span id="object-text" class="soft"></span></button></div>
    <button id="find-button" class="round" aria-label="Search">${icon("search")}</button>
    <button id="camera-button" class="round" aria-label="Camera" aria-pressed="false">${icon("camera")}</button>
  </div>
  <div id="time-row" class="time-row"><span><b id="time"></b> <span id="date" class="soft"></span></span><button id="now" class="now hidden">Now</button></div>
  <canvas id="night-strip" class="strip"></canvas>
</div>
${LINE_UP_HTML}
${firstStartHtml("Every place has its own sky.")}
<div id="scrim" class="hidden"></div>
<section id="object-sheet" class="sheet hidden" role="dialog" aria-label="Details" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2 id="sheet-name"></h2>
  <p id="sheet-text" class="soft"></p>
  <canvas id="object-curve" role="img" aria-label="The height over the night"></canvas>
  <dl id="facts" class="facts"></dl>
  <button id="best" class="wide">Go to its best time</button>
  <h3 id="sheet-date"></h3>
  <canvas id="year-strip" class="strip"></canvas>
</section>
<section id="search" class="sheet hidden" role="dialog" aria-label="Search" tabindex="-1">
  <div class="search-head">
    <input id="find-input" class="field" type="search" placeholder="Star, planet, constellation" autocomplete="off" aria-label="Search a star, a planet, or a constellation" />
    <button id="search-close" class="round" aria-label="Close">${icon("close")}</button>
  </div>
  <div id="find-results"></div>
  <div id="up-list"><h2 id="up-title"></h2><div id="up-now"></div><p id="up-note" class="soft"></p></div>
</section>
${placeSheetHtml(
  switchRow(
    "night-on",
    "Red light",
    '<small class="soft">Keeps your eyes used to the dark</small>',
  ) +
    switchRow("lines-on", "Constellation lines") +
    TERRAIN_SWITCH,
)}
${lensSheetHtml("a bright star", '<span id="credits"></span>')}
${PLACE_PANEL_HTML}
<div id="message" class="glass hidden" role="status"></div>`;

const canvas = $<HTMLCanvasElement>("sky");
const ctx = canvas.getContext("2d")!;

/** A write only on a change saves the work of the layout, because the frame runs 60 times a second. */
function setText(id: string, text: string) {
  const element = $(id);
  if (element.textContent !== text) element.textContent = text;
}

// --- State --------------------------------------------------------------------------------------

const PLACE_KEY = "sternstunde-place";
let place = loadPlace(PLACE_KEY, zoneTab);
let observer = place.observer;
let hasPlace = !place.probable;
const clock = new Clock(place.timeZone);

// The view without sensors: the user drags it, and the wheel zooms.
let dragAzimuth = 180;
let dragPitch = 30;
let skyFovDeg = 0; // 0: the default for the shape of the screen

const heading = new Heading(almucantar);
const sensors = new Sensors((source) => heading.start(source, observer, Date.now() / 1000));
const camera = new CameraView($<HTMLVideoElement>("camera"), () => {
  $("camera-button").setAttribute("aria-pressed", String(camera.on));
});

/** The old alignment, in the sheet of the lens: the next tap on the image is a bright object. */
const tapMode = new TapMode();

const LINES_SETTING = "sternstunde-lines-on";
const TERRAIN_SETTING = "sternstunde-terrain-on";
const NIGHT_SETTING = "sternstunde-night";
const NIGHT_OFFERED = "sternstunde-night-offered";
let linesOn = localStorage.getItem(LINES_SETTING) !== "false";
let terrainOn = localStorage.getItem(TERRAIN_SETTING) !== "false";
let nightOn = localStorage.getItem(NIGHT_SETTING) === "true";

const tileCache = new TileCache({
  store: cacheStorageStore("sternstunde-terrain-v1"),
  ...localStorageIndex("sternstunde-terrain"),
  fetch: (url, init) => fetch(url, init),
  now: () => Date.now(),
});
const terrain = new Terrain({
  almucantar,
  cache: tileCache,
  decode: decodePng,
  onChange: () => {},
});

const terrainProfile = (): HorizonProfile | null =>
  terrainOn && terrain.state.kind === "ready" ? terrain.state.profile : null;

/** The altitude of the visible horizon in a direction: the terrain, or 0°. */
function horizonAt(profile: HorizonProfile | null, azimuthDeg: number): number {
  if (!profile) return 0;
  const t = almucantar.terrainAltitudeDeg(profile, azimuthDeg);
  return Number.isNaN(t) ? 0 : t;
}

function terrainStatus(): string {
  const s = terrain.state;
  if (!terrainOn) return "";
  if (!hasPlace) return "It needs your place";
  switch (s.kind) {
    case "loading":
      return `Loading ${s.done} of ${s.total}`;
    case "failed":
      return `Not loaded yet: ${s.message}`;
    case "ready":
      return s.missing ? `${s.missing} tiles are missing` : "";
    default:
      return "";
  }
}

// --- The sky at the selected time (calculated again when the time or the place changes) ----------

interface Sky {
  time: number;
  key: string;
  /** The directions of all stars: [azimuth0, altitude0, ...]. */
  stars: Float64Array;
  labels: Float64Array;
  planets: { planet: Planet; name: string; color: string; direction: Horizontal; mag: number }[];
  sun: Horizontal;
  moon: MoonAt;
  milkyWay: Horizontal[];
  galacticCenter: Horizontal;
}

let sky: Sky | null = null;

function computeSky(time: number): Sky {
  const key = `${observer.latitudeDeg}:${observer.longitudeDeg}`;
  // The stars move 0.004° per second, so once per second is enough for a frame.
  if (sky && sky.key === key && Math.abs(sky.time - time) < 1) return sky;
  sky = {
    time,
    key,
    stars: almucantar.starPositions(stars.catalog, time, observer),
    labels: almucantar.starPositions(labelCatalog, time, observer),
    planets: PLANETS.map((p) => ({
      ...p,
      direction: almucantar.planetPosition(p.planet, time, observer),
      mag: almucantar.planetMagnitude(p.planet, time),
    })),
    sun: almucantar.sunPosition(time, observer),
    moon: {
      direction: almucantar.moonPosition(time, observer),
      fraction: almucantar.moonIlluminatedFraction(time),
    },
    milkyWay: almucantar.galacticPlane(time, observer, 2),
    galacticCenter: almucantar.galacticPosition(
      GALACTIC_CENTER.longitudeDeg,
      GALACTIC_CENTER.latitudeDeg,
      time,
      observer,
    ),
  };
  return sky;
}

const starAt = (s: Sky, i: number): Horizontal => ({
  azimuthDeg: s.stars[2 * i],
  altitudeDeg: s.stars[2 * i + 1],
});

// --- The objects that the user can tap or find ---------------------------------------------------

type Target =
  | { kind: "star"; index: number }
  | { kind: "planet"; planet: Planet }
  | { kind: "moon" }
  | { kind: "sun" }
  | { kind: "constellation"; index: number }
  | { kind: "galactic-center" };

function targetName(t: Target): string {
  switch (t.kind) {
    case "star":
      return stars.names.get(t.index) ?? `HR ${stars.hr[t.index]}`;
    case "planet":
      return PLANETS.find((p) => p.planet === t.planet)!.name;
    case "moon":
      return "Moon";
    case "sun":
      return "Sun";
    case "constellation":
      return stars.constellations[t.index].name;
    case "galactic-center":
      return "Center of the Milky Way";
  }
}

function targetDirection(t: Target, s: Sky): Horizontal {
  switch (t.kind) {
    case "star":
      return starAt(s, t.index);
    case "planet":
      return s.planets.find((p) => p.planet === t.planet)!.direction;
    case "moon":
      return s.moon.direction;
    case "sun":
      return s.sun;
    case "constellation":
      return { azimuthDeg: s.labels[2 * t.index], altitudeDeg: s.labels[2 * t.index + 1] };
    case "galactic-center":
      return s.galacticCenter;
  }
}

/** The direction of a target at another time, for its rise and set. */
function directionAt(t: Target, time: number): Horizontal {
  switch (t.kind) {
    case "star": {
      const c = stars.catalog;
      const one = {
        raDeg: [c.raDeg[t.index]],
        decDeg: [c.decDeg[t.index]],
        pmRaArcsecPerYear: [c.pmRaArcsecPerYear[t.index]],
        pmDecArcsecPerYear: [c.pmDecArcsecPerYear[t.index]],
      };
      const d = almucantar.starPositions(one, time, observer);
      return { azimuthDeg: d[0], altitudeDeg: d[1] };
    }
    case "planet":
      return almucantar.planetPosition(t.planet, time, observer);
    case "moon":
      return almucantar.moonPosition(time, observer);
    case "sun":
      return almucantar.sunPosition(time, observer);
    case "constellation": {
      const d = almucantar.starPositions(
        { raDeg: [labelCatalog.raDeg[t.index]], decDeg: [labelCatalog.decDeg[t.index]] },
        time,
        observer,
      );
      return { azimuthDeg: d[0], altitudeDeg: d[1] };
    }
    case "galactic-center":
      return almucantar.galacticPosition(
        GALACTIC_CENTER.longitudeDeg,
        GALACTIC_CENTER.latitudeDeg,
        time,
        observer,
      );
  }
}

/**
 * The next rise and set of a target in the 24 hours after `time`, over the terrain if there is
 * one: samples every 10 minutes, and a linear interpolation between them (about a minute).
 */
function riseAndSet(
  t: Target,
  time: number,
): { rise: number | null; set: number | null; always: boolean | null } {
  const profile = terrainProfile();
  const step = 600;
  let rise: number | null = null;
  let set: number | null = null;
  let up = 0;
  let previous: { time: number; height: number } | null = null;
  for (let k = 0; k <= 144; k++) {
    const at = time + k * step;
    const d = directionAt(t, at);
    const height = d.altitudeDeg - horizonAt(profile, d.azimuthDeg);
    if (height > 0) up++;
    if (previous && previous.height > 0 !== height > 0) {
      const crossing = previous.time + (step * previous.height) / (previous.height - height);
      if (height > 0 && rise === null) rise = crossing;
      if (height <= 0 && set === null) set = crossing;
    }
    previous = { time: at, height };
  }
  const always = up === 145 ? true : up === 0 ? false : null;
  return { rise, set, always };
}

/** True for the sun, the moon, and the planets: the objects with a path among the stars. */
const hasPath = (t: Target) => t.kind === "sun" || t.kind === "moon" || t.kind === "planet";

// The path of the body in the ring takes some milliseconds, so a frame only projects it. The app
// calculates it again for a new target, a new place, a new terrain, a new time zone, or a new
// step of 10 minutes of the selected time.
let pathCache: { key: string; profile: HorizonProfile | null; path: BodyPath } | null = null;

function focusPath(s: Sky): BodyPath | null {
  if (!focus || !hasPath(focus)) return null;
  const target = focus;
  const profile = terrainProfile();
  const at = Math.floor(s.time / PATH_STEP_S) * PATH_STEP_S;
  const key = `${JSON.stringify(target)}:${s.key}:${clock.zone}:${at}`;
  if (pathCache?.key !== key || pathCache.profile !== profile) {
    const path = bodyPath(
      at,
      (time) => directionAt(target, time),
      (azimuthDeg) => horizonAt(profile, azimuthDeg),
      clock.zone,
    );
    pathCache = { key, profile, path };
  }
  return pathCache.path;
}

/** The color of the path of a body ("r, g, b"): the color of the planet, the moon, or the sun. */
function pathColor(t: Target): string {
  if (t.kind === "planet") return PLANETS.find((p) => p.planet === t.planet)!.color;
  return t.kind === "sun" ? "255, 224, 138" : "224, 230, 240";
}

// --- The object in the ring ---------------------------------------------------------------------

/** The object that the dock shows: the one in the ring, or the one that the user tapped or found. */
let focus: Target | null = null;
/**
 * A tapped object stays until the view turns away from `from`. A found one stays until it is in
 * the ring, and an arrow leads to it.
 */
let pinned: Target | null = null;
let pinnedFrom: Horizontal | null = null;

const keyOf = (t: Target): string =>
  t.kind === "star" || t.kind === "constellation"
    ? `${t.kind}:${t.index}`
    : t.kind === "planet"
      ? `planet:${t.planet}`
      : t.kind;

function pin(target: Target | null, from: Horizontal | null) {
  pinned = target;
  pinnedFrom = from;
  focus = target;
}

function updateFocus(view: View, s: Sky, center: Horizontal) {
  const radius = ringDeg(view.camera.width, view.camera.height, view.camera.fx);
  const profile = terrainProfile();
  const isUp = (d: Horizontal) => d.altitudeDeg >= horizonAt(profile, d.azimuthDeg);
  if (pinned) {
    const away = pinnedFrom && angleBetweenDeg(pinnedFrom, center) > 6;
    const d = targetDirection(pinned, s);
    const reached = !pinnedFrom && angleBetweenDeg(d, center) < radius / 2;
    // The ring does not take an object that is down, so a found one keeps its name like a tapped one.
    if (reached && !isUp(d)) pinnedFrom = center;
    if (!away && !(reached && isUp(d))) return;
    focus = away ? null : pinned;
    pinned = null;
  }
  const current = focus && keyOf(focus);
  const candidates = hits
    .filter(
      ({ target: t, mag }) =>
        keyOf(t) === current ||
        (t.kind === "star" ? mag <= 4.5 && stars.names.has(t.index) : t.kind !== "constellation"),
    )
    .flatMap((h) => {
      const d = targetDirection(h.target, s);
      if (!isUp(d)) return [];
      const distanceDeg = angleBetweenDeg(d, center);
      return [{ key: keyOf(h.target), target: h.target, distanceDeg, mag: h.mag }];
    });
  focus = pickFocus(candidates, current, radius)?.target ?? null;
}

// --- The night: from noon to noon ---------------------------------------------------------------

const NOON = 720;
/** The day (as an offset to today) when the night of the selected time starts. */
const nightOf = () => clock.dayOffset - (clock.minute < NOON ? 1 : 0);
/** The minutes of the selected time after noon. */
const nightMinute = () => (clock.minute + 1440 - NOON) % 1440;

interface Night {
  key: string;
  start: number;
  /** The altitude of the sun over the minutes after noon. */
  sun: [number, number][];
  /** The start and the end of the dark time (the sun below −6°), or null. */
  dusk: number | null;
  dawn: number | null;
  /** The sunset and the sunrise, or the whole range in a polar day or a polar night: the strip. */
  from: number;
  to: number;
}

const NIGHT_STEP_MIN = 15;
let night: Night | null = null;

function curveOf(at: (time: number) => Horizontal, start: number): [number, number][] {
  const points: [number, number][] = [];
  for (let m = 0; m <= 1440; m += NIGHT_STEP_MIN) points.push([m, at(start + m * 60).altitudeDeg]);
  return points;
}

function computeNight(): Night {
  const start = clock.at(nightOf(), NOON);
  const key = `${start}:${observer.latitudeDeg}:${observer.longitudeDeg}`;
  if (night?.key === key) return night;
  const sun = curveOf((t) => almucantar.sunPosition(t, observer), start);
  const night6 = crossings(sun, -6);
  const night0 = crossings(sun, SUNSET_DEG);
  const whole = night0.down === null || night0.up === null || night0.up <= night0.down;
  night = {
    key,
    start,
    sun,
    dusk: night6.down,
    dawn: night6.up,
    from: whole ? 0 : night0.down!,
    to: whole ? 1439 : night0.up!,
  };
  return night;
}

const curves = new Map<string, [number, number][]>();
/** The altitude of an object over the night. */
function objectCurve(t: Target): [number, number][] {
  const n = computeNight();
  const key = `${n.key}:${keyOf(t)}`;
  let curve = curves.get(key);
  if (!curve) {
    if (curves.size > 60) curves.clear();
    curve = curveOf((time) => directionAt(t, time), n.start);
    curves.set(key, curve);
  }
  return curve;
}

/** The time when an object is highest in the dark part of the night, or null. */
function bestTime(t: Target): { time: number; altitudeDeg: number } | null {
  const n = computeNight();
  const limit = t.kind === "sun" ? 90 : t.kind === "moon" ? 0 : -6;
  let best: [number, number] | null = null;
  objectCurve(t).forEach(([m, altitude], i) => {
    if (n.sun[i][1] < limit && altitude > 0 && (!best || altitude > best[1])) best = [m, altitude];
  });
  return best && { time: n.start + best[0] * 60, altitudeDeg: best[1] };
}

// --- The words ----------------------------------------------------------------------------------

function kindText(t: Target, s: Sky): string {
  switch (t.kind) {
    case "star": {
      const c = constellationOf.get(t.index);
      const where = c === undefined ? "" : ` in ${stars.constellations[c].name}`;
      return `${starColorWord(stars.bv[t.index])} star${where}`;
    }
    case "planet": {
      const { mag } = s.planets.find((p) => p.planet === t.planet)!;
      return planetKind(mag);
    }
    case "moon":
      return `${Math.round(s.moon.fraction * 100)}% lit`;
    case "sun":
      return "Our star";
    case "constellation":
      return "Constellation";
    case "galactic-center":
      return "In Sagittarius";
  }
}

let upCache = { key: "", now: "", until: "" };

/** When the object sets or rises: for the dock, and as a sentence for the sheet. */
function upText(t: Target, s: Sky) {
  // They change slowly: again only for a new target, a new place, or another 10 minutes.
  const key = `${keyOf(t)}:${s.key}:${clock.zone}:${Math.floor(s.time / 600)}:${terrainProfile() ? 1 : 0}`;
  if (upCache.key === key) return upCache;
  const { rise, set, always } = riseAndSet(t, s.time);
  const d = targetDirection(t, s);
  const up = d.altitudeDeg > horizonAt(terrainProfile(), d.azimuthDeg);
  const texts =
    always === true
      ? ["never sets here", "It never sets here"]
      : always === false
        ? ["does not rise today", "It does not rise today"]
        : up && set !== null
          ? [`up until ${clock.hhmm(set)}`, `${clock.hhmm(set)}, then it sets`]
          : rise !== null
            ? [`rises at ${clock.hhmm(rise)}`, `It is down until ${clock.hhmm(rise)}`]
            : ["", ""];
  upCache = { key, now: texts[0], until: texts[1] };
  return upCache;
}

function whereText(d: Horizontal): string {
  const direction = `${compassWord(d.azimuthDeg)} (${Math.round(d.azimuthDeg)}°)`;
  const text =
    d.altitudeDeg < 0
      ? `below the horizon, ${direction}`
      : `${direction}, ${fistsUp(d.altitudeDeg)} (${Math.round(d.altitudeDeg)}°)`;
  return text[0].toUpperCase() + text.slice(1);
}

/** The color of an object as "r, g, b". */
function colorOf(t: Target): string {
  if (t.kind === "star") return starColor(stars.bv[t.index]);
  if (t.kind === "constellation" || t.kind === "galactic-center") return "150, 180, 255";
  return pathColor(t);
}

// --- The view -----------------------------------------------------------------------------------

const defaultFov = () => (canvas.clientWidth < canvas.clientHeight ? 70 : 100);

function currentView(): View {
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  const fov = camera.on ? placeSheet.fovDeg : skyFovDeg || defaultFov();
  const q = sensors.deviceToEnu;
  return {
    deviceToEnu: q ?? upright(dragAzimuth, dragPitch),
    screenRotation: q ? screenRotation(screenAngleDeg()) : 0,
    headingOffsetDeg: q ? heading.estimate.offsetDeg + lineUp.extraOffsetDeg : 0,
    camera: almucantar.cameraFromFov(width, height, fov),
  };
}

// --- Drawing ------------------------------------------------------------------------------------

type Rgb = [number, number, number];

/** The color of the sky without the camera at its top and its bottom: day, twilight, and night. */
function skyColors(sunAltitudeDeg: number): [string, string] {
  const stops: [number, Rgb, Rgb][] = [
    [-18, [3, 6, 15], [17, 27, 62]],
    [-12, [6, 12, 32], [30, 46, 94]],
    [-6, [16, 32, 76], [84, 92, 138]],
    [0, [36, 72, 134], [150, 150, 172]],
    [10, [42, 103, 172], [140, 182, 214]],
  ];
  const a = Math.max(-18, Math.min(10, sunAltitudeDeg));
  const i = Math.max(
    1,
    stops.findIndex(([altitude]) => a <= altitude),
  );
  const [a0, ...from] = stops[i - 1];
  const [a1, ...to] = stops[i];
  const t = (a - a0) / (a1 - a0);
  const color = (k: 0 | 1) =>
    `rgb(${from[k].map((c, n) => Math.round(c + (to[k][n] - c) * t)).join(", ")})`;
  return [color(0), color(1)];
}

/** Draws a label upright relative to the horizon: its top points to a point higher in the sky. */
function uprightLabel(view: View, direction: Horizontal, text: string, gap: number) {
  const at = almucantar.project(view, direction);
  if (!at.valid) return;
  const higher = almucantar.project(view, {
    azimuthDeg: direction.azimuthDeg,
    altitudeDeg: Math.min(direction.altitudeDeg + 0.5, 89.9),
  });
  const angle = higher.valid
    ? Math.atan2(higher.point.x - at.point.x, -(higher.point.y - at.point.y))
    : 0;
  ctx.save();
  ctx.translate(at.point.x, at.point.y);
  ctx.rotate(angle);
  ctx.fillText(text, 0, -gap);
  ctx.restore();
}

function strokeProjected(
  view: View,
  line: Horizontal[],
  color: string,
  width: number,
  dash: number[] = [],
) {
  ctx.strokeStyle = color;
  ctx.lineWidth = width;
  ctx.setLineDash(dash);
  for (const part of almucantar.projectLine(view, line)) {
    if (part.length < 2) continue;
    ctx.beginPath();
    ctx.moveTo(part[0].x, part[0].y);
    for (const p of part.slice(1)) ctx.lineTo(p.x, p.y);
    ctx.stroke();
  }
  ctx.setLineDash([]);
}

/** Draws the moon at (x, y) with the lit part toward the sun (see `towardSun`). */
function drawMoon(view: View, moon: MoonAt, sun: Horizontal, x: number, y: number, r: number) {
  let ux = 0;
  let uy = -1;
  const q = almucantar.project(view, towardSun(moon.direction, sun));
  if (q.valid) {
    const length = Math.hypot(q.point.x - x, q.point.y - y);
    if (length > 1e-3) {
      ux = (q.point.x - x) / length;
      uy = (q.point.y - y) / length;
    }
  }
  ctx.fillStyle = "rgba(224, 230, 240, 0.22)";
  ctx.beginPath();
  ctx.arc(x, y, r, 0, 2 * Math.PI);
  ctx.fill();
  ctx.fillStyle = "#e0e6f0";
  ctx.beginPath();
  litOutline(moon.fraction).forEach(([px, py], i) => {
    const sx = x + (ux * px - uy * py) * r;
    const sy = y + (uy * px + ux * py) * r;
    if (i === 0) ctx.moveTo(sx, sy);
    else ctx.lineTo(sx, sy);
  });
  ctx.closePath();
  ctx.fill();
}

/** The terrain: a line, and without the camera a dark fill below it, so the ground hides the sky. */
function drawTerrain(view: View, profile: HorizonProfile) {
  const line = terrainLine(almucantar, profile, 1);
  if (!camera.on) {
    ctx.fillStyle = "rgba(6, 10, 18, 0.9)";
    ctx.beginPath();
    for (let i = 0; i < 360; i++) {
      const corners = [
        line[i],
        line[i + 1],
        {
          azimuthDeg: line[i + 1].azimuthDeg,
          altitudeDeg: Math.min(line[i + 1].altitudeDeg, 0) - 10,
        },
        { azimuthDeg: line[i].azimuthDeg, altitudeDeg: Math.min(line[i].altitudeDeg, 0) - 10 },
      ].map((h) => almucantar.project(view, h));
      if (!corners.every((p) => p.valid)) continue;
      corners.forEach((p, k) =>
        k ? ctx.lineTo(p.point.x, p.point.y) : ctx.moveTo(p.point.x, p.point.y),
      );
      ctx.closePath();
    }
    ctx.fill("nonzero");
  }
  strokeProjected(view, line, "rgba(150, 170, 215, 0.7)", 1.3);
}

/** The screen positions of the drawn objects, for a tap. */
interface Hit {
  target: Target;
  x: number;
  y: number;
  /** A brighter object wins a tap between two objects. */
  mag: number;
}

let hits: Hit[] = [];

function strokeConstellation(points: ArrayLike<number>, index: number) {
  for (const line of stars.constellations[index].lines) {
    for (let k = 1; k < line.length; k++) {
      const [a, b] = [line[k - 1], line[k]];
      // A segment needs both ends on the screen.
      if (Number.isNaN(points[2 * a]) || Number.isNaN(points[2 * b])) continue;
      ctx.moveTo(points[2 * a], points[2 * a + 1]);
      ctx.lineTo(points[2 * b], points[2 * b + 1]);
    }
  }
}

function draw(view: View, s: Sky) {
  const w = canvas.clientWidth;
  const h = canvas.clientHeight;
  hits = [];
  ctx.shadowBlur = 0;
  ctx.globalAlpha = 1;
  ctx.clearRect(0, 0, w, h);
  if (!camera.on) {
    const gradient = ctx.createLinearGradient(0, 0, 0, h);
    skyColors(s.sun.altitudeDeg).forEach((c, i) => gradient.addColorStop(i, c));
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, w, h);
  }
  // During the alignment, the real sky is the important one.
  if (lineUp.active) ctx.globalAlpha = 0.45;
  const profile = terrainProfile();
  const limit = limitingMagnitude(s.sun.altitudeDeg);
  const points = almucantar.projectPoints(view, s.stars);
  // A point below the horizon or the terrain is dim, so the user can still find it.
  const hidden = (d: Horizontal) => d.altitudeDeg < horizonAt(profile, d.azimuthDeg);

  // The Milky Way: a soft band (wide strokes on top of each other, so the edges fade), only in a
  // dark sky.
  if (limit >= 3.5) {
    const alpha = Math.min(1, (limit - 3.5) / 2.5);
    const band = [...s.milkyWay, s.milkyWay[0]];
    for (let width = 150; width > 20; width -= 10)
      strokeProjected(view, band, `rgba(190, 196, 225, ${0.0125 * alpha})`, width);
  }

  // The constellation lines. The constellation of the object in the ring is brighter.
  const inRing = lineUp.active
    ? undefined
    : focus?.kind === "constellation"
      ? focus.index
      : focus?.kind === "star"
        ? constellationOf.get(focus.index)
        : undefined;
  if (linesOn) {
    ctx.strokeStyle = `rgba(127, 170, 255, ${inRing === undefined ? 0.36 : 0.24})`;
    ctx.lineWidth = 1;
    ctx.beginPath();
    stars.constellations.forEach((_, i) => i !== inRing && strokeConstellation(points, i));
    ctx.stroke();
  }
  if (inRing !== undefined && limit > 0) {
    ctx.strokeStyle = "rgba(160, 194, 255, 0.95)";
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    strokeConstellation(points, inRing);
    ctx.stroke();
  }

  // The stars, the brightest last, so they are on top.
  const shown: number[] = [];
  for (let i = 0; i < starCount; i++) {
    if (stars.mag[i] > limit) break; // sorted by magnitude
    if (!Number.isNaN(points[2 * i])) shown.push(i);
  }
  for (let k = shown.length - 1; k >= 0; k--) {
    const i = shown[k];
    const x = points[2 * i];
    const y = points[2 * i + 1];
    const mag = stars.mag[i];
    const fade = Math.min(1, 0.35 + (limit - mag) / 1.5);
    const alpha = hidden(starAt(s, i)) ? 0.22 * fade : fade;
    const color = starColor(stars.bv[i]);
    const r = starRadius(mag);
    if (mag < 1.7) {
      const glow = ctx.createRadialGradient(x, y, r * 0.5, x, y, r * 5);
      glow.addColorStop(0, `rgba(${color}, ${0.42 * alpha})`);
      glow.addColorStop(1, `rgba(${color}, 0)`);
      ctx.fillStyle = glow;
      ctx.beginPath();
      ctx.arc(x, y, r * 5, 0, 2 * Math.PI);
      ctx.fill();
    }
    ctx.fillStyle = `rgba(${color}, ${alpha})`;
    ctx.beginPath();
    ctx.arc(x, y, r, 0, 2 * Math.PI);
    ctx.fill();
    hits.push({ target: { kind: "star", index: i }, x, y, mag });
  }
  // A star that the user looks for shows also while the sky is too bright for it.
  if (focus?.kind === "star" && !shown.includes(focus.index)) {
    const [x, y] = [points[2 * focus.index], points[2 * focus.index + 1]];
    if (!Number.isNaN(x)) {
      ctx.fillStyle = `rgb(${starColor(stars.bv[focus.index])})`;
      ctx.beginPath();
      ctx.arc(x, y, starRadius(stars.mag[focus.index]), 0, 2 * Math.PI);
      ctx.fill();
      hits.push({ target: focus, x, y, mag: stars.mag[focus.index] });
    }
  }

  ctx.textAlign = "center";
  ctx.shadowColor = "black";
  ctx.shadowBlur = 3;

  // The names of the brightest stars and of the constellations.
  ctx.font = "13px system-ui";
  for (const i of shown) {
    if (stars.mag[i] > Math.min(limit - 1, 1.6)) break;
    const name = stars.names.get(i);
    if (!name) continue;
    ctx.fillStyle = hidden(starAt(s, i)) ? "rgba(220, 228, 255, 0.3)" : "rgba(214, 224, 255, 0.92)";
    uprightLabel(view, starAt(s, i), name, 10);
  }
  stars.constellations.forEach((c, i) => {
    const d = { azimuthDeg: s.labels[2 * i], altitudeDeg: s.labels[2 * i + 1] };
    const p = almucantar.project(view, d);
    if (!p.valid) return;
    if (linesOn) {
      ctx.font = "italic 12px system-ui";
      ctx.fillStyle = `rgba(140, 178, 255, ${i === inRing ? 1 : 0.62})`;
      uprightLabel(view, d, c.name, 0);
    } else if (focus?.kind !== "constellation" || focus.index !== i) return;
    hits.push({
      target: { kind: "constellation", index: i },
      x: p.point.x,
      y: p.point.y,
      mag: 7,
    });
  });
  if (limit >= 3.5) {
    const p = almucantar.project(view, s.galacticCenter);
    if (p.valid) {
      ctx.font = "12px system-ui";
      ctx.fillStyle = "rgba(200, 210, 240, 0.6)";
      uprightLabel(view, s.galacticCenter, "Milky Way center", 6);
      hits.push({ target: { kind: "galactic-center" }, x: p.point.x, y: p.point.y, mag: 6.5 });
    }
  }

  // The path of the body in the ring, under the bodies.
  const path = focus && !lineUp.active ? focusPath(s) : null;
  if (focus && path) drawBodyPath(view, path, pathColor(focus));

  // The planets that the eye sees now, and the one that the user looks for.
  ctx.font = "bold 13px system-ui";
  for (const planet of s.planets) {
    const wanted = focus?.kind === "planet" && focus.planet === planet.planet;
    if (planet.mag > limit + 0.5 && !wanted) continue;
    const p = almucantar.project(view, planet.direction);
    if (!p.valid) continue;
    const alpha = hidden(planet.direction) ? 0.3 : 1;
    ctx.fillStyle = `rgba(${planet.color}, ${alpha})`;
    ctx.beginPath();
    ctx.arc(p.point.x, p.point.y, starRadius(planet.mag) + 1, 0, 2 * Math.PI);
    ctx.fill();
    ctx.fillStyle = `rgba(255, 220, 160, ${alpha})`;
    uprightLabel(view, planet.direction, planet.name, 10);
    hits.push({
      target: { kind: "planet", planet: planet.planet },
      x: p.point.x,
      y: p.point.y,
      mag: planet.mag - 1,
    });
  }

  // The moon with its phase, and the sun.
  const m = almucantar.project(view, s.moon.direction);
  if (m.valid && s.moon.fraction >= 0.01) {
    drawMoon(view, s.moon, s.sun, m.point.x, m.point.y, 11);
    ctx.font = "13px system-ui";
    ctx.fillStyle = "white";
    uprightLabel(view, s.moon.direction, "Moon", 16);
    hits.push({ target: { kind: "moon" }, x: m.point.x, y: m.point.y, mag: -12 });
  }
  const sun = almucantar.project(view, s.sun);
  if (sun.valid) {
    ctx.fillStyle = "#ffe08a";
    ctx.beginPath();
    ctx.arc(sun.point.x, sun.point.y, 13, 0, 2 * Math.PI);
    ctx.fill();
    ctx.font = "13px system-ui";
    ctx.fillStyle = "white";
    uprightLabel(view, s.sun, "Sun", 18);
    hits.push({ target: { kind: "sun" }, x: sun.point.x, y: sun.point.y, mag: -26 });
  }

  // The horizon, the terrain, and the cardinal points.
  ctx.shadowBlur = 0;
  strokeProjected(
    view,
    Array.from({ length: 73 }, (_, i) => ({ azimuthDeg: (i * 5) % 360, altitudeDeg: 0 })),
    profile ? "rgba(255,255,255,0.2)" : "rgba(255,255,255,0.6)",
    1,
  );
  if (profile && !(lineUp.active && lineUp.target === "ridge")) drawTerrain(view, profile);
  ctx.shadowBlur = 3;
  ctx.font = "bold 14px system-ui";
  ctx.fillStyle = "white";
  for (const [az, label] of [
    [0, "N"],
    [90, "E"],
    [180, "S"],
    [270, "W"],
  ] as const) {
    uprightLabel(view, { azimuthDeg: az, altitudeDeg: 0 }, label, 12);
  }
  ctx.shadowBlur = 0;
  ctx.globalAlpha = 1;
  if (!lineUp.active && hasPlace) drawRing(view, s, w, h);
}

/**
 * The path of a body: a line over the horizon or the terrain, a faint dashed line below it, and a
 * dot with the hour at each full hour. Only the hours over the horizon have a label.
 */
function drawBodyPath(view: View, path: BodyPath, color: string) {
  ctx.save();
  ctx.shadowBlur = 0;
  ctx.lineCap = "round";
  for (const line of path.hidden) strokeProjected(view, line, `rgba(${color}, 0.3)`, 1.5, [5, 4]);
  for (const line of path.visible) strokeProjected(view, line, `rgba(${color}, 0.8)`, 2);
  for (const hour of path.hours) {
    const p = almucantar.project(view, hour.direction);
    if (!p.valid) continue;
    ctx.fillStyle = hour.hidden ? `rgba(${color}, 0.3)` : `rgb(${color})`;
    ctx.beginPath();
    ctx.arc(p.point.x, p.point.y, hour.hidden ? 2 : 3, 0, 2 * Math.PI);
    ctx.fill();
  }
  ctx.shadowBlur = 3;
  ctx.font = "11px system-ui";
  ctx.fillStyle = `rgba(${color}, 0.9)`;
  for (const hour of path.hours) {
    if (!hour.hidden) uprightLabel(view, hour.direction, hour.label, 7);
  }
  ctx.restore();
}

/** The place of the ring: it glides between the center of the screen and the object. */
let ring: { x: number; y: number } | null = null;

/** The ring with the object, and an arrow at the ring that leads to an object outside of the screen. */
function drawRing(view: View, s: Sky, w: number, h: number) {
  const { cx, cy } = view.camera;
  const target = focus && targetDirection(focus, s);
  const p = target ? almucantar.project(view, target) : null;
  const inside = !!p?.valid && p.point.x > 0 && p.point.x < w && p.point.y > 0 && p.point.y < h;
  const goal = inside ? p!.point : { x: cx, y: cy };
  const t = reducedMotion?.matches ? 1 : 0.22;
  ring = ring
    ? { x: ring.x + (goal.x - ring.x) * t, y: ring.y + (goal.y - ring.y) * t }
    : { ...goal };
  ctx.strokeStyle = focus ? "#7fd8ff" : "rgba(255, 255, 255, 0.55)";
  ctx.lineWidth = focus ? 2.4 : 1.6;
  ctx.beginPath();
  ctx.arc(ring.x, ring.y, 26, 0, 2 * Math.PI);
  ctx.stroke();
  if (!target || inside) return;
  // From the center, a few degrees toward the target on the great circle, so it works also when the
  // target is behind the camera.
  const center = almucantar.unproject(view, { x: cx, y: cy });
  const step = almucantar.project(view, towardSun(center, target, 3));
  if (!step.valid) return;
  ctx.save();
  ctx.translate(cx, cy);
  ctx.rotate(Math.atan2(step.point.y - cy, step.point.x - cx));
  ctx.fillStyle = "#7fd8ff";
  ctx.beginPath();
  ctx.moveTo(38, -9);
  ctx.lineTo(58, 0);
  ctx.lineTo(38, 9);
  ctx.closePath();
  ctx.fill();
  ctx.restore();
}
const reducedMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)");

// --- The strips ---------------------------------------------------------------------------------

/** The labels of the night: dusk, midnight, and dawn. */
const nightLabels = (n: Night) => [
  ...(n.from === 0 ? [] : [{ at: n.from, text: "dusk" }]),
  ...(n.to === 1439 ? [] : [{ at: n.to, text: "dawn" }]),
  { at: NOON, text: "midnight" },
];

const FLAT: [number, number][] = [
  [0, 0],
  [1440, 0],
];

const nightStrip = new Strip(
  $<HTMLCanvasElement>("night-strip"),
  {
    label: "Time",
    min: 0,
    max: 1439,
    step: 1,
    bigStep: 60,
    text: () => clock.hhmm(clock.time),
    draw: (c, w, h, x, value) => {
      const n = computeNight();
      // The day is lighter, so the dark time shows.
      if (n.dusk !== null && n.dawn !== null) {
        for (const [light, dark] of [
          [x(n.from), x(n.dusk)],
          [x(n.to), x(n.dawn)],
        ]) {
          const gradient = c.createLinearGradient(light, 0, dark, 0);
          gradient.addColorStop(0, "rgba(140, 170, 230, 0.26)");
          gradient.addColorStop(1, "rgba(140, 170, 230, 0)");
          c.fillStyle = gradient;
          c.fillRect(Math.min(light, dark), 4, Math.abs(dark - light), h - 28);
        }
      }
      const color = focus ? colorOf(focus) : "150, 180, 255";
      const points = between(focus ? objectCurve(focus) : FLAT, n.from, n.to);
      // By day, the selected time is not on the strip, so there is no handle.
      const inside = nightMinute() >= n.from && nightMinute() <= n.to;
      drawCurve(c, w, h, x, inside ? value : null, points, nightLabels(n), {
        past: `rgba(${color}, 0.85)`,
        future: `rgba(${color}, 0.3)`,
      });
    },
    onInput: (value) => {
      const n = nightOf();
      clock.dayOffset = value < NOON ? n : n + 1;
      clock.minuteOfDay = (value + NOON) % 1440;
    },
  },
  nightMinute(),
);

const yearStrip = setupYearStrip({
  almucantar,
  canvas: $<HTMLCanvasElement>("year-strip"),
  clock,
  observer: () => observer,
  night: true,
  color: "rgba(127, 170, 255, 0.5)",
});

// --- The frame ----------------------------------------------------------------------------------

let lastView: View | null = null;
let lastSky: Sky | null = null;

function frame() {
  const dpr = window.devicePixelRatio || 1;
  const [width, height] = [canvas.clientWidth, canvas.clientHeight].map((v) => Math.round(v * dpr));
  if (canvas.width !== width || canvas.height !== height)
    [canvas.width, canvas.height] = [width, height];
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

  heading.predict(Date.now() / 1000);
  compass.update(null);
  const view = currentView();
  const s = computeSky(clock.time);
  lastView = view;
  lastSky = s;
  draw(view, s);
  lineUp.frame(view);
  tapMode.check(camera.on && clock.isNow && !lineUp.active);
  if (!lineUp.active) {
    const center = almucantar.unproject(view, { x: view.camera.cx, y: view.camera.cy });
    if (hasPlace) updateFocus(view, s, center);
    showDock(s);
    offerRedLight(s);
  }
  if (placeSheet.sheet.open) showPlaceSheet(s);
  if (objectSheet.open) showObjectSheet(s);
  requestAnimationFrame(frame);
}

function moonText(s: Sky): string {
  return s.moon.direction.altitudeDeg > 0
    ? `The moon is up, ${Math.round(s.moon.fraction * 100)}% lit`
    : "The moon is down";
}

let nightStripKey = "";

function showDock(s: Sky) {
  if (focus) {
    setText("object-name", targetName(focus));
    setText("object-text", [kindText(focus, s), upText(focus, s).now].filter(Boolean).join(", "));
  } else {
    setText("object-name", darkness(s.sun.altitudeDeg));
    setText("object-text", moonText(s));
  }
  setText("time", clock.hhmm(s.time));
  setText("date", clock.date(s.time));
  // The time is there only if it is not now.
  $("now").classList.toggle("hidden", clock.isNow);
  $("time-row").classList.toggle("hidden", clock.isNow);
  const key = `${computeNight().key}:${focus ? keyOf(focus) : ""}`;
  if (key !== nightStripKey) {
    nightStripKey = key;
    const { from, to } = computeNight();
    nightStrip.configure({ min: from, max: to });
  }
  nightStrip.render(nightMinute(), key);
}

// --- The details --------------------------------------------------------------------------------

const objectSheet = setupSheet($("object-sheet"));
let sheetKey = "";

function showObjectSheet(s: Sky) {
  setText("sheet-date", clock.date(s.time, { weekday: "long", month: "long", year: "numeric" }));
  yearStrip.render();
  const n = computeNight();
  const minute = nightMinute();
  const key = `${focus ? keyOf(focus) : ""}:${n.key}:${minute}:${terrainProfile() ? 1 : 0}`;
  if (key === sheetKey) return;
  sheetKey = key;
  for (const id of ["object-curve", "facts"]) $(id).classList.toggle("hidden", !focus);
  const best = focus && bestTime(focus);
  $("best").classList.toggle("hidden", !best);
  if (!focus) {
    setText("sheet-name", darkness(s.sun.altitudeDeg));
    setText("sheet-text", moonText(s));
    return;
  }
  setText("sheet-name", targetName(focus));
  setText("sheet-text", kindText(focus, s));
  const facts: [string, string][] = [
    ["Where", whereText(targetDirection(focus, s))],
    [
      "Best",
      best
        ? `${clock.hhmm(best.time)}, ${Math.round(best.altitudeDeg)}° high`
        : "It isn't up in the dark part of this night",
    ],
    ["Until", upText(focus, s).until + (terrainProfile() ? " (over the mountains)" : "")],
  ];
  const mag =
    focus.kind === "star"
      ? stars.mag[focus.index]
      : focus.kind === "planet"
        ? s.planets[focus.planet].mag
        : null;
  if (mag !== null) facts.push(["Brightness", `Magnitude ${mag.toFixed(1)}`]);
  $("facts").replaceChildren(
    ...facts.map(([name, text]) => {
      const row = document.createElement("div");
      const dt = document.createElement("dt");
      const dd = document.createElement("dd");
      dt.textContent = name;
      dd.textContent = text;
      row.append(dt, dd);
      return row;
    }),
  );

  // The height over the night, with a dot at the selected time.
  const c = scaled($<HTMLCanvasElement>("object-curve"));
  const x = (m: number) => 8 + (m / 1440) * (c.width - 16);
  const points = objectCurve(focus);
  const color = colorOf(focus);
  drawCurve(c.ctx, c.width, c.height, x, null, points, nightLabels(n), {
    past: "",
    future: `rgba(${color}, 0.34)`,
  });
  c.ctx.save();
  drawHandle(c.ctx, x(minute), 4, c.height - 24);
  c.ctx.restore();
}

/** A canvas for one drawing, with the pixels of the screen. */
function scaled(element: HTMLCanvasElement) {
  const dpr = window.devicePixelRatio || 1;
  const [width, height] = [element.clientWidth, element.clientHeight];
  [element.width, element.height] = [Math.round(width * dpr), Math.round(height * dpr)];
  const ctx = element.getContext("2d")!;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  return { ctx, width, height };
}

const openObject = () => {
  sheetKey = "";
  objectSheet.show();
};
$("name").addEventListener("click", openObject);
onDockPull($("dock"), (up) => up && openObject());
onPull($("pull"), (up) => up && openObject(), openObject);
$("best").addEventListener("click", () => {
  const best = focus && bestTime(focus);
  if (!focus || !best) return;
  clock.select(best.time);
  // Its place in the sky is another one then, so the view or the arrow goes there.
  goTo(focus);
  objectSheet.hide();
});

/** Leads the user to an object: an arrow with the sensors, and a turn of the view without them. */
function goTo(target: Target) {
  pin(target, null);
  if (sensors.active) return;
  const d = directionAt(target, clock.time);
  dragAzimuth = d.azimuthDeg;
  dragPitch = Math.max(-80, Math.min(89, d.altitudeDeg));
}

// --- The search ---------------------------------------------------------------------------------

interface Entry {
  name: string;
  kind: string;
  target: Target;
}

const entries: Entry[] = [
  ...PLANETS.map((p) => ({
    name: p.name,
    kind: "Planet",
    target: { kind: "planet", planet: p.planet } as Target,
  })),
  { name: "Moon", kind: "Moon", target: { kind: "moon" } },
  { name: "Sun", kind: "Star", target: { kind: "sun" } },
  { name: "Milky Way center", kind: "Milky Way", target: { kind: "galactic-center" } },
  ...stars.constellations.map((c, i) => ({
    name: c.name,
    kind: "Constellation",
    target: { kind: "constellation", index: i } as Target,
  })),
  ...[...stars.names].map(([i, name]) => ({
    name,
    kind: `Star · ${stars.mag[i].toFixed(1)}`,
    target: { kind: "star", index: i } as Target,
  })),
];

/** Without accents and in lower case, so "Alnilam" also finds "alnilam". */
const fold = (text: string) => text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();

const searchSheet = setupSheet($("search"));
const findInput = $<HTMLInputElement>("find-input");

function resultRow(target: Target, name: string, text: string): HTMLButtonElement {
  const row = document.createElement("button");
  const dot = document.createElement("span");
  dot.className = "dot";
  dot.style.setProperty("--dot", colorOf(target));
  const words = document.createElement("span");
  const title = document.createElement("b");
  title.textContent = name;
  const note = document.createElement("span");
  note.className = "soft";
  note.textContent = text;
  words.append(title, note);
  row.append(dot, words);
  row.addEventListener("click", () => {
    goTo(target);
    searchSheet.hide();
  });
  return row;
}

function showFindResults() {
  const query = fold(findInput.value.trim());
  $("up-list").classList.toggle("hidden", !!query);
  const found = !query
    ? []
    : entries
        .filter((e) => fold(e.name).includes(query))
        .sort(
          (a, b) =>
            Number(!fold(a.name).startsWith(query)) - Number(!fold(b.name).startsWith(query)),
        )
        .slice(0, 12);
  $("find-results").replaceChildren(
    ...(query && !found.length
      ? [Object.assign(document.createElement("p"), { textContent: "Nothing has this name" })]
      : found.map((e) => {
          const now = computeSky(clock.time);
          const d = targetDirection(e.target, now);
          return resultRow(e.target, e.name, rowText(e.target, d, now));
        })),
  );
}

/** Where a thing is, for a row: "Southeast, four fists up". */
function rowText(target: Target, d: Horizontal, s: Sky): string {
  const kind = kindText(target, s);
  const where =
    d.altitudeDeg < 0
      ? `below the horizon, ${compassWord(d.azimuthDeg)}`
      : `${compassWord(d.azimuthDeg)}, ${fistsUp(d.altitudeDeg)}`;
  return (
    where[0].toUpperCase() +
    where.slice(1) +
    (target.kind === "moon" || kind.includes("binoculars")
      ? `, ${kind.replace("Planet for ", "for ")}`
      : "")
  );
}

/** What is up now, the highest first. In the light of the day, what is up at dusk. */
function showUpNow() {
  const n = computeNight();
  const minute = nightMinute();
  const dark = almucantar.sunPosition(clock.time, observer).altitudeDeg < -6;
  const dusk = !dark && n.dusk !== null ? n.start + (n.dusk + 30) * 60 : null;
  const time = dusk ?? clock.time;
  setText("up-title", dusk === null ? "Up now" : `Up tonight at ${clock.hhmm(time)}`);
  const bright: Target[] = [
    { kind: "moon" },
    ...PLANETS.filter((p) => almucantar.planetMagnitude(p.planet, time) < 6.5).map((p): Target => ({
      kind: "planet",
      planet: p.planet,
    })),
    ...[...stars.names.keys()]
      .filter((i) => stars.mag[i] < 1.3)
      .map((index): Target => ({ kind: "star", index })),
  ];
  if (dusk === null && !dark) bright.unshift({ kind: "sun" });
  const profile = terrainProfile();
  const rows = bright
    .map((target) => ({ target, d: directionAt(target, time) }))
    .filter(({ d }) => d.altitudeDeg > Math.max(1, horizonAt(profile, d.azimuthDeg)))
    .sort((a, b) => b.d.altitudeDeg - a.d.altitudeDeg)
    .slice(0, 9);
  const [from, to] = [(n.dusk ?? 240) - 60, (n.dawn ?? 1200) + 60];
  const s = computeSky(time);
  const list = rows.map(({ target, d }) => {
    const row = resultRow(target, targetName(target), rowText(target, d, s));
    // In the light of the day, the object is there only later.
    if (dusk !== null) row.addEventListener("click", () => clock.select(dusk), { capture: true });
    const chart = document.createElement("canvas");
    row.append(chart);
    return { row, chart, target };
  });
  $("up-now").replaceChildren(
    ...(list.length
      ? list.map((l) => l.row)
      : [Object.assign(document.createElement("p"), { textContent: "No bright object is up." })]),
  );
  for (const { chart, target } of list) {
    const c = scaled(chart);
    const x = (m: number) => ((m - from) / (to - from)) * c.width;
    drawCurve(c.ctx, c.width, c.height, x, null, objectCurve(target), [], {
      past: "",
      future: `rgba(${colorOf(target)}, 0.42)`,
    });
    const at = dusk === null ? minute : n.dusk! + 30;
    c.ctx.fillStyle = "#fff";
    c.ctx.fillRect(x(at) - 1, 0, 2, c.height);
  }
  const hour = (m: number) => clock.hhmm(n.start + m * 60);
  setText(
    "up-note",
    `The line is ${dusk === null ? "the selected time" : "the first dark hour"}. Each shape shows the height from ${hour(from)} to ${hour(to)}.`,
  );
}

$("find-button").addEventListener("click", () => {
  findInput.value = "";
  showFindResults();
  searchSheet.show();
  showUpNow();
  // With a mouse there is a keyboard. On a phone, the keyboard would cover the list.
  if (window.matchMedia?.("(hover: hover)").matches) findInput.focus();
});
$("search-close").addEventListener("click", () => searchSheet.hide());
findInput.addEventListener("input", showFindResults);
findInput.addEventListener("keydown", (e) => {
  if (e.key !== "Enter") return;
  // Else the key also presses the search button, which gets the focus back.
  e.preventDefault();
  $("find-results").querySelector("button")?.click();
});

// --- The place, the sensors, and the camera -----------------------------------------------------

/** Changes the place: the sky, the terrain, and the declination follow. */
function setPlace(next: StoredPlace) {
  place = next;
  observer = next.observer;
  clock.zone = next.timeZone;
  localStorage.setItem(PLACE_KEY, JSON.stringify(next));
  hasPlace = true;
  if (terrainOn) terrain.update(observer);
  heading.move(observer, Date.now() / 1000);
  placePanel.refresh();
  firstStart.hide();
  showPlaceName();
  void nameTown();
}

function showPlaceName() {
  setText("place-name", placeLabel(place));
}

/** A location of the device gets the name of the nearest town. */
async function nameTown() {
  const at = place;
  if (at.manual || at.probable) return;
  const town = await townAt(baseMapUrl, at.observer);
  if (!town || place !== at) return;
  place = withTown(at, town);
  localStorage.setItem(PLACE_KEY, JSON.stringify(place));
  placePanel.refresh();
  showPlaceName();
}

async function startSensors() {
  if (!(await sensors.start()))
    showMessage("The motion sensors are not allowed. Drag to look around.");
}

async function useLocation() {
  const position = await locate();
  if (position) return setPlace(gpsPlace(position));
  showMessage("No location. Choose your place on the map.");
  if (!hasPlace) choosePlace("map");
}

/** The map covers the screen, so the question of the first start goes away until it closes. */
function choosePlace(first: PanelStart) {
  firstStart.hide();
  placePanel.open(first);
}

const firstStart = setupFirstStart({
  // Both run in the tap: iOS gives the sensors only then.
  location: () => void Promise.all([startSensors(), useLocation()]),
  choose: () => {
    void startSensors();
    choosePlace("search");
  },
});

$("camera-button").addEventListener("click", async () => {
  if (camera.on) return camera.stop();
  if (!(await camera.start())) showMessage("The camera is not available.");
});
$("now").addEventListener("click", () => clock.setNow());

const placeSheet = setupPlaceSheet({
  panel: () => placePanel,
  useLocation: () => void useLocation(),
  tapAlign: () => void startTapAlignment(),
  fovKey: "sternstunde-fov",
});

function showPlaceSheet(s: Sky) {
  setText("sheet-place", placeLabel(place));
  setText("sheet-source", placeSource(place));
  setText("sheet-day", `${darkness(s.sun.altitudeDeg)}. ${moonText(s)}.`);
  setText("terrain-status", terrainStatus());
  // At night, the red light is the first row. The other rows keep their order.
  const before = $("place-sheet").querySelector(
    s.sun.altitudeDeg < -6 ? ".place-rows" : ".view-rows h3 + *",
  );
  const red = $("night-on").parentElement!;
  if (before && before !== red && before.previousElementSibling !== red) before.before(red);
}

setupSwitch("lines-on", LINES_SETTING, linesOn, (on) => (linesOn = on));
setupSwitch("terrain-on", TERRAIN_SETTING, terrainOn, (on) => {
  terrainOn = on;
  if (!on) terrain.stop();
  else if (hasPlace) terrain.update(observer);
});
setupSwitch("night-on", NIGHT_SETTING, nightOn, setNight);

function setNight(on: boolean) {
  nightOn = on;
  $<HTMLInputElement>("night-on").checked = on;
  $("night").classList.toggle("hidden", !on);
}
setNight(nightOn);

/** Offers the red light one time, when the sky of now is fully dark. */
function offerRedLight(s: Sky) {
  if (s.sun.altitudeDeg > -18 || nightOn || !clock.isNow || !hasPlace) return;
  if (localStorage.getItem(NIGHT_OFFERED)) return;
  localStorage.setItem(NIGHT_OFFERED, "true");
  const on = () => {
    localStorage.setItem(NIGHT_SETTING, "true");
    setNight(true);
  };
  showMessage("It is fully dark", { label: "Red light", run: on }, 60000, true);
}

setText("credits", stars.attribution);

// --- Line up ------------------------------------------------------------------------------------

/** The bright objects of the sky: the stars to magnitude 2.5, the planets, the moon, the sun. */
function alignCandidates(s: Sky): AlignCandidate<Target>[] {
  const list: AlignCandidate<Target>[] = [];
  for (let i = 0; i < stars.mag.length && stars.mag[i] <= ALIGN_MAX_MAG; i++)
    list.push({ target: { kind: "star", index: i }, direction: starAt(s, i), mag: stars.mag[i] });
  for (const p of s.planets)
    list.push({ target: { kind: "planet", planet: p.planet }, direction: p.direction, mag: p.mag });
  list.push({ target: { kind: "moon" }, direction: s.moon.direction, mag: -12 });
  list.push({ target: { kind: "sun" }, direction: s.sun, mag: -26 });
  return list;
}

/** The object that the user looks for, if it can be a target: not a constellation or a region. */
function alignSelected(s: Sky): AlignCandidate<Target> | null {
  if (!pinned || pinned.kind === "constellation" || pinned.kind === "galactic-center") return null;
  return { target: pinned, direction: targetDirection(pinned, s), mag: 0 };
}

const lineUp = setupLineUp({
  almucantar,
  heading,
  camera,
  video: $<HTMLVideoElement>("camera"),
  baseMapUrl,
  observer: () => observer,
  hasPlace: () => hasPlace,
  bright: (t) =>
    alignCandidates(computeSky(t))
      .filter((c) => c.target.kind === "star" || c.target.kind === "planet")
      .map((c) => ({ name: targetName(c.target), mag: c.mag, direction: c.direction })),
  terrain: terrainProfile,
  placeErrorM: () => placeErrorM(place),
  word: "sky",
  openPlace: () => {
    showMessage("First choose your place. Every place has its own sky.");
    choosePlace("search");
  },
  onOpen: () => {
    clock.pause();
    document.body.classList.add("lining-up");
  },
  onClose: () => {
    clock.resume();
    document.body.classList.remove("lining-up");
  },
});
const compass = setupCompassButton(sensors, heading, {
  lineUp: () => void lineUp.open(),
  start: () => void startSensors(),
});

async function startTapAlignment() {
  if (!sensors.active) return showMessage("This needs the motion sensors of a phone.");
  if (!(await camera.start())) return showMessage("The camera is not available.");
  clock.setNow();
  const target = lastSky ? alignSelected(lastSky)?.target : null;
  tapMode.start(
    target
      ? `Point at ${targetName(target)} and tap it in the image.`
      : "Point at a bright star, a planet, or the moon, and tap it.",
  );
}

/**
 * The old alignment, with the object that the user tapped in the camera image. The drawn objects
 * are off by the error of the heading, so `pickAlignTarget` finds the object from the direction of
 * the tap, not from the drawn objects near it. An object that the user looks for comes first.
 */
function alignWith(view: View, x: number, y: number) {
  tapMode.stop();
  // The camera shows the sky of now.
  const s = computeSky(Date.now() / 1000);
  const pick = pickAlignTarget(
    almucantar.unproject(view, { x, y }),
    heading.sigmaDeg,
    alignCandidates(s),
    alignSelected(s),
  );
  if (pick.kind === "selected-elsewhere")
    return showMessage(
      `${targetName(pick.target)} is at ${pick.altitudeDeg.toFixed(0)}° altitude, not at the tap.`,
    );
  if (pick.kind === "not-found") return showMessage("Tap a bright star, a planet, or the moon.");
  try {
    const azimuth = pick.direction.azimuthDeg;
    const measurement = almucantar.headingFromDirection(view, { x, y }, azimuth, 0.3);
    const before = heading.sigmaDeg;
    const turned = heading.apply(measurement, Date.now() / 1000);
    heading.keep();
    showMessage(`Lined up. ${offText(turned, "sky", null, before)}.`);
  } catch (e) {
    // The core rejects a direction that gives no heading (for example near the zenith).
    if (!(e instanceof RangeError)) throw e;
    showMessage(`Not lined up: ${e.message}.`);
  }
}

// --- Input --------------------------------------------------------------------------------------

/** The object nearest to a screen point, within `radius` pixels. A brighter object wins a tie. */
function hitAt(x: number, y: number, radius: number): Hit | null {
  let best: Hit | null = null;
  let bestScore = Infinity;
  for (const hit of hits) {
    const distance = Math.hypot(hit.x - x, hit.y - y);
    if (distance > radius) continue;
    const score = distance + hit.mag * 3;
    if (score < bestScore) {
      best = hit;
      bestScore = score;
    }
  }
  return best;
}

function look(azimuth: number, pitch: number) {
  dragAzimuth = (dragAzimuth + azimuth + 360) % 360;
  dragPitch = Math.max(-80, Math.min(89, dragPitch + pitch));
}
function zoom(factor: number) {
  if (!camera.on) skyFovDeg = Math.max(20, Math.min(120, (skyFovDeg || defaultFov()) * factor));
}

let pointer: { x: number; y: number; moved: boolean } | null = null;
canvas.addEventListener("pointerdown", (e) => {
  pointer = { x: e.clientX, y: e.clientY, moved: false };
});
window.addEventListener("pointermove", (e) => {
  if (!pointer) return;
  const dx = e.clientX - pointer.x;
  const dy = e.clientY - pointer.y;
  if (!pointer.moved && Math.hypot(dx, dy) < 6) return;
  pointer.moved = true;
  if (sensors.active) return;
  const scale = (skyFovDeg || defaultFov()) / canvas.clientWidth;
  look(-dx * scale, dy * scale);
  pointer.x = e.clientX;
  pointer.y = e.clientY;
});
window.addEventListener("pointerup", (e) => {
  const tap = pointer && !pointer.moved;
  pointer = null;
  if (!tap || e.target !== canvas || !lastView || !lastSky) return;
  if (tapMode.active) return alignWith(lastView, e.clientX, e.clientY);
  const hit = hitAt(e.clientX, e.clientY, 32);
  const { cx, cy } = lastView.camera;
  pin(hit?.target ?? null, almucantar.unproject(lastView, { x: cx, y: cy }));
});
window.addEventListener("pointercancel", () => (pointer = null));
canvas.addEventListener(
  "wheel",
  (e) => {
    e.preventDefault();
    zoom(Math.exp(e.deltaY * 0.001));
  },
  { passive: false },
);
canvas.addEventListener("keydown", (e) => {
  if (e.key === "+" || e.key === "=") return zoom(0.8);
  if (e.key === "-") return zoom(1.25);
  if (e.key === "Enter") return openObject();
  const step = { ArrowLeft: [-5, 0], ArrowRight: [5, 0], ArrowUp: [0, 5], ArrowDown: [0, -5] }[
    e.key
  ];
  if (!step || sensors.active) return;
  e.preventDefault();
  look(step[0], step[1]);
});

// --- Start --------------------------------------------------------------------------------------

if ("serviceWorker" in navigator && location.protocol !== "http:") {
  void navigator.serviceWorker.register("./sw.js");
}

const placePanel = setupPlacePanel({
  almucantar,
  tileCache,
  baseMapUrl,
  current: () => ({ observer, name: place.name, zone: clock.zone }),
  hasPlace: () => hasPlace,
  terrainState: () => terrain.state,
  setPlace,
  showMessage,
  onClose: () => {
    if (!hasPlace) firstStart.show();
  },
});

showPlaceName();
if (hasPlace) {
  void nameTown();
  if (terrainOn) terrain.update(observer);
  // iOS can need a tap for the sensors: then the compass button asks for it.
  void sensors.start();
  // The location can be a new one. The app reads it only if the user allowed it before.
  if (!place.manual)
    void locationAllowed().then(async (allowed) => {
      const position = allowed ? await locate() : null;
      if (position && !place.manual) setPlace(gpsPlace(position));
    });
} else {
  firstStart.show();
}
requestAnimationFrame(frame);
