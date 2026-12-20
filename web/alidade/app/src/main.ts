// The Alidade PWA, the photo planner (PLAN.md 14.1). The plan is one sentence: the subject, what it
// is behind, and from where. The dates follow it at once, and every way ends in the shot: the
// first-person photo from the spot, with the terrain, the landmark, and the subject.
//
// The core (@almucantar/core, WebAssembly) calculates; this module is the screens.

import { Body, load } from "@almucantar/core";
import type { AlignmentLine, LinePoint, Observer, Site } from "@almucantar/core";
import { compassWord, fistsUp } from "@almucantar/web-shared/angles";
import {
  decodeBaseMap,
  nearestPlace,
  searchPlaces,
  timeZoneAt,
} from "@almucantar/web-shared/basemap";
import type { BaseMap, MapView } from "@almucantar/web-shared/basemap";
import { roundRect } from "@almucantar/web-shared/canvas";
import { COMPASS_HTML } from "@almucantar/web-shared/compassButton";
import {
  firstStartHtml,
  locate,
  locationAllowed,
  setupFirstStart,
} from "@almucantar/web-shared/firstStart";
import { escapeHtml } from "@almucantar/web-shared/html";
import { icon } from "@almucantar/web-shared/icons";
import { LINE_UP_HTML } from "@almucantar/web-shared/lineUp";
import { showMessage } from "@almucantar/web-shared/message";
import { milkyWayDust } from "@almucantar/web-shared/milkyway";
import { discCoverage, drawPhoto, lensSpanDeg } from "@almucantar/web-shared/photo";
import type { PhotoFrame, PhotoTrack } from "@almucantar/web-shared/photo";
import { probablePlace } from "@almucantar/web-shared/place";
import { PRIVACY_ROW } from "@almucantar/web-shared/placeSheet";
import { setupSheet } from "@almucantar/web-shared/sheet";
import { decodeStars, limitingMagnitude } from "@almucantar/web-shared/stars";
import type { Stars, StarsJson } from "@almucantar/web-shared/stars";
import { Strip, drawLabels } from "@almucantar/web-shared/strip";
import { distanceM } from "@almucantar/web-shared/terrain";
import { browserTimeZone, fromWallTime, wallTime } from "@almucantar/web-shared/zone";
import baseMapUrl from "../../../../assets/basemap/basemap.json?url";
import starsUrl from "../../../../assets/stars/stars.json?url";
import zoneTab from "../../../../assets/tzdata/zone.tab?raw";
import { computeHorizon, profileAltitude } from "./horizon";
import type { Horizon } from "./horizon";
import { Kept } from "./kept";
import type { KeptPlace } from "./kept";
import { LightStrip } from "./lightStrip";
import { setupLive } from "./live";
import { MapCanvas, destination } from "./mapview";
import {
  ECLIPSE_NAMES,
  datesFor,
  fullHours,
  light,
  localEclipse,
  lunarUmbra,
  momentsFor,
  noMatchReason,
  peakTargets,
  separationDeg,
  shotsFromPlace,
  skyFromPlace,
  subjectOf,
  upcomingEclipses,
} from "./search";
import type { Eclipse, Shot, SubjectId, Target } from "./search";
import { sentence, settle } from "./sentence";
import type { Plan, Wanted, WordId } from "./sentence";
import { isAtSpot, lightWord, mapLinks, moonWord, shotLines, titleOf } from "./words";
import { groundAt, gridsAround, metersPerPixel, summitNear } from "./tiles";

const almucantar = await load();

// --- The page -----------------------------------------------------------------------------------

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const round = (id: string, label: string, name: Parameters<typeof icon>[0]) =>
  `<button id="${id}" class="round" aria-label="${label}">${icon(name)}</button>`;
const sheetHtml = (id: string, label: string) => `
<section id="${id}" class="sheet hidden" role="dialog" aria-label="${label}" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <div id="${id}-body"></div>
</section>`;

$("ui").innerHTML = `
<section id="map-screen" class="hidden" aria-label="The map">
  <canvas id="map" role="img" aria-label="The map of the terrain"></canvas>
  <div class="top-bar">${round("map-back", "Back", "back")}
    <input id="search" class="field" type="search" placeholder="Search a place" autocomplete="off" aria-label="Search a place" /></div>
  <div id="results" class="list glass hidden"></div>
  <div id="map-card" class="glass"></div>
</section>
<section id="shot-screen" class="hidden" aria-label="The shot">
  <canvas id="photo" tabindex="0" role="application" aria-label="The photo from the spot. The arrow keys look around."></canvas>
  <div class="top-bar">${round("shot-back", "Back", "back")}${round("more", "More", "more")}</div>
  <div id="photo-status"></div>
  <div id="shot-panel">
    <div id="shot-title"><h1 id="shot-name"></h1><span id="shot-text" class="soft"></span></div>
    <div class="glass">
      <canvas id="lens-dial" class="strip"></canvas>
      <div class="time-line"><b id="shot-time"></b><span id="shot-light" class="soft"></span></div>
      <canvas id="light-strip" class="strip"></canvas>
      <button id="shot-main" class="wide primary"></button>
    </div>
  </div>
</section>
<section id="live-screen" class="hidden" aria-label="The live view">
  <video id="camera" playsinline muted></video>
  <canvas id="sky" tabindex="0" role="application" aria-label="The sky with the plan. The arrow keys look around."></canvas>
  <div class="top-bar frame">${round("live-back", "Back", "back")}${COMPASS_HTML}</div>
  <div id="countdown" class="glass frame"><b id="count-value"></b><span id="count-text"></span></div>
  <div id="dock" class="glass">
    <div class="dock-head">
      <div class="grow"><span id="live-time" class="time"></span><span id="live-date" class="soft"></span></div>
      <button id="live-now" class="now hidden">Now</button>
      <button id="camera-button" class="round" aria-label="Camera" aria-pressed="false">${icon("camera")}</button>
    </div>
    <canvas id="live-strip" class="strip"></canvas>
  </div>
  ${LINE_UP_HTML}
</section>
${firstStartHtml("Alidade shows what rises over the mountains of your place, and when.")}
<div id="scrim" class="hidden"></div>
${sheetHtml("word-sheet", "Change the plan")}
${sheetHtml("kept-sheet", "Kept shots and places")}
${sheetHtml("details-sheet", "The shot")}
<div id="message" class="glass hidden" role="status"></div>`;

const page = $("page");
const mapCard = $("map-card");
const wordSheet = setupSheet($("word-sheet"));
const keptSheet = setupSheet($("kept-sheet"));
const detailsSheet = setupSheet($("details-sheet"));

// --- State --------------------------------------------------------------------------------------

/** A place that the user tapped, with the height of the ground once it is known. */
interface Point {
  latitudeDeg: number;
  longitudeDeg: number;
  name: string;
  groundM: number | null;
}

interface Saved {
  subject: Wanted;
  behind: Plan["behind"];
  from: Plan["from"];
  landmark: Point | null;
  extraM: number;
  spot: Point | null;
  view: MapView;
  /** The days over the horizon: the first day (yyyy-mm-dd), or null for now. */
  fromDay: string | null;
  days: number;
  focalMm: number | null;
}

const STATE_KEY = "alidade-state-v2";
const EYE_HEIGHT_M = 1.6;
const LINE_DISTANCE_M = 30_000;
const GRID_ZOOM = 11;
const FOV_KEY = "alidade-fov";
/** The name of a spot that follows the phone. The page shows it only while the app can look. */
const HERE = "where I am";

/**
 * The ground before a landmark that is the landmark itself, for lineOfSight(): the DEM smooths a
 * summit, so its flanks just below the top can hide the top. 8 % of the distance, 300 m to 1.5 km.
 */
const targetMargin = (distanceM: number) => ({
  targetMarginM: Math.min(1500, Math.max(300, 0.08 * distanceM)),
});

function loadState(): Saved {
  const fallback: Saved = {
    subject: "moon",
    behind: "horizon",
    from: "spot",
    landmark: null,
    extraM: 0,
    spot: null,
    // Without a saved map: the main city of the time zone or of the country of the device.
    view: (() => {
      const { observer } = probablePlace(zoneTab);
      return { lon: observer.longitudeDeg, lat: observer.latitudeDeg, zoom: 9 };
    })(),
    fromDay: null,
    days: 14,
    focalMm: null,
  };
  try {
    const saved = JSON.parse(localStorage.getItem(STATE_KEY) ?? "null") as Saved | null;
    if (saved && Number.isFinite(saved.view?.zoom)) {
      // A state of the version before has a landmark, but no "behind".
      if (saved.landmark) fallback.behind = "landmark";
      return { ...fallback, ...saved };
    }
  } catch {
    // A damaged entry: start again.
  }
  return fallback;
}

const state = loadState();
const save = () => localStorage.setItem(STATE_KEY, JSON.stringify(state));
const observerOf = (p: Point | Observer): Observer => ({
  latitudeDeg: p.latitudeDeg,
  longitudeDeg: p.longitudeDeg,
});
const siteOf = (p: Point, aboveM: number): Site | null =>
  p.groundM === null ? null : { ...observerOf(p), elevationM: p.groundM + aboveM };

const kept = new Kept(localStorage, (peakUtc, shot) => {
  const event = upcomingEclipses(almucantar, peakUtc - 86_400).find(
    (e) => Math.abs(e.peakUtc - peakUtc) < 3600,
  );
  const local = event && localEclipse(almucantar, event, shot.spot);
  return event && local ? { event, local } : null;
});

/** The location of the phone, if the user gave it since the start. */
let here: (Observer & { accuracyM: number }) | null = null;
/** False if the last look for the location failed, so `here` can be an old place. */
let looked = false;
const isNear = (at: Observer) => here !== null && isAtSpot(distanceM(here, at), here.accuracyM);

let baseMap: BaseMap | null = null;
/** The time zone of a place: all dates and times of a shot use the zone of its spot. */
const zoneAt = (at: Observer | null) =>
  at && baseMap ? timeZoneAt(baseMap.places, at, browserTimeZone()) : browserTimeZone();
const nameNear = (at: Observer) => {
  const near = baseMap && nearestPlace(baseMap.places, at);
  return near ? `near ${near.name}` : "";
};
/** True if the spot follows the phone, and the phone is there now. */
const isHere = () => looked && state.spot?.name === HERE && isNear(state.spot);
/** The name of the spot. An old location has the name of its town, not "where I am". */
const spotName = () =>
  !state.spot
    ? ""
    : state.spot.name !== HERE || isHere()
      ? state.spot.name
      : nameNear(state.spot) || "your last place";
const landmarkName = () => {
  const name = state.landmark?.name;
  return !name ? "the landmark" : name.startsWith("near ") ? `the landmark ${name}` : name;
};

