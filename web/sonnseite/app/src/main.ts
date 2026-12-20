// The Sonnseite PWA: the sky with the path of the sun, the time when the sun is at the mark in the
// middle of the screen, and the day as a strip that the user drags. The core comes from
// @almucantar/core (WebAssembly), and the frame of the screen from @almucantar/web-shared.

import { DayKind, load } from "@almucantar/core";
import type { AzimuthCrossing, HorizonProfile, Horizontal, Polyline, View } from "@almucantar/core";
import { compassWord } from "@almucantar/web-shared/angles";
import { Clock } from "@almucantar/web-shared/clock";
import { COMPASS_HTML, setupCompassButton } from "@almucantar/web-shared/compassButton";
import {
  firstStartHtml,
  locate,
  locationAllowed,
  setupFirstStart,
} from "@almucantar/web-shared/firstStart";
import { Heading, minutesPerDegree } from "@almucantar/web-shared/heading";
import { icon } from "@almucantar/web-shared/icons";
import { LINE_UP_HTML, setupLineUp } from "@almucantar/web-shared/lineUp";
import { offText } from "@almucantar/web-shared/aimText";
import { showMessage } from "@almucantar/web-shared/message";
import { litOutline, towardSun } from "@almucantar/web-shared/moon";
import type { MoonAt } from "@almucantar/web-shared/moon";
import { screenRotation, upright } from "@almucantar/web-shared/orientation";
import { css, mix, skyColors } from "@almucantar/web-shared/panorama";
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
import { CameraView, Sensors } from "@almucantar/web-shared/sensors";
import {
  TERRAIN_SWITCH,
  lensSheetHtml,
  placeSheetHtml,
  placeSource,
  setupPlaceSheet,
  setupSwitch,
  switchRow,
} from "@almucantar/web-shared/placeSheet";
import { onDockPull, onPull, setupSheet } from "@almucantar/web-shared/sheet";
import { PLANETS } from "@almucantar/web-shared/stars";
import { Strip, drawCurve, drawLabels } from "@almucantar/web-shared/strip";
import {
  Terrain,
  TileCache,
  cacheStorageStore,
  decodePng,
  localStorageIndex,
} from "@almucantar/web-shared/terrain";
import { terrainLine } from "@almucantar/web-shared/terrainLine";
import { townAt } from "@almucantar/web-shared/towns";
import { setupYearStrip } from "@almucantar/web-shared/yearStrip";
import { fromWallTime, wallTime } from "@almucantar/web-shared/zone";
import baseMapUrl from "../../../../assets/basemap/basemap.json?url";
import zoneTab from "../../../../assets/tzdata/zone.tab?raw";
import { isWholeYear, nextDates, seasonsAbove, yearCurve, yearText } from "./year";

const almucantar = await load();

// --- The page -----------------------------------------------------------------------------------

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