// --- Formatting ---------------------------------------------------------------------------------

/** The formats by zone and parts: a new Intl.DateTimeFormat is slow, and a draw needs many. */
const formats = new Map<string, Intl.DateTimeFormat>();

function formatTime(unix: number, zone: string, parts: "date" | "time" | "both" = "both") {
  const key = `${zone} ${parts}`;
  let f = formats.get(key);
  if (!f) {
    f = new Intl.DateTimeFormat(undefined, {
      timeZone: zone,
      weekday: parts === "time" ? undefined : "short",
      day: parts === "time" ? undefined : "numeric",
      month: parts === "time" ? undefined : "short",
      hour: parts === "date" ? undefined : "numeric",
      minute: parts === "date" ? undefined : "numeric",
    });
    formats.set(key, f);
  }
  return f.format(new Date(unix * 1000));
}

const km = (m: number) => `${(m / 1000).toFixed(m < 10_000 ? 2 : 1)} km`;
const deg = (d: number, digits = 1) => `${d.toFixed(digits)}°`;
const meters = (m: number) => `${Math.round(m).toLocaleString()} m`;
const capital = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const escape = escapeHtml;
const isoDay = (zone: string) => {
  const w = wallTime(zone, Date.now());
  return `${w.year}-${String(w.month).padStart(2, "0")}-${String(w.day).padStart(2, "0")}`;
};

/** A small picture of a subject, like the label on a box of film. */
function art(id: SubjectId | "eclipse"): string {
  switch (id) {
    case "eclipse":
      return `<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="15" fill="#f0f2ff" opacity="0.25"/><circle cx="20" cy="20" r="10" fill="#fffaf0"/><circle cx="22.5" cy="19" r="10" fill="#1d1426"/></svg>`;
    case "moon":
      return `<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="11" fill="#fff3d6"/><circle cx="16" cy="17" r="2.5" fill="#e9dcc0"/><circle cx="23" cy="23" r="3" fill="#e9dcc0"/></svg>`;
    case "milkyway":
      return `<svg viewBox="0 0 40 40"><path d="M4 30 C14 22 26 18 36 8" stroke="#e7dcf2" stroke-width="7" stroke-linecap="round" opacity="0.45" fill="none"/><g fill="#fff3d6"><circle cx="10" cy="26" r="1.2"/><circle cx="18" cy="20" r="1.6"/><circle cx="25" cy="16" r="1"/><circle cx="31" cy="11" r="1.3"/><circle cx="14" cy="14" r="0.9"/><circle cx="28" cy="25" r="0.9"/></g></svg>`;
    case "sun": {
      const rays = [0, 45, 90, 135, 180, 225, 270, 315]
        .map((a) => {
          const r = (a * Math.PI) / 180;
          return `<line x1="${20 + 12 * Math.cos(r)}" y1="${20 + 12 * Math.sin(r)}" x2="${20 + 16 * Math.cos(r)}" y2="${20 + 16 * Math.sin(r)}"/>`;
        })
        .join("");
      return `<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="8" fill="#ffd9a0"/><g stroke="#ffd9a0" stroke-width="2" stroke-linecap="round">${rays}</g></svg>`;
    }
    case "saturn":
      return `<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="7" fill="#f6dcb0"/><ellipse cx="20" cy="20" rx="15" ry="4.5" stroke="#f6dcb0" stroke-width="1.6" fill="none" transform="rotate(-18 20 20)"/></svg>`;
    default: {
      // A planet: a bright point with a soft glow, in its color.
      const color = { venus: "#fffcec", jupiter: "#fff0d6", mars: "#ffaa78" }[id] ?? "#fff3d6";
      return `<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="12" fill="${color}" opacity="0.18"/><circle cx="20" cy="20" r="6" fill="${color}"/></svg>`;
    }
  }
}

// --- The screens and the history ----------------------------------------------------------------

const map = new MapCanvas($<HTMLCanvasElement>("map"), state.view);
map.onView = (view) => {
  state.view = { ...view };
  save();
};

type Screen =
  | { kind: "home" }
  | { kind: "landmark" }
  | { kind: "spot" }
  | { kind: "spots"; moment: number }
  | { kind: "eclipse"; event: Eclipse }
  | { kind: "shot"; shot: Shot }
  | { kind: "shot-map"; shot: Shot }
  | { kind: "live"; shot: Shot };

let stack: Screen[] = [];

function go(screen: Screen) {
  for (const sheet of [wordSheet, keptSheet, detailsSheet]) sheet.hide();
  stack.push(screen);
  history.pushState(stack.length, "");
  render();
}

// The state of a history entry is the length of the stack at that screen. Back goes to that
// length. Forward cannot restore a screen, so it keeps the current screen.
window.addEventListener("popstate", (e) => {
  const length = typeof e.state === "number" ? e.state : 1;
  if (length < stack.length) stack.length = Math.max(1, length);
  for (const sheet of [wordSheet, keptSheet, detailsSheet]) sheet.hide();
  render();
});
for (const id of ["map-back", "shot-back", "live-back"])
  $(id).addEventListener("click", () => history.back());
window.addEventListener("keydown", (e) => {
  const sheet = wordSheet.open || keptSheet.open || detailsSheet.open;
  if (e.key === "Escape" && !e.defaultPrevented && !sheet && stack.length > 1) {
    // The alignment has its own Escape.
    if (!document.body.classList.contains("lining-up")) history.back();
  }
});

let renderGeneration = 0;

function render() {
  const screen = stack[stack.length - 1];
  renderGeneration++;
  const onMap = ["landmark", "spot", "spots", "shot-map", "eclipse"].includes(screen.kind);
  $("map-screen").classList.toggle("hidden", !onMap);
  page.classList.toggle("hidden", screen.kind !== "home");
  $("shot-screen").classList.toggle("hidden", screen.kind !== "shot");
  $("live-screen").classList.toggle("hidden", screen.kind !== "live");
  if (screen.kind !== "live") live.hide();
  // Back from the map without a spot asks again.
  if (asksForPlace()) firstStart.show();
  else firstStart.hide();
  switch (screen.kind) {
    case "home":
      return home();
    case "landmark":
      return landmarkScreen();
    case "spot":
      return spotScreen();
    case "spots":
      return guard(spotsScreen(screen.moment));
    case "shot":
      return guard(shotScreen(screen.shot));
    case "shot-map":
      return shotMapScreen(screen.shot);
    case "eclipse":
      return guard(eclipseScreen(screen.event));
    case "live":
      return guard(liveScreen(screen.shot));
  }
}

/** An async screen that fails shows the error, not the progress forever. */
function guard(screen: Promise<void>) {
  const generation = renderGeneration;
  screen.catch((error: unknown) => {
    console.error(error);
    if (generation !== renderGeneration) return;
    const text = `Something went wrong: ${error instanceof Error ? error.message : String(error)}`;
    const status = document.getElementById("status");
    if (status && stack.length === 1) status.textContent = text;
    else showMessage(text);
    $("photo-status").replaceChildren();
  });
}

function on(selector: string, handler: (el: HTMLElement) => void, root: ParentNode = document) {
  for (const el of root.querySelectorAll<HTMLElement>(selector)) {
    el.addEventListener("click", () => handler(el));
  }
}

const developing = (text: string) => `<p class="developing" role="status"><span></span>${text}</p>`;

/** Waits until the browser shows the last change, before a long search blocks the page. */
const nextFrame = () =>
  new Promise<void>((resolve) => requestAnimationFrame(() => setTimeout(resolve, 0)));

// --- The sentence -------------------------------------------------------------------------------

const daysText = () => {
  const n = `${state.days} ${state.days === 1 ? "day" : "days"}`;
  if (!state.fromDay) return `the next ${n}`;
  const [y, m, d] = state.fromDay.split("-").map(Number);
  const first = formatTime(Date.UTC(y, m - 1, d, 12) / 1000, "UTC", "date");
  return `${n} from ${first}`;
};

const plan = (): Plan => ({
  subject: state.subject,
  behind: state.behind,
  from: state.from,
  landmark: state.landmark ? landmarkName() : "",
  spot: spotName() || "your spot",
  days: daysText(),
});

/** Changes the plan. The app asks for a landmark or a spot that is missing. */
function change(word: WordId, next: Partial<Pick<Saved, "subject" | "behind" | "from">>) {
  Object.assign(state, settle({ ...plan(), ...next }, word));
  save();
  wordSheet.hide();
  if (state.behind === "landmark" && !state.landmark) return go({ kind: "landmark" });
  if (state.from === "spot" && !state.spot) return go({ kind: "spot" });
  render();
}

function home() {
  // The spot follows the phone.
  if (looked && here && state.spot?.name === HERE && !isNear(state.spot)) {
    state.spot = { ...observerOf(here), name: HERE, groundM: null };
    save();
  }
  const old = state.from === "spot" && state.spot?.name === HERE && !isHere();
  const parts = sentence(plan())
    .map((p) =>
      typeof p === "string"
        ? escape(p)
        : `<button class="word" data-word="${p.word}" aria-haspopup="dialog">${escape(p.text)}</button>`,
    )
    .join("");
  page.innerHTML = `
    <div class="home-head">${round("kept", "Kept shots and places", "bookmark")}</div>
    <h1 class="sentence">${parts}.</h1>
    ${old ? '<p class="note">This is your last location. <button class="small" id="look-again">Use my location</button></p>' : ""}
    <div id="status" class="note"></div>
    <div id="answer"></div>`;
  on("#kept", openKept);
  on("#look-again", () => void useLocation());
  on("[data-word]", (el) => openWord(el.dataset.word as WordId));
  // The first start asks for the place.
  if (!state.spot && state.from === "spot") return;
  if (state.subject === "eclipse") return eclipses();
  if (state.behind === "horizon") return guard(overHorizon());
  if (!state.landmark) {
    $("status").innerHTML = `<button class="wide" id="pick">Choose the landmark</button>`;
    return on("#pick", () => go({ kind: "landmark" }));
  }
  if (state.from === "anywhere") return moments();
  guard(dates());
}

// --- The choices of a word ----------------------------------------------------------------------

const row = (data: string, name: Parameters<typeof icon>[0] | null, text: string, active = false) =>
  `<button class="row" ${data} aria-pressed="${active}">${name ? icon(name) : ""}<span>${text}</span>${icon(active ? "check" : "chevron")}</button>`;

function openWord(word: WordId) {
  const body = $("word-sheet-body");
  const places = (kind: string) =>
    kept.places
      .map((p, i) => row(`data-${kind}="${i}"`, "bookmark", escape(capital(p.name))))
      .join("");
  if (word === "subject") {
    const boxes: [Wanted, string][] = [
      ["moon", "Moon"],
      ["sun", "Sun"],
      ["milkyway", "Milky Way"],
      ["eclipse", "Eclipse"],
      ["venus", "Venus"],
      ["jupiter", "Jupiter"],
      ["saturn", "Saturn"],
      ["mars", "Mars"],
    ];
    body.innerHTML = `<h2>What do you want to catch?</h2>
      <div class="subjects">${boxes
        .map(
          ([id, name]) =>
            `<button data-id="${id}" aria-pressed="${id === state.subject}">${art(id as SubjectId)}${name}</button>`,
        )
        .join("")}</div>
      ${row('data-id="all"', "more", "Everything in the sky", state.subject === "all")}`;
    on("[data-id]", (el) => change("subject", { subject: el.dataset.id as Wanted }), body);
  } else if (word === "behind") {
    const active = state.behind === "landmark";
    body.innerHTML = `<h2>Behind what?</h2>
      ${row('data-go="map"', "map", state.landmark ? `${escape(capital(landmarkName()))}<small class="soft">Change it on the map</small>` : "A summit, a tower, a church", active)}
      ${state.landmark && !active ? row('data-go="landmark"', "check", "Use this landmark again") : ""}
      ${row('data-go="horizon"', "navigate", "Over the horizon, and behind its peaks", !active)}
      ${places("place")}`;
    on('[data-go="map"]', () => go({ kind: "landmark" }), body);
    on('[data-go="landmark"]', () => change("behind", { behind: "landmark" }), body);
    on('[data-go="horizon"]', () => change("behind", { behind: "horizon" }), body);
    on(
      "[data-place]",
      (el) => {
        state.landmark = { ...kept.places[Number(el.dataset.place)] };
        change("behind", { behind: "landmark" });
      },
      body,
    );
  } else if (word === "from") {
    const spot = state.from === "spot" && state.spot;
    const other = spot && !isHere() ? escape(capital(spotName() || "your spot")) : "";
    body.innerHTML = `<h2>From where?</h2>
      ${row('data-go="here"', "pin", "Where I am", !!spot && !other)}
      ${row('data-go="map"', "map", other ? `${other}<small class="soft">Change it on the map</small>` : "Choose on the map", !!other)}
      ${state.subject === "eclipse" ? "" : row('data-go="anywhere"', "search", 'Wherever it works<small class="soft">The map shows the line of the spots</small>', state.from === "anywhere")}
      ${places("place")}`;
    on('[data-go="here"]', () => void useLocation(), body);
    on('[data-go="map"]', () => go({ kind: "spot" }), body);
    on('[data-go="anywhere"]', () => change("from", { from: "anywhere" }), body);
    on("[data-place]", (el) => setSpot({ ...kept.places[Number(el.dataset.place)] }), body);
  } else {
    const zone = zoneAt(state.spot && observerOf(state.spot));
    const today = isoDay(zone);
    body.innerHTML = `<h2>When are you there?</h2>
      ${row('data-go="now"', null, "From now, the next 14 days", !state.fromDay && state.days === 14)}
      <h3>Or on these days</h3>
      <div class="custom">
        <input id="from" class="field" type="date" aria-label="The first day" value="${escape(state.fromDay ?? today)}" />
        <select id="days" class="field" aria-label="The number of days">${[1, 2, 3, 7, 14, 30]
          .map(
            (d) =>
              `<option value="${d}" ${d === state.days ? "selected" : ""}>${d} ${d === 1 ? "night" : "days"}</option>`,
          )
          .join("")}</select>
        <button class="wide primary" data-go="later">Show these days</button>
      </div>`;
    on(
      "[data-go]",
      (el) => {
        const now = el.dataset.go === "now";
        state.fromDay = now ? null : $<HTMLInputElement>("from").value || today;
        state.days = now ? 14 : Number($<HTMLSelectElement>("days").value);
        change("days", {});
      },
      body,
    );
  }
  wordSheet.show();
}

/** A new spot from a choice, with its height. */
function setSpot(p: Point) {
  state.spot = p;
  if (p.groundM === null) void fillGround(p);
  change("from", { from: "spot" });
}

async function fillGround(p: Point) {
  p.groundM = await groundAt(observerOf(p));
  if (p.groundM === null) noHeight.add(p);
  save();
}

async function readLocation(): Promise<boolean> {
  const position = await locate();
  if (!position) return false;
  const { latitude, longitude, accuracy } = position.coords;
  here = { latitudeDeg: latitude, longitudeDeg: longitude, accuracyM: accuracy };
  looked = true;
  return true;
}

/** Looks where the phone is now, without a question: at the start, and when the app comes back. */
async function followPhone() {
  const before = spotName();
  if (!((await locationAllowed()) && (await readLocation()))) looked = false;
  mainButton();
  const moved = looked && state.spot?.name === HERE && !isHere();
  if (stack.length === 1 && (moved || spotName() !== before)) render();
}

async function useLocation() {
  if (!(await readLocation()) || !here) {
    showMessage("No location. Choose your spot on the map.");
    if (!state.spot) go({ kind: "spot" });
    return;
  }
  firstStart.hide();
  setSpot({ ...observerOf(here), name: HERE, groundM: null });
}

const firstStart = setupFirstStart({
  location: () => void useLocation(),
  choose: () => go({ kind: "spot" }),
});
/** The first start asks for the place. A map covers the screen, so then the question is away. */
const asksForPlace = () => !state.spot && state.from === "spot" && stack.length === 1;

// --- The shots of the plan ----------------------------------------------------------------------

/** The answers of the last plans, so the way back from a shot needs no new search. */
const answers = new Map<string, unknown>();

async function answerOf<T>(key: string, search: () => T): Promise<T> {
  // A search from now is good for this hour.
  const full = `${key}:${Math.floor(Date.now() / 3.6e6)}`;
  if (!answers.has(full)) {
    $("status").innerHTML = developing("Searching the sky…");
    await nextFrame();
    if (answers.size > 12) answers.clear();
    answers.set(full, search());
  }
  return answers.get(full) as T;
}

async function readHorizon(at: Observer): Promise<Horizon | null> {
  const generation = renderGeneration;
  $("status").innerHTML = developing("Reading the horizon…");
  const horizon = await horizonOf(at, (done, total) => {
    if (generation === renderGeneration && done < total)
      $("status").innerHTML = developing(`Reading the horizon, ${done + 1} of ${total}`);
  });
  return generation === renderGeneration ? horizon : null;
}

interface Group {
  title?: string;
  shots: Shot[];
  empty?: string;
  /** The button below a shot for the nights that the list leaves out. */
  more?(shot: Shot): { text: string; run(): void } | null;
}

/** The light at a time in one word: "Dusk". The exact twilight is only in the details. */
function lightAt(unixUtc: number, at: Observer): string {
  const sun = light(almucantar, unixUtc, at).sunDeg;
  return lightWord(sun, light(almucantar, unixUtc + 300, at).sunDeg < sun);
}

/** The text below the date of a shot, as HTML. */
function shotText(s: Shot): string {
  const { name } = subjectOf(s.subject);
  const what =
    s.eclipse || s.target || !s.riseUtc ? shotTitle(s) : `${name} rises over the terrain`;
  const moon = s.subject === "moon" && !s.eclipse;
  return shotLines(what, [
    lightAt(s.unixUtc, s.spot),
    moon ? moonWord(almucantar.moonIlluminatedFraction(s.unixUtc)) : "",
  ]);
}

/** The shots as photos: the first one is large. A tap opens the shot. */
function showShots(root: HTMLElement, groups: Group[], horizonFor: (s: Shot) => Promise<Horizon>) {
  const all = groups.flatMap((g) => g.shots);
  let index = -1;
  let big = true;
  const now = Date.now() / 1000;
  root.innerHTML = groups
    .map((g) => {
      const items = g.shots.map((s) => {
        index++;
        const hero = big && root === $("answer");
        big = false;
        const more = g.more?.(s);
        const past = s.pathEndUtc < now ? "past" : "";
        return `<li class="${hero ? "hero" : past}"><button data-shot="${index}"><canvas></canvas>
          <span><b>${formatTime(s.unixUtc, zoneAt(s.spot))}</b><small>${shotText(s)}</small></span></button></li>
          ${more ? `<li class="more-row"><button class="more" data-more="${index}">${escape(more.text)}</button></li>` : ""}`;
      });
      const title = g.title ? `<h2 class="section">${escape(g.title)}</h2>` : "";
      return (
        title +
        (items.length
          ? `<ol class="shots">${items.join("")}</ol>`
          : g.empty
            ? `<p class="note">${escape(g.empty)}</p>`
            : "")
      );
    })
    .join("");
  on("[data-shot]", (el) => go({ kind: "shot", shot: all[Number(el.dataset.shot)] }), root);
  on(
    "[data-more]",
    (el) => {
      const shot = all[Number(el.dataset.more)];
      groups
        .find((g) => g.shots.includes(shot))
        ?.more?.(shot)
        ?.run();
    },
    root,
  );
  // The photos one after the other, so the list appears at once.
  const generation = renderGeneration;
  void (async () => {
    for (const [i, canvas] of [...root.querySelectorAll("canvas")].entries()) {
      const horizon = await horizonFor(all[i]).catch(() => null);
      if (generation !== renderGeneration || !canvas.isConnected) return;
      const s = all[i];
      if (horizon) paint(canvas, frameOf(s, horizon, s.unixUtc, lensFor(s), true));
      await new Promise((r) => setTimeout(r, 0));
    }
  })();
}

const lensFor = (s: Shot) => (s.eclipse ? 600 : s.target ? 200 : 35);