$("ui").innerHTML = `
<div class="top-bar frame">
  <button id="place" class="pill">${icon("pin")}<span id="place-name"></span></button>
  ${COMPASS_HTML}
</div>
<button id="answer" class="glass frame hidden"></button>
<div id="dock" class="glass">
  <button id="pull" class="grip" aria-label="The year" aria-expanded="false"></button>
  <div class="dock-head">
    <div class="grow"><span id="time" class="time"></span><span id="date" class="soft"></span></div>
    <button id="now" class="now hidden">Now</button>
    <button id="camera-button" class="round" aria-label="Camera" aria-pressed="false">${icon("camera")}</button>
  </div>
  <canvas id="day-strip" class="strip"></canvas>
  <canvas id="year-strip" class="strip hidden"></canvas>
</div>
${LINE_UP_HTML}
${firstStartHtml("The sun takes a different path in every place.")}
<div id="scrim" class="hidden"></div>
${placeSheetHtml(TERRAIN_SWITCH + switchRow("guides-on", "Longest and shortest day"))}
${lensSheetHtml("the sun", "")}
<section id="year-sheet" class="sheet hidden" role="dialog" aria-label="The sun at your mark" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2>The sun at your mark</h2>
  <p id="year-where" class="soft"></p>
  <canvas id="year-curve" role="img"></canvas>
  <p id="year-text"></p>
  <div id="year-days"></div>
</section>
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

// The place: the location of the device, a place that the user dropped on the map, or the most
// probable place from the time zone and the locale (@almucantar/web-shared/place).
const PLACE_KEY = "sonnseite-place";
let place = loadPlace(PLACE_KEY, zoneTab);
let observer = place.observer;
let hasPlace = !place.probable;
const clock = new Clock(place.timeZone);

// The view without sensors: the user drags it.
let dragAzimuth = 180;
let dragPitch = 20;

const heading = new Heading(almucantar);
const sensors = new Sensors((source) => heading.start(source, observer, Date.now() / 1000));
const camera = new CameraView($<HTMLVideoElement>("camera"), () => {
  $("camera-button").setAttribute("aria-pressed", String(camera.on));
});

/** The old alignment, in the sheet of the lens: the next tap on the image is the sun. */
let tapping = false;

const MAX_MARK_ALTITUDE_DEG = 75;

// The terrain horizon. It needs the place.
const TERRAIN_SETTING = "sonnseite-terrain-on";
const GUIDES_SETTING = "sonnseite-guides-on";
let terrainOn = localStorage.getItem(TERRAIN_SETTING) !== "false";
let guidesOn = localStorage.getItem(GUIDES_SETTING) !== "false";
let terrainVersion = 0;
const tileCache = new TileCache({
  store: cacheStorageStore(),
  ...localStorageIndex(),
  fetch: (url, init) => fetch(url, init),
  now: () => Date.now(),
});
const terrain = new Terrain({
  almucantar,
  cache: tileCache,
  decode: decodePng,
  onChange: (state) => {
    if (state.kind === "ready" || state.kind === "off") terrainVersion++;
  },
});

/** The profile of the terrain, or null while it is not ready or switched off. */
const terrainProfile = () => (terrain.state.kind === "ready" ? terrain.state.profile : null);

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

// --- The day (calculated once per day and place) --------------------------------------------------

interface Day {
  key: string;
  start: number;
  end: number;
  path: Horizontal[];
  daySegments: Horizontal[][];
  /** The parts of the path above the horizon but behind the terrain. */
  hiddenSegments: Horizontal[][];
  hours: { direction: Horizontal; label: string }[];
  /** The sunrise and the sunset, and the same over the terrain. */
  summary: string;
  terrainSummary: string;
  /** The altitude of the sun over the minutes of the day, for the strip. */
  curve: [number, number][];
  ends: { at: number; text: string }[];
  guides: Horizontal[][];
}

let day: Day | null = null;

function computeDay(): Day {
  const start = clock.startOfDay();
  const end = clock.startOfDay(clock.dayOffset + 1);
  const key = `${start}:${clock.zone}:${observer.latitudeDeg}:${observer.longitudeDeg}:${terrainVersion}`;
  if (day?.key === key) return day;
  const profile = terrainProfile();
  const points = almucantar.sunPath(observer, start, end);
  const segments = (
    pts: typeof points,
    keep: (h: Horizontal) => boolean = (h) => h.altitudeDeg >= 0,
  ) => {
    const result: Horizontal[][] = [];
    let current: Horizontal[] = [];
    for (const p of pts) {
      if (keep(p.position)) current.push(p.position);
      else if (current.length) {
        if (current.length > 1) result.push(current);
        current = [];
      }
    }
    if (current.length > 1) result.push(current);
    return result;
  };
  // With the terrain, the parts of the path behind the terrain are a separate, dimmer line.
  const terrainAt = (h: Horizontal) => {
    const t = profile ? almucantar.terrainAltitudeDeg(profile, h.azimuthDeg) : NaN;
    return Number.isNaN(t) ? 0 : t;
  };
  const visible = (h: Horizontal) => h.altitudeDeg >= 0 && h.altitudeDeg >= terrainAt(h);
  const hidden = (h: Horizontal) => h.altitudeDeg >= 0 && h.altitudeDeg < terrainAt(h);
  const events = almucantar.sunEvents(observer, start, end);
  const summary =
    events.kind === DayKind.polarDay
      ? "Polar day"
      : events.kind === DayKind.polarNight
        ? "Polar night"
        : events.crossings
            .map((c) => `${c.rising ? "Sunrise" : "Sunset"} ${clock.hhmm(c.unixUtc)}`)
            .join(" · ");
  let terrainSummary = "";
  if (profile) {
    const t = almucantar.terrainEvents(observer, profile, start, end);
    terrainSummary =
      t.kind === DayKind.polarDay
        ? "Over the terrain all day"
        : t.kind === DayKind.polarNight
          ? "Behind the terrain all day"
          : "Over the terrain: " +
            t.crossings.map((c) => `${c.rising ? "↑" : "↓"} ${clock.hhmm(c.unixUtc)}`).join(" ");
  }
  const year = wallTime(clock.zone, start * 1000).year;
  const guides = [6, 12].flatMap((month) => {
    const s = fromWallTime(clock.zone, year, month, 21) / 1000;
    return segments(almucantar.sunPath(observer, s, s + 86400));
  });
  day = {
    key,
    start,
    end,
    path: points.map((p) => p.position),
    daySegments: segments(points, visible),
    hiddenSegments: profile ? segments(points, hidden) : [],
    hours: points
      .filter((p) => (p.unixUtc - start) % 3600 === 0 && p.position.altitudeDeg > -6)
      .map((p) => ({
        direction: p.position,
        label: String(wallTime(clock.zone, p.unixUtc * 1000).hour).padStart(2, "0"),
      })),
    summary,
    terrainSummary,
    curve: points.map((p) => [
      ((p.unixUtc - start) / (end - start)) * 1440,
      p.position.altitudeDeg,
    ]),
    ends:
      events.kind === DayKind.polarDay || events.kind === DayKind.polarNight
        ? [{ at: 720, text: summary }]
        : events.crossings.map((c) => ({
            at: ((c.unixUtc - start) / (end - start)) * 1440,
            text: clock.hhmm(c.unixUtc),
          })),
    guides,
  };
  return day;
}

// --- The view -----------------------------------------------------------------------------------

function currentView(): View {
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  const fov = camera.on ? placeSheet.fovDeg : width < height ? 60 : 90;
  const q = sensors.deviceToEnu;
  return {
    deviceToEnu: q ?? upright(dragAzimuth, dragPitch),
    screenRotation: q
      ? screenRotation(
          screen.orientation?.angle ?? (window as { orientation?: number }).orientation ?? 0,
        )
      : 0,
    headingOffsetDeg: q ? heading.estimate.offsetDeg + lineUp.extraOffsetDeg : 0,
    camera: almucantar.cameraFromFov(width, height, fov),
  };
}

// --- Drawing ------------------------------------------------------------------------------------

function strokeLines(lines: Polyline[], color: string, width: number, dash: number[] = []) {
  ctx.strokeStyle = color;
  ctx.lineWidth = width;
  ctx.setLineDash(dash);
  for (const line of lines) {
    if (line.length < 2) continue;
    ctx.beginPath();
    ctx.moveTo(line[0].x, line[0].y);
    for (const p of line.slice(1)) ctx.lineTo(p.x, p.y);
    ctx.stroke();
  }
  ctx.setLineDash([]);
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

/**
 * Draws the moon at (x, y) with the lit part toward the sun. The direction of the sun on the
 * screen comes from a point 1° from the moon toward the sun, see `towardSun`.
 */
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
    // The y axis of the outline is perpendicular to the direction of the sun.
    const sx = x + (ux * px - uy * py) * r;
    const sy = y + (uy * px + ux * py) * r;
    if (i === 0) ctx.moveTo(sx, sy);
    else ctx.lineTo(sx, sy);
  });
  ctx.closePath();
  ctx.fill();
}

/**
 * Draws the terrain horizon: a line, and in the sky view (without the camera) a fill below
 * it. The fill is a band down to 10° below the terrain, in steps of 1° of azimuth.
 */
function drawTerrain(view: View, profile: HorizonProfile) {
  const line = terrainLine(almucantar, profile, 1);
  if (!camera.on) {
    // One path and one fill for all bands, so the edges between the bands do not show.
    ctx.fillStyle = "rgba(62, 78, 98, 0.92)";
    ctx.beginPath();
    for (let i = 0; i < 360; i++) {
      const corners = [
        line[i],
        line[i + 1],
        { azimuthDeg: line[i + 1].azimuthDeg, altitudeDeg: line[i + 1].altitudeDeg - 10 },
        { azimuthDeg: line[i].azimuthDeg, altitudeDeg: line[i].altitudeDeg - 10 },
      ].map((h) => almucantar.project(view, h));
      if (!corners.every((p) => p.valid)) continue;
      corners.forEach((p, k) =>
        k ? ctx.lineTo(p.point.x, p.point.y) : ctx.moveTo(p.point.x, p.point.y),
      );
      ctx.closePath();
    }
    ctx.fill("nonzero");
  }
  strokeLines(almucantar.projectLine(view, line), "rgba(255, 255, 255, 0.75)", camera.on ? 2 : 1);
}

/**
 * The sky view without the camera: a sky in the colors of the height of the sun, a glow around
 * the sun, and the ground below the horizon, light by day.
 */
function drawSkyView(view: View, sun: Horizontal, w: number, h: number) {
  const [top, low] = skyColors(sun.altitudeDeg);
  const day = Math.min(1, Math.max(0, (sun.altitudeDeg + 6) / 12));
  // The horizon below the middle of the screen gives the end of the gradient.
  const middle = almucantar.unproject(view, { x: w / 2, y: h / 2 });
  const azimuth = Number.isFinite(middle.azimuthDeg) ? middle.azimuthDeg : 180;
  const horizon = almucantar.project(view, { azimuthDeg: azimuth, altitudeDeg: 0 });
  const zenith = almucantar.project(view, { azimuthDeg: azimuth, altitudeDeg: 60 });
  const y0 = zenith.valid ? zenith.point.y : 0;
  const y1 = horizon.valid ? horizon.point.y : h;
  const sky = ctx.createLinearGradient(0, Math.min(y0, y1 - 1), 0, y1);
  sky.addColorStop(0, css(top));
  sky.addColorStop(1, css(low));
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, w, h);
  const s = almucantar.project(view, sun);
  if (s.valid && sun.altitudeDeg > -10) {
    const strength = Math.min(1, (sun.altitudeDeg + 10) / 14);
    const glow = ctx.createRadialGradient(
      s.point.x,
      s.point.y,
      0,
      s.point.x,
      s.point.y,
      Math.max(w, h) * 0.6,
    );
    glow.addColorStop(0, `rgba(255, 220, 150, ${0.45 * strength})`);
    glow.addColorStop(0.35, `rgba(255, 180, 90, ${0.12 * strength})`);
    glow.addColorStop(1, "rgba(255, 180, 90, 0)");
    ctx.fillStyle = glow;
    ctx.fillRect(0, 0, w, h);
  }
  // The ground: each piece of the horizon line moved far toward the nadir closes the area below.
  const below = almucantar.project(view, { azimuthDeg: azimuth, altitudeDeg: -30 });
  let dx = 0;
  let dy = 1;
  if (horizon.valid && below.valid) {
    const length = Math.hypot(below.point.x - horizon.point.x, below.point.y - horizon.point.y);
    if (length > 1) {
      dx = (below.point.x - horizon.point.x) / length;
      dy = (below.point.y - horizon.point.y) / length;
    }
  }
  const far = (w + h) * 2;
  ctx.fillStyle = css(mix([10, 14, 22], [47, 60, 80], day));
  for (const line of almucantar.horizonLine(view)) {
    if (line.length < 2) continue;
    ctx.beginPath();
    line.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
    for (let i = line.length - 1; i >= 0; i--)
      ctx.lineTo(line[i].x + dx * far, line[i].y + dy * far);
    ctx.closePath();
    ctx.fill();
  }
}

/**
 * The path while the heading is not sure: a soft band with the width of the error. The error moves
 * the path only to the left and to the right.
 */
function drawRoughPath(view: View, d: Day, sigmaDeg: number) {
  const width = Math.min(40, sigmaDeg);
  const pixels = view.camera.fx * Math.tan((width * Math.PI) / 180);
  const copies = 8;
  for (let i = -copies; i <= copies; i++) {
    const shifted = { ...view, headingOffsetDeg: view.headingOffsetDeg + (i / copies) * width };
    for (const s of d.daySegments)
      strokeLines(
        almucantar.projectLine(shifted, s),
        "rgba(255, 200, 61, 0.05)",
        (pixels / copies) * 2.4,
      );
  }
  for (const s of d.daySegments)
    strokeLines(almucantar.projectLine(view, s), "#ffc83d", 2.4, [2, 8]);
}

function draw(
  view: View,
  d: Day,
  sun: Horizontal,
  moon: MoonAt | null,
  crossing: AzimuthCrossing | null,
  unsure: boolean,
) {
  const w = canvas.clientWidth;
  const h = canvas.clientHeight;
  ctx.clearRect(0, 0, w, h);
  ctx.shadowBlur = 0;
  if (!camera.on) drawSkyView(view, sun, w, h);
  ctx.textAlign = "center";
  ctx.shadowColor = "rgba(10, 25, 50, 0.75)";
  ctx.shadowBlur = 4;
  ctx.fillStyle = "white";
  ctx.font = "bold 14px system-ui";

  if (guidesOn)
    for (const g of d.guides)
      strokeLines(almucantar.projectLine(view, g), "rgba(255,255,255,0.5)", 1.6, [1, 6]);
  if (unsure) drawRoughPath(view, d, heading.sigmaDeg);
  else {
    strokeLines(almucantar.projectLine(view, d.path), "rgba(255,200,61,0.35)", 2, [8, 6]);
    for (const s of d.hiddenSegments)
      strokeLines(almucantar.projectLine(view, s), "rgba(255,200,61,0.5)", 2, [3, 5]);
    for (const s of d.daySegments) {
      const lines = almucantar.projectLine(view, s);
      strokeLines(lines, "rgba(122,61,0,0.28)", 7);
      strokeLines(lines, "#ffc83d", 3.8);
    }
    for (const mark of d.hours) {
      const p = almucantar.project(view, mark.direction);
      if (!p.valid) continue;
      ctx.beginPath();
      ctx.arc(p.point.x, p.point.y, 4, 0, 2 * Math.PI);
      ctx.fillStyle = "#ffc83d";
      ctx.fill();
      ctx.fillStyle = "white";
      uprightLabel(view, mark.direction, mark.label, 10);
    }
  }

  // The terrain is in front of the path.
  const profile = terrainProfile();
  strokeLines(
    almucantar.horizonLine(view),
    profile ? "rgba(255,255,255,0.35)" : "rgba(255,255,255,0.8)",
    profile ? 1 : 1.5,
  );
  if (profile && !(lineUp.active && lineUp.target === "ridge")) drawTerrain(view, profile);
  ctx.fillStyle = "white";
  for (const [az, label] of [
    [0, "N"],
    [90, "E"],
    [180, "S"],
    [270, "W"],
  ] as const) {
    uprightLabel(view, { azimuthDeg: az, altitudeDeg: 0 }, label, 14);
  }

  // The moon with its phase. The faint disc shows the dark part.
  if (moon) {
    const m = almucantar.project(view, moon.direction);
    if (m.valid) {
      drawMoon(view, moon, sun, m.point.x, m.point.y, 11);
      ctx.fillStyle = "white";
      uprightLabel(view, moon.direction, "moon", 16);
    }
  }

  const s = almucantar.project(view, sun);
  // During the alignment, the real sun is in the camera image.
  if (s.valid && !lineUp.active) {
    ctx.save();
    ctx.shadowColor = "rgba(255, 190, 60, 0.95)";
    ctx.shadowBlur = 26;
    ctx.beginPath();
    ctx.arc(s.point.x, s.point.y, 14, 0, 2 * Math.PI);
    ctx.fillStyle = "#fff4d2";
    ctx.fill();
    ctx.restore();
  }
  if (lineUp.active) return;

  // The mark, and the point of the path above or below it.
  const { cx, cy } = view.camera;
  ctx.strokeStyle = "white";
  if (crossing && crossing.sun.altitudeDeg >= 0 && !unsure) {
    const p = almucantar.project(view, crossing.sun);
    if (p.valid) {
      const length = Math.hypot(p.point.x - cx, p.point.y - cy);
      if (length > 32) {
        const [ux, uy] = [(p.point.x - cx) / length, (p.point.y - cy) / length];
        ctx.lineWidth = 1.8;
        ctx.setLineDash([1.5, 6]);
        ctx.beginPath();
        ctx.moveTo(cx + ux * 22, cy + uy * 22);
        ctx.lineTo(p.point.x - ux * 11, p.point.y - uy * 11);
        ctx.stroke();
        ctx.setLineDash([]);
      }
      ctx.lineWidth = 2.6;
      ctx.beginPath();
      ctx.arc(p.point.x, p.point.y, 9, 0, 2 * Math.PI);
      ctx.stroke();
    }
  }
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(cx, cy, 20, 0, 2 * Math.PI);
  ctx.stroke();
  ctx.fillStyle = "white";
  ctx.beginPath();
  ctx.arc(cx, cy, 2.6, 0, 2 * Math.PI);
  ctx.fill();
  ctx.shadowBlur = 0;
}

// --- The answer at the mark ---------------------------------------------------------------------

const answer = $("answer");
let answerKey = "";

function showAnswer(
  view: View,
  center: Horizontal,
  crossing: AzimuthCrossing | null,
  unsure: boolean,
  perDegree: number,
) {
  let title: string;
  let text: string;
  let small = false;
  if (Math.abs(center.altitudeDeg) > MAX_MARK_ALTITUDE_DEG) {
    [title, text, small] = ["Aim at the sky", "to see when the sun gets there", true];
  } else if (!crossing || crossing.sun.altitudeDeg < 0) {
    [title, text, small] = ["No sun here", "on this day", true];
  } else if (unsure) {
    const t = Math.round(crossing.unixUtc / 300) * 300;
    title = `about ${clock.hhmm(t)}`;
    const error = heading.sigmaDeg * perDegree;
    text = error <= 90 ? `${Math.round(error)} min either way` : "the compass is not lined up yet";
    small = true;
  } else {
    title = clock.hhmm(crossing.unixUtc);
    const profile = terrainProfile();
    const ground = profile ? almucantar.terrainAltitudeDeg(profile, crossing.sun.azimuthDeg) : NaN;
    const above = crossing.sun.altitudeDeg - center.altitudeDeg;
    text =
      crossing.sun.altitudeDeg < ground
        ? "sun behind the mountains"
        : Math.abs(above) < 0.5
          ? "sun at your mark"
          : above > 0
            ? "sun above your mark"
            : "sun below your mark";
  }
  const key = [title, text].join("|");
  if (key !== answerKey) {
    answerKey = key;
    answer.innerHTML = `<span><b class="${small ? "small" : ""}">${title}</b><span>${text}</span></span>${icon("chevron")}`;
    answer.setAttribute("aria-label", `${title}, ${text}. Show the whole year`);
    answer.classList.remove("hidden");
  }
  // The bubble is next to the point of the path, but always on the screen.
  const { cx, cy, width, height } = view.camera;
  const p =
    crossing && crossing.sun.altitudeDeg >= 0 ? almucantar.project(view, crossing.sun) : null;
  const at = p?.valid ? p.point : { x: cx, y: cy };
  const [bw, bh] = [answer.offsetWidth, answer.offsetHeight];
  const dock = $("dock").getBoundingClientRect();
  const beside = dock.width < width * 0.6;
  const bottom = beside ? height - bh - 12 : dock.top - bh - 10;
  let x = at.x + 18;
  let y = at.y - bh * 0.6;
  if (x + bw > width - 10) x = at.x - 18 - bw;
  if (x < 10) {
    // A narrow screen: above the point.
    x = Math.min(width - bw - 10, Math.max(10, at.x - bw / 2));
    y = at.y - bh - 18;
  }
  y = Math.min(bottom, Math.max(68, y));
  // It does not cover the mark.
  if (x < cx + 24 && x + bw > cx - 24 && y < cy + 24 && y + bh > cy - 24)
    y = at.y <= cy ? Math.max(68, cy - 30 - bh) : Math.min(bottom, cy + 30);
  answer.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
}

// --- The strips ---------------------------------------------------------------------------------

const DAY_STYLE = { past: "#ffc83d", future: "rgba(255, 200, 61, 0.36)" };

const dayStrip = new Strip(
  $<HTMLCanvasElement>("day-strip"),
  {
    label: "Time",
    min: 0,
    max: 1439,
    step: 1,
    bigStep: 60,
    text: () => clock.hhmm(clock.time),
    draw: (c, w, h, x, value) => {
      const d = computeDay();
      drawCurve(c, w, h, x, value, d.curve, d.ends, DAY_STYLE);
    },
    onInput: (value) => (clock.minuteOfDay = value),
  },
  clock.minute,
);

const yearStrip = setupYearStrip({
  almucantar,
  canvas: $<HTMLCanvasElement>("year-strip"),
  clock,
  observer: () => observer,
  color: "rgba(255, 200, 61, 0.5)",
});

function showYearStrip(open: boolean) {
  $("year-strip").classList.toggle("hidden", !open);
  $("pull").setAttribute("aria-expanded", String(open));
}
onDockPull($("dock"), showYearStrip);
onPull($("pull"), showYearStrip, () =>
  showYearStrip($("pull").getAttribute("aria-expanded") !== "true"),
);

// --- The frame ----------------------------------------------------------------------------------

let lastView: View | null = null;
let lastCenter: Horizontal | null = null;

function frame() {
  const dpr = window.devicePixelRatio || 1;
  const [width, height] = [canvas.clientWidth, canvas.clientHeight].map((v) => Math.round(v * dpr));
  if (canvas.width !== width || canvas.height !== height)
    [canvas.width, canvas.height] = [width, height];
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

  heading.predict(Date.now() / 1000);
  const d = computeDay();
  const time = clock.time;
  const sun = almucantar.sunPosition(time, observer);
  const perDegree = minutesPerDegree(almucantar, observer, time);
  compass.update(sun.altitudeDeg > 0 ? perDegree : null);
  const unsure = compass.unsure;
  const view = currentView();
  lastView = view;
  const center = almucantar.unproject(view, { x: view.camera.cx, y: view.camera.cy });
  lastCenter = center;
  const crossing =
    Math.abs(center.altitudeDeg) <= MAX_MARK_ALTITUDE_DEG
      ? highest(almucantar.findAzimuthTimes(observer, center.azimuthDeg, d.start, d.end))
      : null;
  const fraction = almucantar.moonIlluminatedFraction(time);
  const moon: MoonAt | null =
    fraction >= 0.02 ? { direction: almucantar.moonPosition(time, observer), fraction } : null;
  draw(view, d, sun, moon, crossing, unsure);
  lineUp.frame(view);

  if (!lineUp.active) {
    showAnswer(view, center, crossing, unsure, perDegree);
    setText("time", clock.hhmm(time));
    setText("date", clock.date(time));
    $("now").classList.toggle("hidden", clock.isNow);
    const minute = clock.minute;
    dayStrip.render(minute, d.key);
    yearStrip.render();
    // On a low screen, the dock is on the side away from the sun.
    const s = almucantar.project(view, sun);
    if (s.valid && Math.abs(s.point.x - view.camera.cx) > 60)
      $("dock").classList.toggle("right", s.point.x < view.camera.cx);
  }
  if (placeSheet.sheet.open) showPlaceSheet(d);
  requestAnimationFrame(frame);
}

/** In the tropics, the sun can cross a direction more than one time on a day. */
function highest(crossings: AzimuthCrossing[]): AzimuthCrossing | null {
  return crossings.reduce<AzimuthCrossing | null>(
    (best, c) => (best && best.sun.altitudeDeg >= c.sun.altitudeDeg ? best : c),
    null,
  );
}

// --- The answer for the whole year --------------------------------------------------------------

const yearSheet = setupSheet($("year-sheet"));

function openYear() {
  const center = lastCenter;
  if (!center || Math.abs(center.altitudeDeg) > MAX_MARK_ALTITUDE_DEG) return;
  const { year } = wallTime(clock.zone, clock.time * 1000);
  const noon = (day: number) => fromWallTime(clock.zone, year, 1, 1 + day, 12) / 1000;
  const crossingOn = (day: number) => {
    const start = fromWallTime(clock.zone, year, 1, 1 + day) / 1000;
    return highest(almucantar.findAzimuthTimes(observer, center.azimuthDeg, start, start + 86400));
  };
  const altitudeOn = (day: number) => {
    const c = crossingOn(day);
    return c && c.sun.altitudeDeg >= 0 ? c.sun.altitudeDeg : null;
  };
  const curve = yearCurve(altitudeOn);
  const mark = center.altitudeDeg;
  const seasons = seasonsAbove(curve, Math.max(0, mark), altitudeOn);
  yearSheet.show();

  const where = compassWord(center.azimuthDeg, true);
  $("year-where").textContent =
    `Looking ${where}, ${Math.round(mark)}°${mark >= 0 ? " up" : ""}` +
    (compass.unsure ? ". Line up the compass for exact dates." : "");
  const name = (day: number) =>
    clock.date(noon(day), { weekday: undefined, month: "long", day: "numeric" });
  const text = yearText(seasons, name);
  $("year-text").textContent = text;

  // One button for each date when a season starts or ends, the next one first.
  const days = isWholeYear(seasons) ? [] : seasons.flatMap((s) => [s.first, s.last]);
  const times = days.flatMap((day) => crossingOn(day)?.unixUtc ?? []);
  $("year-days").replaceChildren(
    ...nextDates(times, clock.startOfDay(0)).map((time, i) => {
      const button = document.createElement("button");
      button.className = i ? "wide" : "wide primary";
      const date = clock.date(time, { weekday: undefined, month: "long", day: "numeric" });
      button.textContent = `Show ${date}, ${clock.hhmm(time)}`;
      button.addEventListener("click", () => {
        clock.select(time);
        showYearStrip(true);
        yearSheet.hide();
      });
      return button;
    }),
  );

  const canvas = $<HTMLCanvasElement>("year-curve");
  canvas.setAttribute("aria-label", text);
  const [w, h] = [canvas.clientWidth, canvas.clientHeight];
  const dpr = window.devicePixelRatio || 1;
  [canvas.width, canvas.height] = [Math.round(w * dpr), Math.round(h * dpr)];
  const c = canvas.getContext("2d")!;
  c.setTransform(dpr, 0, 0, dpr, 0, 0);
  const base = h - 24;
  const top = Math.max(mark, ...curve.map((p) => p.altitudeDeg ?? 0), 10) * 1.12;
  const x = (day: number) => (day / 364) * w;
  const y = (altitude: number) => base - (Math.max(0, altitude) / top) * (base - 8);
  const shape = new Path2D();
  shape.moveTo(0, base);
  for (const p of curve) shape.lineTo(x(p.day), y(p.altitudeDeg ?? 0));
  shape.lineTo(x(364), y(curve[0].altitudeDeg ?? 0));
  shape.lineTo(w, base);
  shape.closePath();
  c.fillStyle = "rgba(255, 200, 61, 0.26)";
  c.fill(shape);
  c.save();
  c.beginPath();
  c.rect(0, 0, w, y(mark));
  c.clip();
  c.fillStyle = "#e6b53a";
  c.fill(shape);
  c.restore();
  c.fillStyle = "rgba(255, 255, 255, 0.35)";
  c.fillRect(0, base, w, 1.2);
  if (mark >= 0) {
    c.strokeStyle = "white";
    c.lineWidth = 1.8;
    c.setLineDash([2, 5]);
    c.beginPath();
    c.moveTo(0, y(mark));
    c.lineTo(w, y(mark));
    c.stroke();
    c.setLineDash([]);
  }
  for (const day of days) {
    c.fillStyle = "white";
    c.beginPath();
    c.arc(x(day), y(mark), 6.5, 0, 2 * Math.PI);
    c.fill();
    c.font = "600 13px system-ui";
    const label = clock.date(noon(day), { weekday: undefined });
    const half = c.measureText(label).width / 2;
    const left = seasons.some((s) => s.first === day);
    const lx = Math.min(w - half, Math.max(half, x(day) + (left ? -half - 8 : half + 8)));
    c.textAlign = "center";
    c.fillText(label, lx, y(mark) - 11);
  }
  drawLabels(
    c,
    w,
    h - 5,
    [0, 2, 4, 6, 8, 10].map((m) => ({
      x: x(m * 30.4 + 15),
      text: clock.date(Date.UTC(year, m, 15, 12) / 1000, {
        weekday: undefined,
        day: undefined,
      }),
    })),
  );
}

answer.addEventListener("click", openYear);

// --- The place, the sensors, and the camera -----------------------------------------------------

/** Changes the place: the day, the terrain, and the declination follow. */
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
  fovKey: "sonnseite-fov",
});

function showPlaceSheet(d: Day) {
  setText("sheet-place", placeLabel(place));
  setText("sheet-source", placeSource(place));
  setText("sheet-day", [d.summary, d.terrainSummary].filter(Boolean).join(". "));
  setText("terrain-status", terrainStatus());
}

setupSwitch("terrain-on", TERRAIN_SETTING, terrainOn, (on) => {
  terrainOn = on;
  if (!on) terrain.stop();
  else if (hasPlace) terrain.update(observer);
});
setupSwitch("guides-on", GUIDES_SETTING, guidesOn, (on) => (guidesOn = on));

// --- Line up ------------------------------------------------------------------------------------

const lineUp = setupLineUp({
  almucantar,
  heading,
  camera,
  video: $<HTMLVideoElement>("camera"),
  baseMapUrl,
  observer: () => observer,
  hasPlace: () => hasPlace,
  // Sonnseite has no star data, so at night it offers the planets.
  bright: (t) =>
    PLANETS.map((p) => ({
      name: p.name,
      mag: almucantar.planetMagnitude(p.planet, t),
      direction: almucantar.planetPosition(p.planet, t, observer),
    })),
  terrain: terrainProfile,
  placeErrorM: () => placeErrorM(place),
  word: "path",
  openPlace: () => {
    showMessage("First choose your place. The sun takes a different path in every place.");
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
  minutesPerDegree: () => {
    const now = Date.now() / 1000;
    return almucantar.sunPosition(now, observer).altitudeDeg > 0
      ? minutesPerDegree(almucantar, observer, now)
      : null;
  },
});
const compass = setupCompassButton(sensors, heading, {
  lineUp: () => void lineUp.open(),
  start: () => void startSensors(),
});

/** The old alignment: one tap on the sun in the camera image. */
function alignWithSun(view: View, x: number, y: number) {
  tapping = false;
  const sun = almucantar.sunPosition(Date.now() / 1000, observer);
  const tapped = almucantar.unproject(view, { x, y });
  if (Math.abs(tapped.altitudeDeg - sun.altitudeDeg) > 5) {
    showMessage("That is too high or too low for the sun.");
    return;
  }
  try {
    const measurement = almucantar.headingFromDirection(view, { x, y }, sun.azimuthDeg, 0.5);
    const before = heading.sigmaDeg;
    const turned = heading.apply(measurement, Date.now() / 1000);
    heading.keep();
    const minutes = minutesPerDegree(almucantar, observer, Date.now() / 1000);
    showMessage(`Lined up. ${offText(turned, "path", minutes, before)}.`);
  } catch (e) {
    // The core rejects a direction that gives no heading (for example near the zenith).
    if (!(e instanceof RangeError)) throw e;
    showMessage(`Not lined up: ${e.message}.`);
  }
}

async function startTapAlignment() {
  if (almucantar.sunPosition(Date.now() / 1000, observer).altitudeDeg <= 0)
    return showMessage("The sun is below the horizon.");
  if (!sensors.active) return showMessage("This needs the motion sensors of a phone.");
  if (!(await camera.start())) return showMessage("The camera is not available.");
  clock.setNow();
  tapping = true;
  showMessage("Tap the sun in the camera image. Look at the screen, not at the sun.");
}

// --- Look around --------------------------------------------------------------------------------

function look(azimuth: number, pitch: number) {
  dragAzimuth = (dragAzimuth + azimuth + 360) % 360;
  dragPitch = Math.max(-80, Math.min(80, dragPitch + pitch));
}
let dragging: { x: number; y: number } | null = null;
canvas.addEventListener("pointerdown", (e) => {
  if (tapping && lastView) return alignWithSun(lastView, e.clientX, e.clientY);
  dragging = { x: e.clientX, y: e.clientY };
});
for (const type of ["pointerup", "pointercancel"])
  window.addEventListener(type, () => (dragging = null));
window.addEventListener("pointermove", (e) => {
  if (!dragging || sensors.active) return;
  look(-(e.clientX - dragging.x) * 0.15, (e.clientY - dragging.y) * 0.15);
  dragging = { x: e.clientX, y: e.clientY };
});
canvas.addEventListener("keydown", (e) => {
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