/** "Behind a landmark, from my spot": the dates of the next 12 months. */
async function dates() {
  const spot = state.spot!;
  const landmark = state.landmark!;
  const at = observerOf(spot);
  if (distanceM(at, observerOf(landmark)) < 50) {
    $("status").textContent =
      "You stand on the landmark. Choose another spot, or another landmark.";
    return;
  }
  const generation = renderGeneration;
  $("status").innerHTML = developing("Measuring the heights…");
  for (const p of [spot, landmark]) if (p.groundM === null) await fillGround(p);
  if (generation !== renderGeneration) return;
  const eye = siteOf(spot, EYE_HEIGHT_M);
  const top = siteOf(landmark, state.extraM);
  if (!eye || !top) {
    $("status").textContent = "The heights are not available. Check the network and try again.";
    return;
  }
  const sight = almucantar.sight(eye, top);
  const horizon = await readHorizon(at);
  if (!horizon) return;
  const id = state.subject as SubjectId;
  const key = `dates:${id}:${JSON.stringify([eye, top, landmarkName()])}`;
  const shots = await answerOf(key, () =>
    datesFor(almucantar, id, eye, top, landmarkName(), Date.now() / 1000),
  );
  if (generation !== renderGeneration) return;
  const status = (view: string) => {
    if (generation === renderGeneration)
      $("status").innerHTML =
        `${km(sight.distanceM)} away, ${deg(sight.direction.altitudeDeg)} up in the ${compassWord(sight.direction.azimuthDeg)}. ${view}`;
  };
  status("");
  showShots(
    $("answer"),
    [
      {
        shots,
        empty: noMatchReason(almucantar, id, sight.direction, at, Date.now() / 1000),
      },
    ],
    () => Promise.resolve(horizon),
  );
  if (shots.length > 1) {
    const more = document.createElement("p");
    more.className = "note";
    more.textContent = `${shots.length - 1} more in the next 12 months`;
    $("answer").querySelector(".hero")?.append(more);
  }
  // The view to the landmark over the terrain, if it is near enough for the tiles.
  if (sight.distanceM > 40_000) return status("It is too far to check the view.");
  const middle = destination(at, sight.direction.azimuthDeg, sight.distanceM / 2);
  const tiles = await gridsAround(almucantar, middle, sight.distanceM / 2 + 1000, GRID_ZOOM).catch(
    () => [],
  );
  if (!tiles.length) return status("There is no terrain to check the view.");
  const v = almucantar.lineOfSight(eye, top, tiles, targetMargin(sight.distanceM));
  status(
    v.visible
      ? "The view is clear."
      : `<span class="bad">The terrain blocks the view ${km(v.blockingDistanceM)} from you.</span>`,
  );
}

/** "Over the horizon": the sky of the spot, and the subjects behind its peaks. */
async function overHorizon() {
  const spot = state.spot!;
  const at = observerOf(spot);
  const zone = zoneAt(at);
  let start = Date.now() / 1000;
  if (state.fromDay) {
    const [y, m, d] = state.fromDay.split("-").map(Number);
    // From noon of the first day, so its night counts.
    start = fromWallTime(zone, y, m, d, 12) / 1000;
  }
  const end = start + state.days * 86_400;
  const generation = renderGeneration;
  const horizon = await readHorizon(at);
  if (!horizon) return;
  const key = `sky:${JSON.stringify([at, state.fromDay, state.days, zone])}`;
  const { sky, behind } = await answerOf(key, () => ({
    sky: skyFromPlace(almucantar, horizon, start, end),
    behind: shotsFromPlace(almucantar, horizon, peakTargets(horizon), start, end),
  }));
  if (generation !== renderGeneration) return;
  const all = state.subject === "all";
  const keep = (s: Shot) => all || s.subject === state.subject;
  // With everything, the sky has the first night of each subject; the others are a tap away.
  const first = new Map<SubjectId, Shot>();
  for (const s of sky) if (!first.has(s.subject)) first.set(s.subject, s);
  const a = all ? [...first.values()] : sky.filter(keep);
  const b = behind.filter(keep);
  $("status").innerHTML = a.length + b.length ? "" : "There is nothing in these days.";
  showShots(
    $("answer"),
    [
      {
        shots: a,
        empty: "Nothing over the horizon in these days.",
        more: (s) => {
          const count = all ? sky.filter((x) => x.subject === s.subject).length - 1 : 0;
          if (count < 1) return null;
          return {
            text: `${count} more ${count === 1 ? "night" : "nights"}`,
            run: () => change("subject", { subject: s.subject }),
          };
        },
      },
      {
        title: "Behind a peak of this horizon",
        shots: b,
        empty: "No subject passes a peak in these days.",
      },
    ],
    () => Promise.resolve(horizon),
  );
}

/** "Wherever it works": first the moment, then the spots on the map. */
function moments() {
  const at = observerOf(state.landmark!);
  const zone = zoneAt(at);
  const s = subjectOf(state.subject as SubjectId);
  const list = momentsFor(almucantar, s.id, at, Date.now() / 1000);
  const note =
    s.id === "moon" ? ", near the full moon" : s.maxSunDeg !== null ? ", in a dark sky" : "";
  $("status").textContent =
    `Pick a moment. These are the next times when it is low over the horizon${note}.`;
  $("answer").innerHTML = `
    <div>${list
      .map(
        (
          m,
        ) => `<button class="row" data-t="${m.unixUtc}"><span><b>${formatTime(m.unixUtc, zone)}</b>
          <small class="soft">${m.rising ? "After the rise" : "Before the set"}, ${m.fraction === null ? lightAt(m.unixUtc, at).toLowerCase() : moonWord(m.fraction)}</small></span>${icon("chevron")}</button>`,
      )
      .join("")}</div>
    <h2 class="section">Or another time</h2>
    <div class="custom">
      <input id="day" class="field" type="date" aria-label="The day" value="${isoDay(zone)}" />
      <input id="clock" class="field" type="time" aria-label="The time" value="20:00" />
      <button class="wide" id="custom">Show the spots</button>
    </div>`;
  on("[data-t]", (el) => go({ kind: "spots", moment: Number(el.dataset.t) }));
  on("#custom", () => {
    const [y, mo, d] = $<HTMLInputElement>("day").value.split("-").map(Number);
    const [h, mi] = $<HTMLInputElement>("clock").value.split(":").map(Number);
    if (y) go({ kind: "spots", moment: fromWallTime(zone, y, mo, d, h || 0, mi || 0) / 1000 });
  });
}

// --- The kept shots and places ------------------------------------------------------------------

function openKept() {
  const shots = kept.shots(Date.now() / 1000);
  $("kept-sheet-body").innerHTML = `<h2>Kept</h2>
    <div id="kept-shots"></div>
    <h3>Places</h3>
    ${kept.places
      .map(
        (p, i) => `<div class="kept-place"><span>${escape(capital(p.name))}</span>
          <button class="small" data-from="${i}">From here</button>
          <button class="small" data-behind="${i}">Behind it</button>
          <button class="round" data-remove="${i}" aria-label="Remove ${escape(p.name)}">${icon("trash")}</button></div>`,
      )
      .join("")}
    ${kept.places.length ? "" : `<p class="soft">Keep a spot or a landmark on its map.</p>`}
    <h3>This app</h3>
    ${row('id="lens"', "lens", "Camera lens, privacy, sources")}`;
  const body = $("kept-sheet-body");
  const place = (el: HTMLElement, name: string) => kept.places[Number(el.dataset[name])];
  on("[data-from]", (el) => (keptSheet.hide(), setSpot({ ...place(el, "from") })), body);
  on(
    "[data-behind]",
    (el) => {
      state.landmark = { ...place(el, "behind") };
      keptSheet.hide();
      change("behind", { behind: "landmark" });
    },
    body,
  );
  on("#lens", () => (keptSheet.hide(), openLens()), body);
  on(
    "[data-remove]",
    (el) => {
      const gone = place(el, "remove");
      kept.setPlace(gone, false);
      openKept();
      const undo = () => {
        kept.setPlace(gone, true);
        openKept();
      };
      showMessage(`Removed ${gone.name}.`, { label: "Undo", run: undo });
    },
    body,
  );
  keptSheet.show();
  if (shots.length) showShots($("kept-shots"), [{ shots }], (s) => horizonOf(s.spot));
  else
    $("kept-shots").innerHTML = `<p class="soft">No shot yet. "Keep this shot" puts it here.</p>`;
}

/** The button that keeps a place, on the card of a map. */
const keepButton = (p: KeptPlace) =>
  `<button class="wide" id="keep" aria-pressed="${kept.hasPlace(p)}">${icon("bookmark")}${kept.hasPlace(p) ? "Kept" : "Keep"}</button>`;

// --- The landmark and the spot on the map -------------------------------------------------------

function showMap(marks: Partial<typeof map.marks>) {
  map.marks = { landmark: null, spot: null, lines: [], dots: [], ...marks };
  map.onTap = () => {};
  map.resize();
}

/** The points whose height the app could not read. */
const noHeight = new WeakSet<Point>();
const heightText = (p: Point) =>
  p.groundM !== null
    ? `${meters(p.groundM)} high`
    : noHeight.has(p)
      ? "No height without the network"
      : "Measuring the height…";

/** The card of a tapped place: its name, its height, and the button that takes it. */
function placeCard(
  p: Point | null,
  texts: { title: string; hint: string; take: string; extra?: string },
  actions: { take(): void; redraw(): void },
) {
  mapCard.innerHTML = p
    ? `<input id="name" class="field" type="text" aria-label="The name" placeholder="The name" value="${escape(p.name)}" />
      <p>${heightText(p)} · ${p.latitudeDeg.toFixed(4)}°, ${p.longitudeDeg.toFixed(4)}°</p>
      ${texts.extra ?? ""}
      <div class="pair">${keepButton(p)}<button class="wide primary" id="take">${texts.take}</button></div>`
    : `<h2>${texts.title}</h2><p>${texts.hint}</p>`;
  document.getElementById("name")?.addEventListener("input", (e) => {
    p!.name = (e.target as HTMLInputElement).value.trim();
  });
  on(
    "#keep",
    () => {
      // "Where I am" is a name only for today, so a kept place gets a name that stays.
      const name = p!.name && p!.name !== HERE ? p!.name : nameNear(p!) || "a place";
      kept.setPlace({ ...p!, name }, !kept.hasPlace(p!));
      actions.redraw();
    },
    mapCard,
  );
  on("#take", actions.take, mapCard);
}

function landmarkScreen() {
  let draft: Point | null = state.landmark && { ...state.landmark };
  showMap({ landmark: draft && observerOf(draft), spot: state.spot && observerOf(state.spot) });
  const middle = draft ?? state.spot;
  if (middle) map.center(observerOf(middle), draft ? undefined : 10);
  const draw = () => {
    placeCard(
      draft,
      {
        title: "Tap the landmark",
        hint: "A summit, a tower, a church. A tap goes to the highest point nearby.",
        take: "Use this",
        extra: `<label class="inline">A building on it <input id="extra" class="field" type="number" min="0" max="900" value="${Number(state.extraM) || 0}" /> m</label>`,
      },
      {
        redraw: draw,
        take: () => {
          state.landmark = draft;
          Object.assign(state, settle({ ...plan(), behind: "landmark" }, "behind"));
          save();
          history.back();
        },
      },
    );
    document.getElementById("extra")?.addEventListener("input", (e) => {
      state.extraM = Math.max(0, Number((e.target as HTMLInputElement).value) || 0);
    });
  };
  const generation = renderGeneration;
  const pick = async (at: Observer, name: string) => {
    // At a large zoom the radius is small, so the user can tap a tower in a valley.
    const radius = Math.min(300, 14 * metersPerPixel(map.view.zoom, at.latitudeDeg));
    const top = await summitNear(at, radius);
    if (generation !== renderGeneration) return;
    const p: Point = { ...(top ?? at), name: name || nameNear(at), groundM: null };
    draft = p;
    map.marks.landmark = observerOf(p);
    map.draw();
    draw();
    await fillGround(p);
    if (generation === renderGeneration && draft === p) draw();
  };
  map.onTap = (at) => void pick(at, "");
  onFound = (at) => map.center(at, 12);
  draw();
  const first = draft;
  if (first?.groundM === null)
    void fillGround(first).then(() => {
      if (generation === renderGeneration && draft === first) draw();
    });
}

function spotScreen() {
  let draft: Point | null = state.spot && { ...state.spot, name: spotName() };
  showMap({
    landmark: state.behind === "landmark" && state.landmark ? observerOf(state.landmark) : null,
    spot: draft && observerOf(draft),
  });
  if (draft) map.center(observerOf(draft));
  const generation = renderGeneration;
  const draw = () =>
    placeCard(
      draft,
      { title: "Where do you stand?", hint: "Tap the map, or search a place.", take: "Use this" },
      {
        redraw: draw,
        take: () => {
          state.spot = draft;
          Object.assign(state, settle({ ...plan(), from: "spot" }, "from"));
          save();
          firstStart.hide();
          history.back();
        },
      },
    );
  const pick = async (at: Observer, name: string) => {
    const p: Point = { ...observerOf(at as Point), name: name || nameNear(at), groundM: null };
    draft = p;
    map.marks.spot = observerOf(p);
    map.draw();
    draw();
    await fillGround(p);
    if (generation === renderGeneration && draft === p) draw();
  };
  map.onTap = (at) => void pick(at, "");
  onFound = (at, name) => {
    map.center(at, 11);
    void pick(at, name);
  };
  draw();
  const first = draft;
  if (first?.groundM === null)
    void fillGround(first).then(() => {
      if (generation === renderGeneration && draft === first) draw();
    });
}

async function spotsScreen(moment: number) {
  const landmark = state.landmark!;
  const at = observerOf(landmark);
  const started = renderGeneration;
  if (landmark.groundM === null) {
    mapCard.innerHTML = developing("Measuring the height…");
    await fillGround(landmark);
    if (started !== renderGeneration) return;
  }
  const target = siteOf(landmark, state.extraM);
  if (!target) {
    mapCard.innerHTML = `<p>The height of the landmark is not available. Check the network and try again.</p>`;
    return;
  }
  const s = subjectOf(state.subject as SubjectId);
  const zone = zoneAt(at);
  showMap({ landmark: at });
  map.center(at, Math.max(map.view.zoom, 11));
  let t = moment;
  let line: AlignmentLine | null = null;
  let views = new Map<LinePoint, boolean>();
  let selected: LinePoint | null = null;
  let searching = true;
  const generation = renderGeneration;
  const tiles = gridsAround(almucantar, at, LINE_DISTANCE_M, GRID_ZOOM).catch(() => []);

  const card = () => {
    const body = almucantar.bodyPosition(s.body, t, at);
    const clear = [...views.values()].filter(Boolean).length;
    const up = body.altitudeDeg >= -0.5;
    const hint = searching
      ? "Searching the spots…"
      : !up
        ? "It is below the horizon at this time. Move the time."
        : !line?.spots.length
          ? "No spot within 30 km at this time. Move the time."
          : clear
            ? `${clear} of ${line.spots.length} ${line.spots.length === 1 ? "spot" : "spots"} ${clear === 1 ? "has" : "have"} a clear view: a full dot. Tap one.`
            : "The terrain blocks the view from each spot. Move the time.";
    mapCard.innerHTML = `
      <h2>${formatTime(t, zone)}</h2>
      <input id="shift" type="range" min="-120" max="120" step="2" value="${Math.round((t - moment) / 60)}" aria-label="The time" />
      <p>${s.name} ${deg(body.altitudeDeg)} up in the ${compassWord(body.azimuthDeg)}</p>
      ${
        selected
          ? `<p><b>${km(selected.distanceM)} from the landmark</b>, ${Math.round(selected.groundElevationM)} m high, ${views.get(selected) ? "clear view" : "the terrain blocks the view"}</p>
             <button class="wide primary" id="see">See the shot</button>`
          : `<p role="status">${hint}</p>`
      }`;
    $("shift").addEventListener("change", (e) => {
      t = moment + Number((e.target as HTMLInputElement).value) * 60;
      void update();
    });
    on(
      "#see",
      () => {
        const p = selected!;
        const eye: Site = { ...p.place, elevationM: p.groundElevationM + EYE_HEIGHT_M };
        const sight = almucantar.sight(eye, target);
        const tg: Target = {
          direction: sight.direction,
          name: landmarkName(),
          distanceM: sight.distanceM,
          elevationM: target.elevationM,
          place: at,
        };
        go({
          kind: "shot",
          shot: {
            subject: s.id,
            unixUtc: t,
            spot: p.place,
            target: tg,
            separationDeg: 0,
            body: p.body,
            pathStartUtc: t - 3600,
            pathEndUtc: t + 3600,
          },
        });
      },
      mapCard,
    );
  };

  const marks = () => {
    const toward = line?.points[0]?.body.azimuthDeg;
    map.marks.lines = line
      ? [
          {
            points: line.points.map((p) => p.place),
            color: "rgba(138, 74, 85, 0.8)",
            width: 3,
            dash: [8, 6],
          },
          ...(toward === undefined
            ? []
            : [
                {
                  points: [at, destination(at, toward, 4000)],
                  color: "rgba(232, 149, 94, 0.95)",
                  width: 3,
                },
              ]),
        ]
      : [];
    map.marks.dots = line
      ? line.spots.map((p) => ({
          at: p.place,
          full: views.get(p) ?? false,
          selected: p === selected,
        }))
      : [];
    map.draw();
  };

  const update = async () => {
    const body = almucantar.bodyPosition(s.body, t, at);
    const grids = await tiles;
    if (generation !== renderGeneration) return;
    searching = false;
    line = null;
    selected = null;
    views = new Map();
    if (body.altitudeDeg >= -0.5) {
      try {
        line = almucantar.alignmentLine(s.body, target, t, grids, {
          maxDistanceM: LINE_DISTANCE_M,
          stepM: 50,
          eyeHeightM: EYE_HEIGHT_M,
        });
        for (const p of line.spots) {
          const eye = { ...p.place, elevationM: p.groundElevationM + EYE_HEIGHT_M };
          views.set(
            p,
            grids.length > 0 &&
              almucantar.lineOfSight(eye, target, grids, targetMargin(p.distanceM)).visible,
          );
        }
      } catch {
        line = null;
      }
    }
    marks();
    card();
  };

  map.onTap = (_at, x, y) => {
    if (!line) return;
    let best: LinePoint | null = null;
    let bestPx = 28;
    for (const p of line.spots) {
      const [sx, sy] = map.screen(p.place);
      const d = Math.hypot(sx - x, sy - y);
      if (d < bestPx) {
        best = p;
        bestPx = d;
      }
    }
    selected = best;
    marks();
    card();
  };
  card();
  await update();
}

// --- The horizon of a spot and the stars --------------------------------------------------------

const horizons = new Map<string, Promise<Horizon>>();

function horizonOf(at: Observer, onProgress?: (done: number, total: number) => void) {
  const key = `${at.latitudeDeg.toFixed(5)},${at.longitudeDeg.toFixed(5)}`;
  let h = horizons.get(key);
  if (!h) {
    h = computeHorizon(almucantar, at, onProgress);
    horizons.set(key, h);
    // A failed horizon is not kept, so the next visit tries again.
    h.catch(() => horizons.delete(key));
  }
  return h;
}

let stars: Stars | null = null;
const dust = milkyWayDust(2400, 3600);
let starsLoading: Promise<void> | null = null;

function loadStars() {
  starsLoading ??= fetch(starsUrl)
    .then((r) => r.json())
    .then((json: StarsJson) => {
      stars = decodeStars(json);
    })
    .catch(() => {});
  return starsLoading;
}

/** The pan of the photo: the change of the direction of the view, and a zoom of the view. */
interface Pan {
  azimuthDeg: number;
  altitudeDeg: number;
  zoom: number;
}

const NO_PAN: Pan = { azimuthDeg: 0, altitudeDeg: 0, zoom: 1 };

/** The path of the subject of each shot, with the full hours of the zone of the spot. */
const tracks = new WeakMap<Shot, PhotoTrack>();

function trackOf(shot: Shot, thumb: boolean): PhotoTrack {
  let track = tracks.get(shot);
  if (!track) {
    const body = subjectOf(shot.subject).body;
    const at = shot.spot;
    const zone = zoneAt(at);
    const points = [];
    for (let u = shot.pathStartUtc; u <= shot.pathEndUtc; u += 300) {
      points.push(almucantar.bodyPosition(body, u, at));
    }
    const ticks = fullHours(shot.pathStartUtc, shot.pathEndUtc, zone).map((u) => ({
      direction: almucantar.bodyPosition(body, u, at),
      // A small photo has no room for the hours.
      label: thumb ? "" : formatTime(u, zone, "time"),
    }));
    track = { points, ticks };
    tracks.set(shot, track);
  }
  return track;
}

/** The free area of the screen, for the frame of the lens, and the size of the screen. */
interface Area {
  x: number;
  y: number;
  w: number;
  h: number;
  width: number;
  height: number;
}

/** A frame of the photo of a shot at the time `t`, with the lens `focalMm`. */
function frameOf(
  shot: Shot,
  horizon: Horizon,
  t: number,
  focalMm: number,
  thumb: boolean,
  pan: Pan = NO_PAN,
  area: Area | null = null,
): PhotoFrame {
  const at = shot.spot;
  const sun = almucantar.sunPosition(t, at);
  const moon = almucantar.moonPosition(t, at);
  const s = subjectOf(shot.subject);
  const body = almucantar.bodyPosition(s.body, t, at);
  // The view: on the landmark, or on the subject alone at the time of the shot; a little wider
  // than the lens, so the frame of the lens shows.
  const center = shot.target?.direction ?? almucantar.bodyPosition(s.body, shot.unixUtc, at);
  const span = (lensSpanDeg(focalMm) * (thumb ? 1 : 1.3)) / pan.zoom;
  // A subject alone: the horizon stays in the lower part of the photo, if the subject is low
  // enough for that; a high subject stays in the photo.
  // An eclipse aims at the sun or the moon itself.
  const altitude = shot.eclipse
    ? center.altitudeDeg
    : shot.target
      ? Math.max(center.altitudeDeg, -1) + span * 0.12
      : Math.max(span * 0.22, center.altitudeDeg - span * 0.15);
  const aim = {
    azimuthDeg: center.azimuthDeg + pan.azimuthDeg,
    altitudeDeg: Math.min(89, Math.max(-30, altitude + pan.altitudeDeg)),
  };
  const view = { ...aim, spanDeg: span };
  if (area) {
    // The frame of the lens is in the free area of the screen, and the photo fills all of it.
    const lens = lensSpanDeg(focalMm) / pan.zoom;
    const scale = Math.min((0.8 * area.w) / lens, (0.74 * area.h) / (lens / 1.5));
    view.spanDeg = area.width / scale;
    view.azimuthDeg += (area.width / 2 - (area.x + area.w / 2)) / scale;
    view.altitudeDeg -= (area.height / 2 - (area.y + area.h / 2)) / scale;
  }
  const sunAlt = almucantar.sunPosition(t, at, { refraction: false }).altitudeDeg;
  const limit = limitingMagnitude(sunAlt);
  const night = sunAlt < -8;
  const fraction = almucantar.moonIlluminatedFraction(t);
  const eclipse = shot.eclipse;
  const solarEclipse =
    eclipse?.event.type === "solar"
      ? {
          sunRadiusDeg: eclipse.local.sunRadiusDeg,
          moonRadiusDeg: eclipse.local.moonRadiusDeg,
          coverage: discCoverage(
            separationDeg(sun, moon),
            eclipse.local.sunRadiusDeg,
            eclipse.local.moonRadiusDeg,
          ),
        }
      : null;
  return {
    solarEclipse,
    lunarUmbra: eclipse?.event.lunar ? lunarUmbra(eclipse.event.lunar, t) : 0,
    view,
    sun,
    moon,
    moonFraction: fraction,
    terrain: horizon.terrain,
    track: trackOf(shot, thumb),
    trackAlpha: thumb ? 0.6 : 0.9,
    body:
      s.body === Body.moon || s.body === Body.galacticCenter
        ? null
        : {
            kind: s.body === Body.sun ? "sun" : "planet",
            direction: body,
            label: thumb ? "" : s.name,
          },
    stars:
      night && stars && !thumb
        ? { stars, directions: almucantar.starPositions(stars.catalog, t, at), limitMag: limit }
        : null,
    dust:
      night && s.body === Body.galacticCenter
        ? {
            milkyWay: dust,
            directions: almucantar.starPositions(dust.catalog, t, at),
            strength: Math.min(1, Math.max(0, (limit - 3.5) / 2.5)),
          }
        : null,
    pin: null,
    finder: thumb ? null : { center: aim, focalMm, alpha: 0.9 },
    hud: null,
  };
}

/** Draws a frame into a canvas of its CSS size. */
function paint(canvas: HTMLCanvasElement, frame: PhotoFrame) {
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  const w = canvas.clientWidth;
  const h = canvas.clientHeight;
  if (!w || !h) return;
  canvas.width = Math.round(w * dpr);
  canvas.height = Math.round(h * dpr);
  const ctx = canvas.getContext("2d")!;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, w, h);
  ctx.clip();
  drawPhoto(ctx, { x: 0, y: 0, w, h }, frame);
  ctx.restore();
}

// --- The shot -----------------------------------------------------------------------------------

const shotTitle = (shot: Shot) => {
  const s = subjectOf(shot.subject);
  if (shot.eclipse) return eclipseName(shot.eclipse.event, shot.eclipse.local.kind);
  return titleOf(s.name, shot.target?.name ?? null);
};

const FOCAL_MIN = 14;
const FOCAL_MAX = 800;
/** The usual lenses: the dial stops at them. */
const LENSES = [24, 35, 50, 85, 135, 200, 300, 400, 600];

/** The focal length of a value of the dial (a logarithm, so each lens has the same space). */
function focalOf(value: number): number {
  const mm = 2 ** value;
  return LENSES.find((l) => Math.abs(l / mm - 1) < 0.035) ?? Math.round(mm);
}

/** The shot on the screen. The controls exist one time, so they read it from here. */
let shown: {
  shot: Shot;
  t: number;
  focalMm: number;
  pan: Pan;
  horizon: Horizon | null;
} | null = null;

const lensDial = new Strip(
  $<HTMLCanvasElement>("lens-dial"),
  {
    label: "Focal length",
    min: Math.log2(FOCAL_MIN),
    max: Math.log2(FOCAL_MAX),
    step: 0.1,
    bigStep: 0.5,
    dragStep: 0.005,
    dial: true,
    text: (v) => `${focalOf(v)} millimeters`,
    draw: (ctx, w, _h, x, value) => {
      const middle = w / 2;
      ctx.fillStyle = "rgba(255, 236, 214, 0.5)";
      for (let v = Math.log2(FOCAL_MIN); v <= Math.log2(FOCAL_MAX) + 0.01; v += 0.125)
        ctx.fillRect(x(v) - 0.75, 4, 1.5, 9);
      ctx.fillStyle = "#ffcf9c";
      ctx.beginPath();
      roundRect(ctx, middle - 1.75, 0, 3.5, 17, 2);
      ctx.fill();
      ctx.textAlign = "center";
      ctx.font = "700 16px system-ui";
      ctx.fillStyle = "white";
      const text = `${focalOf(value)} mm`;
      ctx.fillText(text, middle, 37);
      const half = ctx.measureText(text).width / 2 + 10;
      const labels = LENSES.map((l) => ({ x: x(Math.log2(l)), text: String(l) }));
      drawLabels(
        ctx,
        w,
        37,
        labels.filter((l) => l.x > 14 && l.x < w - 14 && Math.abs(l.x - middle) > half + 12),
      );
    },
    onInput: (v) => {
      if (!shown) return;
      shown.focalMm = focalOf(v);
      state.focalMm = shown.focalMm;
      save();
      drawShot();
    },
  },
  Math.log2(300),
);
let lightStrip: LightStrip | null = null;
const photo = $<HTMLCanvasElement>("photo");

async function shotScreen(shot: Shot) {
  const generation = renderGeneration;
  if (shown?.shot !== shot) {
    const focal = shot.eclipse ? 600 : shot.target ? (state.focalMm ?? 300) : 24;
    shown = { shot, t: shot.unixUtc, focalMm: focal, pan: { ...NO_PAN }, horizon: null };
  }
  const zone = zoneAt(shot.spot);
  $("shot-name").textContent = shotTitle(shot);
  const target = shot.target;
  $("shot-text").textContent = target
    ? `${target.elevationM === null ? "" : `${meters(target.elevationM)}, `}${km(target.distanceM)} away`
    : shot.riseUtc
      ? `Rises over the terrain at ${formatTime(shot.riseUtc, zone, "time")}`
      : "";
  const range = {
    startUtc: shot.pathStartUtc,
    endUtc: shot.pathEndUtc,
    markUtc: shot.unixUtc,
    at: shot.spot,
    format: (t: number) => formatTime(t, zone, "time"),
  };
  if (lightStrip) lightStrip.set(range);
  else
    lightStrip = new LightStrip(almucantar, $<HTMLCanvasElement>("light-strip"), range, (t) => {
      if (shown) shown.t = t;
      drawShot();
    });
  mainButton();
  drawShot();
  if (!shown.horizon) {
    $("photo-status").innerHTML = developing("Developing the shot…");
    const horizon = await horizonOf(shot.spot, (d, n) => {
      if (generation === renderGeneration && d < n)
        $("photo-status").innerHTML = developing(`Developing the shot, ${d + 1} of ${n}`);
    });
    await loadStars();
    if (generation !== renderGeneration || shown?.shot !== shot) return;
    shown.horizon = horizon;
    $("photo-status").replaceChildren();
    drawShot();
  }
  // The main button follows the user: near the spot, it opens the live view.
  if (!here && (await locationAllowed())) await readLocation();
  if (generation === renderGeneration) mainButton();
}

/** The one main button: keep the shot, go to the spot, and then the live view. */
function mainButton() {
  if (!shown) return;
  const { shot } = shown;
  const button = $("shot-main");
  const [name, text, run] = !kept.hasShot(shot)
    ? (["bookmark", "Keep this shot", () => keepShot(shot, true)] as const)
    : isNear(shot.spot)
      ? (["camera", "Live view", () => openLive(shot)] as const)
      : (["navigate", "Navigate", () => navigate(shot)] as const);
  button.innerHTML = icon(name) + text;
  button.onclick = run;
}

function keepShot(shot: Shot, keep: boolean) {
  kept.setShot(shot, keep);
  mainButton();
  showMessage(
    keep ? "Kept. You find it behind the bookmark." : "Not kept any more.",
    keep ? undefined : { label: "Undo", run: () => keepShot(shot, true) },
  );
}

const spotUrl = (shot: Shot) => {
  const lat = shot.spot.latitudeDeg.toFixed(5);
  const lon = shot.spot.longitudeDeg.toFixed(5);
  return `https://www.openstreetmap.org/?mlat=${lat}&mlon=${lon}#map=15/${lat}/${lon}`;
};

/** The way to the spot, in the map app that the user chooses. */
function navigate(shot: Shot) {
  const links = mapLinks(shot.spot.latitudeDeg, shot.spot.longitudeDeg, navigator.userAgent);
  if (links.length === 1) return void (location.href = links[0].url);
  const body = $("details-sheet-body");
  body.innerHTML = `<h2>Navigate with</h2>${links
    .map(
      ({ name, url }) =>
        `<a class="row" href="${escape(url)}" target="_blank" rel="noopener">${icon("navigate")}<span>${name}</span>${icon("chevron")}</a>`,
    )
    .join("")}`;
  on("a", () => detailsSheet.hide(), body);
  detailsSheet.show();
}

function openLive(shot: Shot) {
  // In the tap, because iOS gives the sensors only then.
  void live.startSensors();
  go({ kind: "live", shot });
}

/** The area of the photo that the controls leave free. */
function freeArea(): Area {
  const [width, height] = [photo.clientWidth, photo.clientHeight];
  const panel = $("shot-panel").getBoundingClientRect();
  return panel.left > width * 0.4
    ? { x: 0, y: 20, w: panel.left, h: height - 40, width, height }
    : { x: 0, y: 62, w: width, h: Math.max(120, panel.top - 74), width, height };
}

// The pointer and the strips can send many events in one frame; one draw per frame is enough.
let shotFrame = 0;
const drawShot = () => {
  shotFrame ||= requestAnimationFrame(() => {
    shotFrame = 0;
    if (!shown || stack[stack.length - 1].kind !== "shot") return;
    const { shot, t, focalMm, pan, horizon } = shown;
    const zone = zoneAt(shot.spot);
    $("shot-time").textContent = formatTime(t, zone, "time");
    const sky = totality(shot, t) ? "Totality" : lightAt(t, shot.spot);
    $("shot-light").textContent = `${formatTime(t, zone, "date")}, ${sky.toLowerCase()}`;
    lensDial.render(Math.log2(focalMm));
    lightStrip?.render(t);
    if (horizon) paint(photo, frameOf(shot, horizon, t, focalMm, false, pan, freeArea()));
    else {
      const ctx = photo.getContext("2d")!;
      ctx.clearRect(0, 0, photo.width, photo.height);
    }
  });
};
new ResizeObserver(drawShot).observe(photo);

// Look around: a drag turns the view, two fingers or the wheel zoom it, a double tap aims again.
{
  const turn = (dx: number, dy: number) => {
    if (!shown) return;
    const k = lensSpanDeg(shown.focalMm) / shown.pan.zoom / Math.max(1, freeArea().w * 0.8);
    shown.pan.azimuthDeg -= dx * k;
    shown.pan.altitudeDeg += dy * k;
    drawShot();
  };
  const zoom = (value: number) => {
    if (shown) shown.pan.zoom = Math.min(4, Math.max(0.25, value));
    drawShot();
  };
  const pointers = new Map<number, { x: number; y: number }>();
  let pinch: { distance: number; zoom: number } | null = null;
  const spread = () => {
    const [a, b] = [...pointers.values()];
    return Math.hypot(a.x - b.x, a.y - b.y);
  };
  photo.addEventListener("pointerdown", (e) => {
    photo.setPointerCapture(e.pointerId);
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 2 && shown) pinch = { distance: spread(), zoom: shown.pan.zoom };
  });
  photo.addEventListener("pointermove", (e) => {
    const last = pointers.get(e.pointerId);
    if (!last) return;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 2 && pinch) zoom(pinch.zoom * (spread() / Math.max(1, pinch.distance)));
    else turn(e.clientX - last.x, e.clientY - last.y);
  });
  for (const type of ["pointerup", "pointercancel"] as const)
    photo.addEventListener(type, (e) => {
      pointers.delete(e.pointerId);
      if (pointers.size < 2) pinch = null;
    });
  photo.addEventListener(
    "wheel",
    (e) => {
      e.preventDefault();
      if (shown) zoom(shown.pan.zoom * Math.exp(-e.deltaY / 400));
    },
    { passive: false },
  );
  const aim = () => {
    if (shown) shown.pan = { ...NO_PAN };
    drawShot();
  };
  photo.addEventListener("dblclick", aim);
  photo.addEventListener("keydown", (e) => {
    const step = {
      ArrowLeft: [30, 0],
      ArrowRight: [-30, 0],
      ArrowUp: [0, 30],
      ArrowDown: [0, -30],
    }[e.key];
    if (e.key === "Home") aim();
    if ((e.key === "+" || e.key === "=") && shown) zoom(shown.pan.zoom * 1.25);
    if (e.key === "-" && shown) zoom(shown.pan.zoom / 1.25);
    if (!step) return;
    e.preventDefault();
    turn(step[0], step[1]);
  });
}

/** All numbers of a shot at a time. */
function shotFacts(shot: Shot, t: number, focal: number, horizon: Horizon | null) {
  const zone = zoneAt(shot.spot);
  const s = subjectOf(shot.subject);
  const body = almucantar.bodyPosition(s.body, t, shot.spot);
  const fraction = almucantar.moonIlluminatedFraction(t);
  const rows: [string, string][] = [
    ["When", formatTime(t, zone)],
    [
      "Light",
      totality(shot, t) ? "Totality: the sky is dark" : light(almucantar, t, shot.spot).label,
    ],
    [
      s.name,
      `${deg(body.azimuthDeg)} ${compassWord(body.azimuthDeg)}, ${deg(body.altitudeDeg)} up${s.id === "moon" ? `, ${Math.round(fraction * 100)}% lit` : ""}`,
    ],
    [
      "From",
      `${shot.spot.latitudeDeg.toFixed(5)}°, ${shot.spot.longitudeDeg.toFixed(5)}°${horizon ? `, ${meters(horizon.groundM)}` : ""}`,
    ],
  ];
  if (shot.target) {
    const { direction, distanceM: d } = shot.target;
    rows.push([
      "Landmark",
      `${km(d)}, ${deg(direction.azimuthDeg)} ${compassWord(direction.azimuthDeg)}, ${deg(direction.altitudeDeg, 2)} up`,
    ]);
  }
  if (shot.eclipse) {
    const { event, local } = shot.eclipse;
    const now =
      event.type === "solar"
        ? discCoverage(
            separationDeg(
              almucantar.sunPosition(t, shot.spot),
              almucantar.moonPosition(t, shot.spot),
            ),
            local.sunRadiusDeg,
            local.moonRadiusDeg,
          )
        : event.lunar
          ? lunarUmbra(event.lunar, t)
          : 0;
    rows.push([
      event.type === "solar" ? "Covered now" : "In the umbra now",
      `${Math.round(now * 100)}%`,
    ]);
    for (const p of local.phases)
      rows.push([p.label, `${formatTime(p.unixUtc, zone, "time")}, ${deg(p.altitudeDeg)} up`]);
  }
  if (shot.riseUtc)
    rows.push(["Rises", `${formatTime(shot.riseUtc, zone, "time")} over the terrain`]);
  if (shot.setUtc)
    rows.push(["Sets", `${formatTime(shot.setUtc, zone, "time")} behind the terrain`]);
  rows.push(["Lens", `${focal} mm, ${deg(lensSpanDeg(focal))} wide`]);
  return rows;
}

/** The sheet behind "More", with the actions of the shot on the screen. */
$("more").addEventListener("click", () => {
  if (!shown) return;
  const { shot, t, focalMm, horizon } = shown;
  const body = $("details-sheet-body");
  body.innerHTML = `<h2>${escape(shotTitle(shot))}</h2>
    ${row('data-do="share"', "share", "Share")}
    ${row('data-do="map"', "map", "On the map")}
    ${row('data-do="details"', "more", "Details")}
    ${kept.hasShot(shot) ? row('data-do="remove"', "trash", "Don't keep this shot") : ""}`;
  const actions: Record<string, () => void> = {
    share: () => void share(shot, t, focalMm, horizon),
    map: () => go({ kind: "shot-map", shot }),
    details: openDetails,
    remove: () => keepShot(shot, false),
  };
  on("[data-do]", (el) => (detailsSheet.hide(), actions[el.dataset.do!]()), body);
  detailsSheet.show();
});

/** All numbers of the shot, and the steps that the main button does not offer now. */
function openDetails() {
  if (!shown) return;
  const { shot, t, focalMm, horizon } = shown;
  const body = $("details-sheet-body");
  body.innerHTML = `<h2>${escape(shotTitle(shot))}</h2>
    <dl class="facts">${shotFacts(shot, t, focalMm, horizon)
      .map(([k, v]) => `<div><dt>${escape(k)}</dt><dd>${escape(v)}</dd></div>`)
      .join("")}</dl>
    ${row('data-do="live"', "camera", "Live view")}
    ${row('data-do="navigate"', "navigate", "Navigate")}
    ${row('data-do="aim"', "lens", "Aim at the subject again")}`;
  const actions: Record<string, () => void> = {
    live: () => openLive(shot),
    navigate: () => navigate(shot),
    aim: () => {
      if (shown) Object.assign(shown, { pan: { ...NO_PAN }, t: shot.unixUtc });
      drawShot();
    },
  };
  on("[data-do]", (el) => (detailsSheet.hide(), actions[el.dataset.do!]()), body);
  detailsSheet.show();
}

/** "Camera lens, privacy, sources", from the sheet of the kept shots and places. */
function openLens() {
  const body = $("details-sheet-body");
  body.innerHTML = `<h2>Camera lens</h2>
    <label><span class="soft">If the live view fits in the middle of the camera image but not at its edges, change the field of view: <b id="fov-label">${fovDeg()}°</b></span>
      <input id="fov" type="range" min="40" max="100" value="${fovDeg()}" /></label>
    <h3>Privacy</h3>
    ${PRIVACY_ROW}
    <h3>Sources</h3>
    <p class="soft">Terrain: <a href="https://registry.opendata.aws/terrain-tiles/" target="_blank" rel="noopener">Terrain Tiles on AWS</a>
      (<a href="https://github.com/tilezen/joerd/blob/master/docs/attribution.md" target="_blank" rel="noopener">sources and attribution</a>).
      Map: Natural Earth. <span id="credits"></span></p>`;
  $("credits").textContent = stars?.attribution ?? "";
  $("fov").addEventListener("input", (e) => {
    localStorage.setItem(FOV_KEY, (e.target as HTMLInputElement).value);
    $("fov-label").textContent = `${fovDeg()}°`;
  });
  detailsSheet.show();
}
const fovDeg = () => Number(localStorage.getItem(FOV_KEY)) || 65;

/** Shares the photo with the time and the spot, or copies the text. */
async function share(shot: Shot, t: number, focal: number, horizon: Horizon | null) {
  const zone = zoneAt(shot.spot);
  const title = shotTitle(shot);
  const text = `${title}, ${formatTime(t, zone)}, ${focal} mm`;
  const url = spotUrl(shot);
  const data: ShareData = { title, text, url };
  if (horizon) {
    const print = document.createElement("canvas");
    [print.width, print.height] = [1500, 1000];
    const frame = frameOf(shot, horizon, t, focal, true);
    drawPhoto(print.getContext("2d")!, { x: 0, y: 0, w: 1500, h: 1000 }, frame);
    const blob = await new Promise<Blob | null>((done) => print.toBlob(done, "image/jpeg", 0.9));
    const files = blob ? [new File([blob], "alidade.jpg", { type: "image/jpeg" })] : [];
    if (files.length && navigator.canShare?.({ ...data, files })) data.files = files;
  }
  try {
    if (navigator.share) return await navigator.share(data);
    await navigator.clipboard.writeText(`${text}\n${url}`);
    showMessage("Copied the shot as text.");
  } catch (e) {
    if ((e as Error).name !== "AbortError") showMessage("This browser cannot share.");
  }
}

/** True in the total phase of a solar eclipse. */
function totality(shot: Shot, t: number): boolean {
  const e = shot.eclipse;
  if (!e || e.event.type !== "solar" || e.local.kind !== 3) return false;
  const covered = discCoverage(
    separationDeg(almucantar.sunPosition(t, shot.spot), almucantar.moonPosition(t, shot.spot)),
    e.local.sunRadiusDeg,
    e.local.moonRadiusDeg,
  );
  return covered >= 0.999;
}

// --- The live view ------------------------------------------------------------------------------

const live = setupLive({
  almucantar,
  baseMapUrl,
  here: () => here,
  near: (shot) => isNear(shot.spot),
  accuracyM: () => here?.accuracyM ?? Infinity,
  askLocation: readLocation,
  format: (t, at, parts) => formatTime(t, zoneAt(at), parts),
  fovDeg,
});

async function liveScreen(shot: Shot) {
  const generation = renderGeneration;
  const horizon = await horizonOf(shot.spot);
  if (generation === renderGeneration) live.show(shot, horizon);
}

/** The map of a shot: the spot, the landmark, and the direction of the subject. */
function shotMapScreen(shot: Shot) {
  const s = subjectOf(shot.subject);
  const body = almucantar.bodyPosition(s.body, shot.unixUtc, shot.spot);
  showMap({
    spot: shot.spot,
    landmark: shot.target?.place ?? null,
    lines: [
      {
        points: [
          shot.spot,
          destination(shot.spot, body.azimuthDeg, (shot.target?.distanceM ?? 5000) + 3000),
        ],
        color: "rgba(232, 149, 94, 0.95)",
        width: 3,
      },
    ],
  });
  if (shot.target) map.fit(shot.spot, shot.target.place);
  else map.center(shot.spot, 12);
  const zone = zoneAt(shot.spot);
  mapCard.innerHTML = `
    <h2>${escape(s.name)} at ${formatTime(shot.unixUtc, zone, "time")}</h2>
    <p>The line goes from your spot${shot.target ? " over the landmark" : ""} to the
      ${escape(s.name.toLowerCase())}, at the azimuth ${deg(body.azimuthDeg)}.</p>
    <button class="wide" id="to-shot">Back to the shot</button>`;
  on("#to-shot", () => history.back(), mapCard);
}

// --- The eclipses -------------------------------------------------------------------------------

/** The name of an eclipse, for example "Total solar eclipse". */
const eclipseName = (e: Eclipse, kind = e.kind) =>
  `${ECLIPSE_NAMES[kind]} ${e.type === "solar" ? "solar" : "lunar"} eclipse`;

function eclipses() {
  const at = observerOf(state.spot!);
  const zone = zoneAt(at);
  const events = upcomingEclipses(almucantar, Date.now() / 1000);
  $("answer").innerHTML = events
    .map((e, i) => {
      const local = localEclipse(almucantar, e, at);
      const what = !local
        ? "Not visible here"
        : !local.visible
          ? `The ${e.type === "solar" ? "sun" : "moon"} is down here`
          : `${e.type === "solar" ? `${Math.round(local.coverage * 100)}% of the sun` : ECLIPSE_NAMES[local.kind]}, ${fistsUp(local.peak.altitudeDeg)} at the peak`;
      return `<button class="row" data-e="${i}">${local?.visible ? icon("check") : icon("close")}<span><b>${formatDay(e.peakUtc, zone)}</b>
        <small class="soft">${eclipseName(e)}<br />${escape(what)}</small></span>${icon("chevron")}</button>`;
    })
    .join("");
  on("[data-e]", (el) => go({ kind: "eclipse", event: events[Number(el.dataset.e)] }));
}

/** A date with its year: an eclipse can be some years away. */
const formatDay = (unix: number, zone: string) =>
  new Date(unix * 1000).toLocaleDateString(undefined, { dateStyle: "long", timeZone: zone });

/** The point under the moon at a time: the moon is up within 90° of it. */
function subLunarPoint(t: number): Observer {
  let best = { latitudeDeg: 0, longitudeDeg: 0 };
  let high = -Infinity;
  const search = (lat0: number, lon0: number, span: number, step: number) => {
    for (let lat = Math.max(-89, lat0 - span); lat <= Math.min(89, lat0 + span); lat += step) {
      for (let lon = lon0 - span; lon <= lon0 + span; lon += step) {
        const at = { latitudeDeg: lat, longitudeDeg: ((((lon + 180) % 360) + 360) % 360) - 180 };
        const a = almucantar.moonPosition(t, at, { refraction: false }).altitudeDeg;
        if (a > high) {
          high = a;
          best = at;
        }
      }
    }
  };
  search(0, 0, 180, 10);
  search(best.latitudeDeg, best.longitudeDeg, 10, 1);
  return best;
}

async function eclipseScreen(e: Eclipse) {
  const generation = renderGeneration;
  const lines: typeof map.marks.lines = [];
  const dots: typeof map.marks.dots = [];
  let center: Observer = state.spot ? observerOf(state.spot) : { latitudeDeg: 30, longitudeDeg: 0 };
  if (e.type === "solar" && e.peakPlace) {
    const path = almucantar.eclipseCentralLine(e.peakUtc, 60);
    if (path.length > 1) {
      const radius = path.reduce((sum, p) => sum + Math.abs(p.umbraRadiusKm), 0) / path.length;
      const places = path.map((p) => p.place);
      lines.push({
        points: places,
        color: e.kind === 3 ? "rgba(29, 20, 38, 0.32)" : "rgba(138, 74, 85, 0.3)",
        width: 4,
        widthM: 2 * radius * 1000,
      });
      lines.push({ points: places, color: "#2a1f3d", width: 1.5 });
    }
    dots.push({ at: e.peakPlace, full: true, selected: false });
    center = e.peakPlace;
  } else if (e.type === "lunar") {
    // The moon is up in the half of the Earth around the point under the moon.
    const under = subLunarPoint(e.peakUtc);
    const ring = Array.from({ length: 73 }, (_, i) =>
      destination(under, i * 5, (Math.PI / 2) * 6_371_008.8),
    );
    lines.push({ points: ring, color: "rgba(138, 74, 85, 0.75)", width: 2, dash: [6, 5] });
    dots.push({ at: under, full: true, selected: false });
    center = under;
  }
  showMap({ spot: state.spot && observerOf(state.spot), lines, dots });
  map.view = {
    lon: center.longitudeDeg,
    lat: Math.max(-60, Math.min(60, center.latitudeDeg)),
    zoom: 2.4,
  };
  map.draw();

  const draw = async () => {
    const spot = state.spot;
    const at = spot ? observerOf(spot) : null;
    const zone = zoneAt(at);
    const local = at ? localEclipse(almucantar, e, at) : null;
    const path =
      e.type === "solar"
        ? e.peakPlace
          ? `The dark line is the center of the shadow, the band its ${e.kind === 3 ? "total" : "annular"} part.`
          : "No place sees the sun fully covered."
        : "The moon is up inside the dashed line at the peak.";
    let body = `<p>Tap the map to choose your place.</p>`;
    if (at && !local) body = `<p>Your place sees no part of this eclipse.</p>`;
    else if (local) {
      body = `<dl class="facts">
          <div><dt>Here</dt><dd>${ECLIPSE_NAMES[local.kind]}${e.type === "solar" ? ` · ${Math.round(local.coverage * 100)} %` : ""}</dd></div>
          <div><dt>Peak</dt><dd>${formatTime(local.peak.unixUtc, zone, "time")} · ${deg(local.peak.altitudeDeg)} up</dd></div>
          <div><dt>Terrain</dt><dd id="terrain">${local.visible ? "checking…" : "below the horizon"}</dd></div>
        </dl>
        <button class="wide primary" id="see" ${local.visible ? "" : "disabled"}>See the shot</button>`;
    }
    mapCard.innerHTML = `
      <h2>${eclipseName(e)}</h2>
      <p>${formatDay(e.peakUtc, zone)}. ${path}</p>
      ${body}`;
    if (!at || !local) return;
    on(
      "#see",
      () => {
        const up = local.phases.filter((p) => p.altitudeDeg > 0);
        const best = local.peak.altitudeDeg > 0 ? local.peak : up[0];
        const s: SubjectId = e.type === "solar" ? "sun" : "moon";
        go({
          kind: "shot",
          shot: {
            subject: s,
            unixUtc: best.unixUtc,
            spot: at,
            target: null,
            separationDeg: 0,
            body: almucantar.bodyPosition(subjectOf(s).body, best.unixUtc, at),
            pathStartUtc: local.phases[0].unixUtc,
            pathEndUtc: local.phases[local.phases.length - 1].unixUtc,
            eclipse: { event: e, local },
          },
        });
      },
      mapCard,
    );
    if (!local.visible) return;
    // Over the real horizon: the peak, or the first phase that is up.
    const horizon = await horizonOf(at);
    if (generation !== renderGeneration || state.spot !== spot) return;
    const s = subjectOf(e.type === "solar" ? "sun" : "moon");
    const free = local.phases.filter((p) => {
      const d = almucantar.bodyPosition(s.body, p.unixUtc, at);
      const ground = profileAltitude(horizon.skyline, d.azimuthDeg);
      return d.altitudeDeg > (Number.isFinite(ground) ? ground : 0);
    });
    const cell = document.getElementById("terrain");
    if (cell) {
      cell.textContent =
        free.length === 0
          ? "behind the terrain"
          : free.length === local.phases.length
            ? "all phases over it"
            : `${free.length} of ${local.phases.length} phases over it`;
    }
  };
  map.onTap = (at) => {
    const spot: Point = { ...at, name: nameNear(at), groundM: null };
    state.spot = spot;
    save();
    map.marks.spot = at;
    map.draw();
    // The height goes to this spot, also if the user taps another one before it arrives.
    void groundAt(at).then((g) => {
      spot.groundM = g;
      save();
    });
    void draw();
  };
  await draw();
}

// --- The search of the map ----------------------------------------------------------------------

/** What a found place does: the map goes there, and the screen can take it. */
let onFound: (at: Observer, name: string) => void = (at) => map.center(at, 11);
const search = $<HTMLInputElement>("search");
const results = $("results");
search.addEventListener("input", () => {
  const found = baseMap ? searchPlaces(baseMap.places, search.value, 6) : [];
  results.classList.toggle("hidden", found.length === 0);
  results.replaceChildren(
    ...found.map((p) => {
      const b = document.createElement("button");
      b.textContent = `${p.name}, ${p.country}`;
      b.addEventListener("click", () => {
        search.value = "";
        results.classList.add("hidden");
        onFound({ latitudeDeg: p.lat, longitudeDeg: p.lon }, p.name);
      });
      return b;
    }),
  );
});
search.addEventListener("keydown", (e) => {
  if (e.key === "Enter") results.querySelector("button")?.click();
});

// --- Start --------------------------------------------------------------------------------------

if ("serviceWorker" in navigator && location.protocol !== "http:") {
  void navigator.serviceWorker.register("./sw.js");
}

try {
  baseMap = decodeBaseMap(await (await fetch(baseMapUrl)).json());
  map.baseMap = baseMap;
} catch (error) {
  // Without the base map, the map has only the relief, and the zone is the one of the browser.
  console.error(error);
}
stack = [{ kind: "home" }];
history.replaceState(1, "");
render();
// The user can go to another place while the app is in the background.
const follows = () => {
  const { kind } = stack[stack.length - 1];
  return state.spot?.name === HERE || kind === "shot" || kind === "live";
};
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && follows()) void followPhone();
});
if (follows()) void followPhone();
