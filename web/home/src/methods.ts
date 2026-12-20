// The figures of the pages "How it works". The HTML has each figure in its first state, so the page
// also works without this script. The positions and the times come from the core, the same
// WebAssembly package as in the web apps.

import { DayKind, load } from "@almucantar/core";
import type { Almucantar, HorizonProfile, Observer, PathPoint } from "@almucantar/core";
import { AimEntry } from "@almucantar/web-shared/aimEntry";
import { AimHold } from "@almucantar/web-shared/aimHold";
import { aimText, offText } from "@almucantar/web-shared/aimText";
import { compassWord, wrap180, wrap360 } from "@almucantar/web-shared/angles";
import { minutesPerDegree } from "@almucantar/web-shared/heading";
import { fromWallTime } from "@almucantar/web-shared/zone";

const DEG = Math.PI / 180;
const DAY_S = 86_400;
const ZONE = "Europe/Vienna";
const VIENNA: Observer = { latitudeDeg: 48.2082, longitudeDeg: 16.3738 };
const YEAR = 2026;
/** Half the width of the disc of the sun, as in the terrain events of the core. */
const SUN_RADIUS_DEG = 0.2667;

const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");

// --- Small helpers -------------------------------------------------------------------------------

type Point = [x: number, y: number];

const $ = <T extends Element = SVGElement>(id: string) =>
  document.getElementById(id) as unknown as T;
const input = (id: string) => $<HTMLInputElement>(id);
const clamp = (v: number, low: number, high: number) => Math.min(high, Math.max(low, v));
const round = (v: number) => Math.round(v * 10) / 10;

function set(id: string, attributes: Record<string, string | number>) {
  const element = $(id);
  for (const [name, value] of Object.entries(attributes))
    element.setAttribute(name, String(typeof value === "number" ? round(value) : value));
}

const move = (id: string, [x, y]: Point) =>
  set(id, { transform: `translate(${round(x)} ${round(y)})` });
const show = (id: string, visible: boolean) =>
  set(id, { visibility: visible ? "visible" : "hidden" });

/** Writes a text only if it changes, so a screen reader does not repeat it. */
function say(id: string, text: string) {
  const element = $(id);
  if (element.textContent !== text) element.textContent = text;
}

/** The path data of one or more lines. */
const lines = (parts: Point[][]) =>
  parts
    .filter((part) => part.length > 1)
    .map((part) => "M" + part.map(([x, y]) => `${round(x)} ${round(y)}`).join("L"))
    .join("");

const clock = new Intl.DateTimeFormat("en-GB", {
  timeZone: ZONE,
  hour: "2-digit",
  minute: "2-digit",
});
const time = (unixS: number) => clock.format(unixS * 1000);
const dayName = new Intl.DateTimeFormat("en-GB", { timeZone: ZONE, day: "numeric", month: "long" });

/** The start of a day of the year in Vienna. The first day is 1. */
const dayStart = (day: number) => fromWallTime(ZONE, YEAR, 1, day) / 1000;
const MARCH_20 = 79;
const JUNE_21 = 172;
const DECEMBER_21 = 355;

const minutes = (n: number) => (n === 1 ? "1 minute" : `${n} minutes`);
function duration(seconds: number): string {
  const all = Math.round(seconds / 60);
  return all < 90 ? minutes(all) : `${Math.floor(all / 60)}\xa0h ${all % 60}\xa0min`;
}

/** Draws now and after each change of the inputs. */
function live(ids: string[], draw: () => void) {
  for (const id of ids) {
    input(id).disabled = false;
    input(id).addEventListener("input", draw);
  }
  draw();
}

/** Calls `onMove` with the point in the units of the drawing while a pointer drags the handle. */
function drag(handleId: string, svgId: string, onMove: (p: Point) => void) {
  const handle = $(handleId);
  const svg = $<SVGSVGElement>(svgId);
  const at = (e: PointerEvent): Point => {
    const box = svg.getBoundingClientRect();
    const scale = svg.viewBox.baseVal.width / box.width;
    return [(e.clientX - box.left) * scale, (e.clientY - box.top) * scale];
  };
  // The page must not scroll under the finger. `touch-action` on the handle did not stop it in Chrome.
  handle.addEventListener("touchstart", (e) => e.preventDefault(), { passive: false });
  handle.addEventListener("pointerdown", (e) => {
    handle.setPointerCapture(e.pointerId);
    e.preventDefault();
  });
  handle.addEventListener("pointermove", (e) => {
    if (handle.hasPointerCapture(e.pointerId)) onMove(at(e));
  });
}

// --- What a compass error costs ---------------------------------------------------------------

function errorFigure(core: Almucantar) {
  const PER_DEG = 6;
  const MARK_AZ = 230;
  const start = dayStart(MARCH_20);
  const path = core.sunPath(VIENNA, start, start + DAY_S, { stepS: 900 });
  const x = (az: number) => 360 + (az - MARK_AZ) * PER_DEG;
  const y = (alt: number) => 350 - alt * 6.6;
  const crossing = (az: number) => core.findAzimuthTimes(VIENNA, az, start, start + DAY_S)[0];
  const real = crossing(MARK_AZ);
  const points = path.filter((p) => p.position.altitudeDeg > -3 && p.position.azimuthDeg > 120);
  const line = (error: number) =>
    lines([
      points.map((p): Point => [x(p.position.azimuthDeg - error), y(p.position.altitudeDeg)]),
    ]);

  set("err-real", { d: line(0) });
  move("err-sun", [360, y(real.sun.altitudeDeg)]);
  say("err-sun-time", time(real.unixUtc));

  live(["err-in"], () => {
    const error = Number(input("err-in").value);
    const app = crossing(MARK_AZ + error);
    set("err-app", { d: line(error) });
    move("err-dot", [360, y(app.sun.altitudeDeg)]);
    say("err-dot-time", time(app.unixUtc));
    const off = Math.round(Math.abs(app.unixUtc - real.unixUtc) / 60);
    say(
      "err-out",
      error === 0
        ? `The compass is right: the app says ${time(app.unixUtc)}, and the sun is there at ${time(real.unixUtc)}.`
        : `The compass is ${Math.abs(error)}° off: the app says ${time(app.unixUtc)}, but the sun is over the tower at ${time(real.unixUtc)}. That is ${minutes(off)} wrong.`,
    );
  });
}

// --- The path of the sun on the dome of the sky -----------------------------------------------

function domeFigure(core: Almucantar) {
  const [CX, CY, R] = [215, 210, 168];
  const at = (p: PathPoint["position"]): Point => {
    const r = R * (1 - p.altitudeDeg / 90);
    return [CX + r * Math.sin(p.azimuthDeg * DEG), CY - r * Math.cos(p.azimuthDeg * DEG)];
  };
  const pathOf = (observer: Observer, day: number) =>
    core.sunPath(observer, dayStart(day), dayStart(day) + DAY_S, { stepS: 900 });
  const above = (path: PathPoint[]) => {
    const parts: Point[][] = [[]];
    for (const p of path) {
      if (p.position.altitudeDeg >= 0) parts[parts.length - 1].push(at(p.position));
      else if (parts[parts.length - 1].length) parts.push([]);
    }
    return lines(parts);
  };

  live(["dome-day", "dome-lat"], () => {
    const day = Number(input("dome-day").value);
    const latitudeDeg = Number(input("dome-lat").value);
    const observer = { latitudeDeg, longitudeDeg: VIENNA.longitudeDeg };
    set("dome-june", { d: above(pathOf(observer, JUNE_21)) });
    set("dome-december", { d: above(pathOf(observer, DECEMBER_21)) });
    set("dome-path", { d: above(pathOf(observer, day)) });

    const start = dayStart(day);
    const events = core.sunEvents(observer, start, start + DAY_S);
    const noon = core.sunPosition(events.culminationUtc, observer);
    const up = noon.altitudeDeg >= 0;
    show("dome-sun", up);
    if (up) move("dome-sun", at(noon));
    const rise = events.crossings.find((c) => c.rising)?.unixUtc;
    const set_ = events.crossings.find((c) => !c.rising)?.unixUtc;
    let light = events.kind === DayKind.polarDay ? DAY_S : 0;
    // With a sunset before the sunrise of the same day, the sun is up at both ends of the day.
    if (rise !== undefined && set_ !== undefined)
      light = set_ > rise ? set_ - rise : DAY_S - (rise - set_);

    const where =
      latitudeDeg === 0
        ? "the equator"
        : `${Math.abs(latitudeDeg)}° ${latitudeDeg < 0 ? "south" : "north"}`;
    say("dome-height", `${Math.round(noon.altitudeDeg)}°`);
    say("dome-light", light >= DAY_S ? "24 h" : light ? duration(light) : "0 h");
    say("dome-date", dayName.format(start * 1000));
    say("dome-where", where);
    const day_ = `On ${dayName.format(start * 1000)} at ${where}`;
    say(
      "dome-out",
      events.kind === DayKind.polarDay
        ? `${day_}, the sun does not set. It is ${Math.round(noon.altitudeDeg)}° high at its highest point.`
        : events.kind === DayKind.polarNight
          ? `${day_}, the sun does not rise.`
          : `${day_}, the sun is up for ${duration(light)}. At noon it is ${Math.round(noon.altitudeDeg)}° high in the ${compassWord(noon.azimuthDeg)}.`,
    );
  });
}

// --- The air lifts the sun --------------------------------------------------------------------

function refractionFigure(core: Almucantar) {
  const PER_DEG = 100;
  const HORIZON = 250;
  const start = dayStart(MARCH_20);
  const rise = core.sunEvents(VIENNA, start, start + DAY_S).crossings[0].unixUtc;
  const sun = (t: number, refraction: boolean) => core.sunPosition(t, VIENNA, { refraction });
  const azimuth = sun(rise, false).azimuthDeg;
  const at = (t: number, refraction: boolean): Point => {
    const p = sun(t, refraction);
    return [
      300 + (p.azimuthDeg - azimuth) * Math.cos(p.altitudeDeg * DEG) * PER_DEG,
      HORIZON - p.altitudeDeg * PER_DEG,
    ];
  };
  const track = (refraction: boolean) =>
    lines([Array.from({ length: 25 }, (_, i) => at(rise + (i - 10) * 120, refraction))]);
  set("ref-seen-path", { d: track(true) });
  set("ref-true-path", { d: track(false) });

  live(["ref-in"], () => {
    const t = rise + Number(input("ref-in").value) * 60;
    const seen = sun(t, true).altitudeDeg;
    const real = sun(t, false).altitudeDeg;
    move("ref-seen", at(t, true));
    move("ref-true", at(t, false));
    const lift = `The air lifts it by ${(seen - real).toFixed(2)}°`;
    const visible = seen + SUN_RADIUS_DEG > -0.005;
    const really = real + SUN_RADIUS_DEG > 0;
    say(
      "ref-out",
      `${time(t)}: ` +
        (!visible
          ? "the sun is not up yet."
          : really
            ? `you see the sun. ${lift}.`
            : `you see the sun, but it is still below the horizon. ${lift}.`),
    );
  });
}

// --- The mountains in front of the sun --------------------------------------------------------

/** The invented ridge: from 0 to 1 over the azimuth. */
function ridge(azimuthDeg: number): number {
  const peak = (center: number, width: number, height: number) =>
    height * Math.max(0, 1 - Math.abs(azimuthDeg - center) / width);
  const rough = 0.03 * Math.sin(azimuthDeg * 1.9) + 0.02 * Math.sin(azimuthDeg * 4.3 + 1);
  const high = Math.max(
    peak(62, 24, 0.72),
    peak(80, 17, 0.86),
    peak(97, 24, 1),
    peak(118, 22, 0.8),
    peak(136, 26, 0.62),
    0.42,
  );
  const ends = clamp((azimuthDeg - 30) / 10, 0, 1) * clamp((160 - azimuthDeg) / 10, 0, 1);
  return clamp(high + rough, 0, 1) * ends;
}

function terrainFigure(core: Almucantar) {
  const x = (az: number) => ((az - 40) / 110) * 720;
  const y = (alt: number) => 350 - alt * 10;
  const profile = (height: number): HorizonProfile => ({
    azimuthStepDeg: 0.25,
    altitudeDeg: Array.from({ length: 1440 }, (_, i) => height * ridge(i / 4)),
    distanceM: Array.from({ length: 1440 }, () => 20_000),
    observerElevationM: 0,
  });
  const flat = profile(0);

  live(["ter-height", "ter-day"], () => {
    const height = Number(input("ter-height").value);
    const start = dayStart(Number(input("ter-day").value));
    const mountains = profile(height);
    const rise = (p: HorizonProfile) =>
      core.terrainEvents(VIENNA, p, start, start + DAY_S).crossings.find((c) => c.rising)!.unixUtc;
    const [early, late] = [rise(flat), rise(mountains)];
    const at = (t: number): Point => {
      const p = core.sunPosition(t, VIENNA);
      return [x(p.azimuthDeg), y(p.altitudeDeg)];
    };
    const path = (from: number, to: number) =>
      lines([Array.from({ length: 25 }, (_, i) => at(from + ((to - from) * i) / 24))]);

    const outline = Array.from({ length: 111 }, (_, i): Point => [
      x(40 + i),
      y(height * ridge(40 + i)),
    ]);
    set("ter-ridge", { d: lines([[[0, 350], ...outline, [720, 350]]]) + "Z" });
    set("ter-hidden", { d: path(early - 600, late) });
    set("ter-seen", { d: path(late, late + 4 * 3600) });
    move("ter-flat", at(early));
    move("ter-sun", at(late));
    // Near the left edge, the time goes to the right side of the disc.
    const left = at(early)[0] > 120;
    $("ter-flat-time").classList.toggle("end", left);
    set("ter-flat-time", { x: left ? -24 : 24 });
    say("ter-flat-time", time(early));
    say("ter-sun-time", time(late));
    const later = Math.round((late - early) / 60);
    const day = dayName.format(start * 1000);
    say(
      "ter-out",
      later < 1
        ? `${day}: the horizon is flat, and the sun appears at ${time(early)}.`
        : `${day}: over a flat horizon, the sun appears at ${time(early)}. Over this ridge, it appears at ${time(late)}, ${duration(late - early)} later.`,
    );
  });
}

// --- The compass and a piece of steel ---------------------------------------------------------

function compassFigure(core: Almucantar) {
  const [CX, CY, R] = [360, 215, 150];
  const unixS = dayStart(MARCH_20) + DAY_S / 2;
  const declination = core.magneticDeclinationDeg(VIENNA, unixS);
  // The field of the Earth in Vienna from the World Magnetic Model of the core, in µT.
  const [HORIZONTAL, DOWN] = [20.92, 44.5];
  const earth = {
    x: HORIZONTAL * Math.sin(declination * DEG),
    y: HORIZONTAL * Math.cos(declination * DEG),
    z: -DOWN,
  };
  const strength = Math.hypot(HORIZONTAL, DOWN);
  /** The field of the steel at 100 units of the drawing, in µT. The value is invented. */
  const STEEL_UT = 16;
  const spoke = (deg: number, r: number): Point => [
    CX + r * Math.sin(deg * DEG),
    CY - r * Math.cos(deg * DEG),
  ];
  const ray = (deg: number) => lines([[spoke(deg, 26), spoke(deg, R)]]);
  set("com-magnetic", { d: ray(declination) });

  const draw = () => {
    const direction = Number(input("com-dir").value);
    // The drawing is wide and low, so the steel stays inside of it.
    const wanted = spoke(direction, Number(input("com-far").value));
    const [sx, sy] = [clamp(wanted[0], 34, 686), clamp(wanted[1], 34, 386)];
    const r = Math.max(60, Math.hypot(sx - CX, sy - CY));
    // The steel is a small magnet along the field of the Earth.
    const e = { x: earth.x / strength, y: earth.y / strength, z: earth.z / strength };
    const to = { x: (sx - CX) / r, y: (CY - sy) / r };
    const along = 3 * (e.x * to.x + e.y * to.y);
    const size = STEEL_UT * (100 / r) ** 3;
    const field = {
      x: earth.x + size * (along * to.x - e.x),
      y: earth.y + size * (along * to.y - e.y),
      z: earth.z - size * e.z,
    };
    const sample = core.headingFromMagnetometer({ w: 1, x: 0, y: 0, z: 0 }, field, VIENNA, unixS);
    // The offset is the true azimuth of the frame, so the north of the app is wrong by its negative.
    const north = -wrap180(sample.offsetDeg);
    const sigma = Math.min(80, Math.sqrt(sample.varianceDeg2));
    move("com-steel", [sx, sy]);
    set("com-north", { d: ray(north) });
    const [a, b] = [spoke(north - sigma, R), spoke(north + sigma, R)];
    set("com-cone", {
      d: `M${CX} ${CY}L${round(a[0])} ${round(a[1])}A${R} ${R} 0 ${sigma > 90 ? 1 : 0} 1 ${round(b[0])} ${round(b[1])}Z`,
    });
    const off = Math.abs(north);
    say(
      "com-out",
      off < 1.5
        ? `The steel is far away. The north of the app is ${off.toFixed(1)}° off, and the app expects an error of about ${Math.round(sigma)}°.`
        : `The steel turns the north of the app by ${Math.round(off)}°. The field does not look like the field of the Earth, so the app now expects an error of about ${Math.round(sigma)}°.`,
    );
  };
  live(["com-far", "com-dir"], draw);
  drag("com-steel", "com-svg", ([px, py]) => {
    input("com-far").value = String(Math.hypot(px - CX, py - CY));
    input("com-dir").value = String(wrap360(Math.atan2(px - CX, CY - py) / DEG));
    draw();
  });
}

// --- Line up ----------------------------------------------------------------------------------

function holdFigure(core: Almucantar) {
  const PER_DEG = 20;
  const [CX, CY, R] = [360, 200, 80];
  const OFF_DEG = 11;
  const unixS = fromWallTime(ZONE, YEAR, 3, 20, 16, 40) / 1000;
  const truth = core.sunPosition(unixS, VIENNA);
  const cos = Math.cos(truth.altitudeDeg * DEG);
  // The sun in the frame of the sensors, which is turned by the error of the compass.
  const frame = {
    azimuthDeg: truth.azimuthDeg - OFF_DEG,
    altitudeDeg: truth.altitudeDeg,
  };
  const perDeg = minutesPerDegree(core, VIENNA, unixS);
  const START: Point = [150, 120];
  const SIGMA_BEFORE_DEG = 15;

  const path = core
    .sunPath(VIENNA, unixS - 4 * 3600, unixS + 2 * 3600, { stepS: 600 })
    .map(({ position: p }): Point => [
      (p.azimuthDeg - truth.azimuthDeg) * cos * PER_DEG,
      (truth.altitudeDeg - p.altitudeDeg) * PER_DEG,
    ]);
  set("hold-path", { d: lines([path]) });

  const hold = new AimHold();
  let entry = new AimEntry("sun");
  let sun: Point = [...START];
  let target: Point | null = null;
  /** The error that the drawing shows. It glides to 0 after the lock, and back after an undo. */
  let shown = OFF_DEG;
  let undone = false;
  let last = 0;
  let visible = false;
  let request = 0;

  const draw = () => {
    move("hold-sky", sun);
    set("hold-app", { transform: `translate(${round(shown * cos * PER_DEG)} 0)` });
    const turn = 2 * Math.PI * R;
    set("hold-ring", { "stroke-dasharray": `${round(turn * hold.progress)} ${round(2 * turn)}` });
    show("hold-cloud", input("hold-hide").checked);
    $<HTMLButtonElement>("hold-undo").disabled = hold.phase !== "locked";
    if (hold.phase === "locked" && hold.result) {
      const error = hold.result.errorDeg.toFixed(1);
      say("hold-title", "Locked");
      say(
        "hold-out",
        `Locked. ${offText(OFF_DEG, "path", perDeg, SIGMA_BEFORE_DEG)}. The app expects an error of ${error}° now.`,
      );
      return;
    }
    const text = aimText({
      kind: "sun",
      name: "the sun",
      phase: hold.phase,
      where: "",
      undone,
      mustLeave: entry.mustLeave,
    });
    say("hold-title", text.title);
    say("hold-out", [text.title, text.text, text.warning].filter(Boolean).join(". ") + ".");
  };

  const step = (nowMs: number) => {
    request = visible ? requestAnimationFrame(step) : 0;
    const now = nowMs / 1000;
    const dt = clamp(now - last, 0, 0.1);
    last = now;
    if (target) {
      const part = reducedMotion.matches ? 1 : 1 - Math.exp(-dt / 0.25);
      sun = [sun[0] + (target[0] - sun[0]) * part, sun[1] + (target[1] - sun[1]) * part];
      if (Math.hypot(target[0] - sun[0], target[1] - sun[1]) < 1) target = null;
    }
    if (hold.phase !== "locked") {
      const center = {
        azimuthDeg: frame.azimuthDeg + (CX - sun[0]) / PER_DEG / cos,
        altitudeDeg: frame.altitudeDeg + (sun[1] - CY) / PER_DEG,
      };
      // The sensors and the camera are never perfectly quiet.
      const seen = input("hold-hide").checked
        ? null
        : { ...frame, azimuthDeg: frame.azimuthDeg + 0.15 * Math.sin(now * 23) };
      hold.update(entry.frame(now, truth, center, seen));
      if (undone && hold.phase === "holding") undone = false;
    }
    const goal = hold.phase === "locked" ? 0 : OFF_DEG;
    // The same glide as in the apps.
    shown = reducedMotion.matches ? goal : shown + (goal - shown) * (1 - Math.exp(-dt / 0.4));
    draw();
  };

  drag("hold-sun", "hold-svg", ([x, y]) => {
    target = null;
    sun = [clamp(x, 40, 680), clamp(y, 60, 330)];
  });
  for (const id of ["hold-aim", "hold-undo"]) $<HTMLButtonElement>(id).disabled = false;
  input("hold-hide").disabled = false;
  $("hold-aim").addEventListener("click", () => {
    if (hold.phase !== "locked") target = [CX, CY];
  });
  $("hold-undo").addEventListener("click", () => {
    hold.reset();
    entry = new AimEntry("sun", true);
    undone = true;
    target = [...START];
  });
  draw();
  // The browser can deliver more than one change at once. The last one is true.
  new IntersectionObserver((changes) => {
    visible = changes[changes.length - 1].isIntersecting;
    if (visible && !request) request = requestAnimationFrame(step);
  }).observe($("hold-svg").closest("figure")!);
}

// --- The spot for a photo ---------------------------------------------------------------------

function spotFigure(core: Almucantar) {
  const PER_KM = 45;
  const STRETCH = 3;
  const [SUMMIT_X, GROUND_Y, SUMMIT_M] = [600, 350, 1000];
  /** Half the width of the disc of the moon. */
  const MOON_RADIUS_DEG = 0.26;
  const INSET_PER_DEG = 46;
  const landmark = { latitudeDeg: 47, longitudeDeg: 11, elevationM: SUMMIT_M };
  /** The height of the summit in degrees, seen from `km` west of it. */
  const summitDeg = (km: number) => {
    const eastDeg = km / (111.195 * Math.cos(47 * DEG));
    const eye = { latitudeDeg: 47, longitudeDeg: 11 - eastDeg, elevationM: 1.6 };
    return core.sight(eye, landmark).direction.altitudeDeg;
  };

  const draw = () => {
    const km = Number(input("spot-km").value);
    const moonDeg = Number(input("spot-moon").value);
    let [near, far] = [1, 20];
    while (far - near > 0.005) {
      const middle = (near + far) / 2;
      if (summitDeg(middle) > moonDeg) near = middle;
      else far = middle;
    }
    const x = SUMMIT_X - km * PER_KM;
    const slope = Math.tan(moonDeg * DEG) * STRETCH;
    const eye: Point = [x, GROUND_Y - 6];
    const end = Math.min(690, x + (eye[1] - 36) / slope);
    const moon: Point = [end, eye[1] - (end - x) * slope];
    move("spot-person", [x, GROUND_Y]);
    set("spot-ray", { d: lines([[eye, moon]]) });
    move("spot-moon-far", moon);
    move("spot-best", [SUMMIT_X - near * PER_KM, GROUND_Y]);

    const above = moonDeg - summitDeg(km);
    move("spot-moon-near", [0, clamp(-above * INSET_PER_DEG, -200, 200)]);
    const walk = Math.abs(km - near);
    const way = walk < 1 ? `${Math.round(walk * 100) * 10} m` : `${walk.toFixed(1)} km`;
    const from = `From ${km.toFixed(1)} km`;
    say(
      "spot-out",
      Math.abs(above) < 0.1
        ? `${from}, the moon sits on the summit. This is the spot.`
        : above > 0
          ? `${from}, the moon is ${above.toFixed(1)}° over the summit. Go ${way} nearer.`
          : above < -MOON_RADIUS_DEG
            ? `${from}, the moon is behind the mountain. Go ${way} back.`
            : `${from}, the mountain hides a part of the moon. Go ${way} back.`,
    );
  };
  live(["spot-km", "spot-moon"], draw);
  drag("spot-person", "spot-svg", ([x]) => {
    input("spot-km").value = String((SUMMIT_X - x) / PER_KM);
    draw();
  });
}

// --- The formulas of the sun and of the air ------------------------------------------------------

const sin = (deg: number) => Math.sin(deg * DEG);
const cos = (deg: number) => Math.cos(deg * DEG);
const J2000_S = 946_728_000;

/** The steps of noaa_model.cpp, with their values in between. All angles are in degrees. */
function sunSteps(unixS: number, observer: Observer) {
  const days = (unixS - J2000_S) / DAY_S;
  const t = days / 36525;
  const mean = wrap360(280.46646 + t * (36000.76983 + t * 0.0003032));
  const m = 357.52911 + t * (35999.05029 - 0.0001537 * t);
  const e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  const center =
    sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
    sin(2 * m) * (0.019993 - 0.000101 * t) +
    sin(3 * m) * 0.000289;
  const omega = 125.04 - 1934.136 * t;
  const longitude = wrap360(mean + center - 0.00569 - 0.00478 * sin(omega));
  const tilt =
    23 +
    (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60 +
    0.00256 * cos(omega);
  const declination = Math.asin(sin(tilt) * sin(longitude)) / DEG;
  const y = Math.tan((tilt / 2) * DEG) ** 2;
  // The equation of time in degrees, in the part of the tilt and the part of the orbit. The small
  // mixed term goes to the orbit, because it is zero for a circle.
  const fromTilt = (y * sin(2 * mean) - 0.5 * y * y * sin(4 * mean)) / DEG;
  const fromOrbit =
    (-2 * e * sin(m) + 4 * e * y * sin(m) * cos(2 * mean) - 1.25 * e * e * sin(2 * m)) / DEG;
  const secondsOfDay = unixS - DAY_S * Math.floor(unixS / DAY_S);
  const hourAngle = wrap180(
    secondsOfDay / 240 - 180 + fromTilt + fromOrbit + observer.longitudeDeg,
  );
  const lat = observer.latitudeDeg;
  const east = -cos(declination) * sin(hourAngle);
  const north = sin(declination) * cos(lat) - cos(declination) * cos(hourAngle) * sin(lat);
  const up = sin(declination) * sin(lat) + cos(declination) * cos(hourAngle) * cos(lat);
  return {
    days,
    longitude,
    declination,
    fromTilt,
    fromOrbit,
    hourAngle,
    /** The distance to the sun in astronomical units, and the angle from the nearest point. */
    distance: (1 - e * e) / (1 + e * cos(m + center)),
    azimuthDeg: wrap360(Math.atan2(east, north) / DEG),
    altitudeDeg: Math.atan2(up, Math.hypot(east, north)) / DEG,
  };
}

/** The refraction in degrees for a height without air, as in refraction.cpp. */
function refraction(airlessDeg: number, pressureHpa = 1010, temperatureC = 10): number {
  const h = Math.max(airlessDeg, -1);
  const r = 1.02 / Math.tan((h + 10.3 / (h + 5.11)) * DEG) / 60;
  return Math.max(0, r * (pressureHpa / 1010) * (283 / (273 + temperatureC)));
}

/** The height without air for a height that the observer sees. */
function airless(seenDeg: number, pressureHpa?: number, temperatureC?: number): number {
  let [low, high] = [seenDeg - 1.5, seenDeg];
  for (let i = 0; i < 40; i++) {
    const middle = (low + high) / 2;
    if (middle + refraction(middle, pressureHpa, temperatureC) > seenDeg) high = middle;
    else low = middle;
  }
  return (low + high) / 2;
}

const noonOf = (day: number) => dayStart(day) + DAY_S / 2;
const dayOf = (day: number) => dayName.format(noonOf(day) * 1000);
const side = (deg: number) => (deg < 0 ? "south" : "north");
const svgText = (x: number, y: number, text: string, type = "soft mid") =>
  '<text class="' + type + '" x="' + x + '" y="' + y + '">' + text + "</text>";

// --- The five steps ------------------------------------------------------------------------------

function stepsFigure(core: Almucantar) {
  live(["calc-day", "calc-time", "calc-lat"], () => {
    const minute = Number(input("calc-time").value);
    const latitudeDeg = Number(input("calc-lat").value);
    const observer = { latitudeDeg, longitudeDeg: VIENNA.longitudeDeg };
    const day = Number(input("calc-day").value);
    const unixS = fromWallTime(ZONE, YEAR, 1, day, Math.floor(minute / 60), minute % 60) / 1000;
    const s = sunSteps(unixS, observer);
    const place =
      latitudeDeg === 0
        ? "at the equator"
        : "at " + Math.abs(latitudeDeg) + "° " + side(latitudeDeg);
    say("calc-out", dayName.format(unixS * 1000) + ", " + time(unixS) + ", " + place);
    const row = (name: string, value: string, text: string) => {
      say("calc-value-" + name, value);
      const note = $("calc-value-" + name).nextElementSibling!;
      if (note.textContent !== text) note.textContent = text;
    };
    row("time", s.days.toFixed(2), "days");
    row("orbit", s.longitude.toFixed(1) + "°", "along the circle");
    row("tilt", Math.abs(s.declination).toFixed(2) + "°", side(s.declination) + " of the equator");
    row(
      "turn",
      Math.abs(s.hourAngle).toFixed(1) + "°",
      (s.hourAngle < 0 ? "before" : "after") + " noon",
    );
    row(
      "place",
      Math.abs(s.altitudeDeg).toFixed(1) + "°",
      (s.altitudeDeg < 0 ? "below the horizon" : "high") + ", in the " + compassWord(s.azimuthDeg),
    );
    const c = core.sunPosition(unixS, observer, { refraction: false });
    const off = Math.hypot(
      c.altitudeDeg - s.altitudeDeg,
      wrap180(c.azimuthDeg - s.azimuthDeg) * cos(s.altitudeDeg),
    );
    const there = c.altitudeDeg.toFixed(4) + "° high, azimuth " + c.azimuthDeg.toFixed(4) + "°";
    say(
      "calc-check",
      off < 1e-4
        ? "✓ The core of the apps gives the same: " + there
        : "The core of the apps gives " + there,
    );
  });
}

// --- The orbit -----------------------------------------------------------------------------------

function orbitFigure() {
  const [CX, CY, A, FLAT, SHAPE] = [346, 222, 262, 0.4, 0.06];
  /** The nearest point of the orbit, as the longitude of the sun. */
  const NEAREST = 283.4;
  // The axis leans to the right. So the Earth is on the left in June, when the north leans to the sun.
  const at = (longitude: number): Point => {
    const r = (A * (1 - SHAPE ** 2)) / (1 + SHAPE * cos(longitude - NEAREST));
    return [CX + r * cos(longitude + 90), CY - r * FLAT * sin(longitude + 90)];
  };
  set("orb-path", {
    d: lines([Array.from({ length: 121 }, (_, i) => at(i * 3))]),
  });
  move("orb-sun", [CX, CY]);
  $("orb-marks").innerHTML = [
    [0, "March", 0, -20],
    [90, "June", 0, 80],
    [180, "September", 0, 40],
    [270, "December", 0, 80],
  ]
    .map(([longitude, name, dx, dy]) => {
      const [x, y] = at(Number(longitude));
      return svgText(x + Number(dx), y + Number(dy), String(name));
    })
    .join("");
  live(["orb-day"], () => {
    const day = Number(input("orb-day").value);
    const s = sunSteps(noonOf(day), VIENNA);
    const earth = at(s.longitude);
    const [dx, dy] = [CX - earth[0], CY - earth[1]];
    const far = Math.hypot(dx, dy);
    move("orb-earth", earth);
    set("orb-night", { transform: "rotate(" + round(Math.atan2(-dy, -dx) / DEG) + ")" });
    set("orb-ray", {
      d: lines([
        [
          [CX - (dx / far) * 34, CY - (dy / far) * 34],
          [earth[0] + (dx / far) * 38, earth[1] + (dy / far) * 38],
        ],
      ]),
    });
    const lean =
      Math.abs(s.declination) < 1.5
        ? "no side leans to the sun"
        : "the " + side(s.declination) + " leans to the sun";
    const speed = 29.785 * Math.sqrt(2 / s.distance - 1);
    say(
      "orb-out",
      dayOf(day) +
        ": " +
        lean +
        ". At noon, the sun stands straight above " +
        Math.abs(s.declination).toFixed(1) +
        "° " +
        side(s.declination) +
        ". The Earth is " +
        (s.distance * 149.598).toFixed(1) +
        " million km away and moves at " +
        speed.toFixed(1) +
        " km/s.",
    );
  });
}

// --- The equation of time ------------------------------------------------------------------------

function clockFigure() {
  const x = (day: number) => 70 + ((day - 1) / 364) * 620;
  const y = (min: number) => 200 - min * 9.6;
  const days = Array.from({ length: 74 }, (_, i) => Math.min(365, 1 + i * 5));
  const values = days.map((day) => sunSteps(noonOf(day), VIENNA));
  const curve = (f: (s: (typeof values)[0]) => number) =>
    lines([values.map((s, i): Point => [x(days[i]), y(f(s) * 4)])]);
  $("eot-grid").innerHTML =
    [-15, 0, 15]
      .map(
        (m) =>
          '<path class="line thin" d="M70 ' +
          y(m) +
          'H690"/>' +
          svgText(58, y(m) + 5, String(Math.abs(m)), "soft end"),
      )
      .join("") +
    svgText(70, 34, "minutes early", "soft") +
    svgText(690, 376, "minutes late", "soft end") +
    ["Jan", "Apr", "Jul", "Oct"]
      .map((name, i) => svgText(x([1, 91, 182, 274][i]) + 14, 404, name))
      .join("");
  set("eot-orbit", { d: curve((s) => s.fromOrbit) });
  set("eot-tilt", { d: curve((s) => s.fromTilt) });
  set("eot-sum", { d: curve((s) => s.fromOrbit + s.fromTilt) });
  live(["eot-day"], () => {
    const day = Number(input("eot-day").value);
    const s = sunSteps(noonOf(day), VIENNA);
    const min = (s.fromOrbit + s.fromTilt) * 4;
    move("eot-dot", [x(day), y(min)]);
    set("eot-line", { d: "M" + round(x(day)) + " 46V350" });
    const all = Math.round(Math.abs(min) * 60);
    const size = Math.floor(all / 60) + " min " + (all % 60) + " s";
    say(
      "eot-out",
      dayOf(day) +
        ": the sun " +
        (all < 20 ? "and the clock agree." : "is " + size + (min > 0 ? " early." : " late.")),
    );
  });
}

// --- A ray through the air -----------------------------------------------------------------------

function rayFigure() {
  const [EX, EY, GLOBE, AIR] = [190, 330, 900, 92];
  const STRONGER = 25;
  const height = (p: Point) => Math.hypot(p[0] - EX, p[1] - (EY + GLOBE)) - GLOBE;
  const ring = (r: number, fill: string) =>
    '<circle cx="' + EX + '" cy="' + (EY + GLOBE) + '" r="' + r + '" ' + fill + "/>";
  $("ray-air").innerHTML =
    [1, 0.75, 0.52, 0.32, 0.15]
      .map((part) => ring(GLOBE + AIR * part, 'fill="#7fd8ff" opacity="0.1"'))
      .join("") +
    ring(GLOBE, 'class="ground"') +
    svgText(30, 268, "air", "soft");
  move("ray-eye", [EX, EY]);
  const EYE: Point = [EX, EY - 21];
  const go = (p: Point, deg: number, far: number): Point => [
    p[0] + far * cos(deg),
    p[1] - far * sin(deg),
  ];

  live(["ray-in"], () => {
    const seen = Number(input("ray-in").value);
    const lift = seen - airless(seen);
    const far = Math.min(470 / Math.max(0.01, cos(seen)), 262 / Math.max(0.01, sin(seen)));
    // The ray bends in proportion to the density of the air at each step.
    const STEP = 4;
    const count = Math.ceil(far / STEP);
    const weights: number[] = [];
    let p = EYE;
    for (let i = 0; i < count; i++) {
      const h = height(p);
      weights.push(h < AIR ? Math.exp((-3 * h) / AIR) : 0);
      p = go(p, seen, STEP);
    }
    const total = weights.reduce((a, b) => a + b, 0);
    const ray: Point[] = [EYE];
    let angle = seen;
    for (const weight of weights) {
      angle -= (lift * STRONGER * weight) / total;
      ray.push(go(ray[ray.length - 1], angle, STEP));
    }
    set("ray-light", { d: lines([ray]) });
    set("ray-seen", { d: lines([[EYE, go(EYE, seen, count * STEP)]]) });
    move("ray-sun", go(EYE, seen, count * STEP));
    move("ray-true", ray[ray.length - 1]);
    const where =
      seen === 0 ? "on the horizon" : seen === 90 ? "straight above you" : "at " + seen + "°";
    const widths = lift / (2 * SUN_RADIUS_DEG);
    say(
      "ray-out",
      "You see the sun " +
        where +
        ". " +
        (lift < 0.0005
          ? "Here the air does not lift it."
          : "The air lifts it by " +
            lift.toFixed(lift < 0.1 ? 3 : 2) +
            "°, " +
            (widths > 0.95
              ? "more than its own width."
              : widths < 0.1
                ? "which you cannot notice."
                : Math.round(widths * 100) + " % of its width.")),
    );
  });
}

// --- How much the air bends the light ------------------------------------------------------------

function airFigure() {
  const x = (h: number) => 70 + h * 31;
  const y = (arcmin: number) => 360 - arcmin * 6.6;
  const curve = (p?: number, t?: number) =>
    lines([
      Array.from({ length: 101 }, (_, i): Point => {
        const h = 20 * (i / 100) ** 2;
        return [x(h), y((h - airless(h, p, t)) * 60)];
      }),
    ]);
  $("cur-grid").innerHTML =
    [0, 15, 30, 45]
      .map(
        (m) =>
          '<path class="line thin" d="M70 ' +
          y(m) +
          'H690"/>' +
          svgText(58, y(m) + 5, m + "′", "soft end"),
      )
      .join("") +
    '<path class="line sky dash" d="M70 ' +
    y(32) +
    'H690"/>' +
    svgText(690, y(32) - 10, "the width of the sun", "c-sky end") +
    [0, 5, 10, 15, 20].map((h) => svgText(x(h), 388, h + "°")).join("");
  set("cur-standard", { d: curve() });
  live(["cur-h", "cur-t", "cur-p"], () => {
    const h = Number(input("cur-h").value);
    const t = Number(input("cur-t").value);
    const p = Number(input("cur-p").value);
    const lift = h - airless(h, p, t);
    const standard = h - airless(h);
    set("cur-line", { d: curve(p, t) });
    move("cur-dot", [x(h), y(lift * 60)]);
    set("cur-mark", { d: "M" + round(x(h)) + " 360V" + round(y(lift * 60)) });
    const change = Math.round((lift / standard - 1) * 100);
    const compare =
      p === 1010 && t === 10
        ? "This is the standard air."
        : "That is " +
          (change === 0
            ? "the same as"
            : Math.abs(change) + " % " + (change > 0 ? "more" : "less") + " than") +
          " in the standard air.";
    say(
      "cur-out",
      (h === 0 ? "At the horizon" : "At " + h.toFixed(1) + "°") +
        ", the air lifts the sun by " +
        (lift * 60).toFixed(1) +
        "′, that is " +
        lift.toFixed(2) +
        "°. " +
        compare,
    );
  });
}

// --- The flat sun --------------------------------------------------------------------------------

function flatFigure() {
  const PER_DEG = 520;
  const CX = 270;
  const WIDTH = 2 * SUN_RADIUS_DEG;
  live(["flat-in"], () => {
    const bottom = Number(input("flat-in").value);
    const low = airless(bottom);
    const middle = low + SUN_RADIUS_DEG;
    const seen = (h: number) => h + refraction(h);
    const top = seen(low + WIDTH);
    const center = (bottom + top) / 2;
    // The horizon stays in the drawing as long as it can. Then the drawing follows the sun.
    const y = (h: number) => 210 - (h - center) * PER_DEG;
    const turn = Array.from({ length: 73 }, (_, i) => i * 5);
    const r = SUN_RADIUS_DEG;
    const disc = turn.map((a): Point => [CX + r * cos(a) * PER_DEG, y(seen(middle + r * sin(a)))]);
    const circle = turn.map((a): Point => [CX + r * cos(a) * PER_DEG, 210 - r * sin(a) * PER_DEG]);
    set("flat-disc", { d: lines([disc]) + "Z" });
    set("flat-round", { d: lines([circle]) + "Z" });
    const ground = Math.min(421, y(0));
    set("flat-ground", { d: "M0 " + round(ground) + "H720V420H0Z" });
    const part = Math.round(((top - bottom) / WIDTH) * 100);
    say("flat-height", part + " %");
    say(
      "flat-out",
      (bottom === 0
        ? "The lower edge touches the horizon."
        : "The lower edge is " + bottom.toFixed(1) + "° high.") +
        (part >= 99
          ? " The sun looks round."
          : " The sun is only " + part + " % as high as it is wide."),
    );
  });
}

// --- The moon ------------------------------------------------------------------------------------

function moonFigure(core: Almucantar) {
  const R = 112;
  // The same stars at each visit: a simple sequence that looks random.
  $("moon-stars").innerHTML = Array.from({ length: 46 }, (_, i) => {
    const [sx, sy] = [(i * 157.3) % 720, (i * i * 37.7 + i * 91) % 420];
    // No star behind the text.
    if (sx > 410 && sx < 600) return "";
    return (
      '<circle cx="' +
      round(sx) +
      '" cy="' +
      round(sy) +
      '" r="' +
      (i % 5 ? 1 : 1.8) +
      '" fill="#f1f4fa" opacity="0.5"/>'
    );
  }).join("");
  live(["moon-day"], () => {
    const day = 60 + Number(input("moon-day").value);
    const unixS = dayStart(day) + 21 * 3600;
    const lit = core.moonIlluminatedFraction(unixS);
    const growing = core.moonIlluminatedFraction(unixS + 3600) > lit;
    const edge = R * Math.abs(1 - 2 * lit);
    set("moon-light", {
      d:
        "M0 " +
        -R +
        "A" +
        R +
        " " +
        R +
        " 0 0 1 0 " +
        R +
        "A" +
        round(edge) +
        " " +
        R +
        " 0 0 " +
        (lit < 0.5 ? 0 : 1) +
        " 0 " +
        -R +
        "Z",
      transform: growing ? "scale(1 1)" : "scale(-1 1)",
    });
    const highest = Math.max(
      ...Array.from(
        { length: 145 },
        (_, i) => core.moonPosition(dayStart(day) + i * 600, VIENNA).altitudeDeg,
      ),
    );
    say("moon-date", dayOf(day));
    say("moon-part", Math.round(lit * 100) + " %");
    say("moon-high", Math.round(highest) + "° high");
    const phase =
      lit > 0.985
        ? "full moon"
        : lit < 0.015
          ? "new moon"
          : growing
            ? "the moon is growing"
            : "the moon is shrinking";
    say("moon-out", dayOf(day) + ": " + phase + ".");
  });
}

// --- Start ---------------------------------------------------------------------------------------

// On a narrow screen the menu is a row that scrolls. The current topic must be visible.
const current = document.querySelector<HTMLElement>(".side [aria-current]");
if (current) current.parentElement!.scrollLeft = current.offsetLeft - 20;

if (document.querySelector(".fig"))
  load().then(
    (core) => {
      // Each page has some of the figures. A figure runs if its first control is there.
      const figures: Record<string, (core: Almucantar) => void> = {
        "err-in": errorFigure,
        "calc-day": stepsFigure,
        "orb-day": orbitFigure,
        "eot-day": clockFigure,
        "dome-day": domeFigure,
        "ray-in": rayFigure,
        "cur-h": airFigure,
        "flat-in": flatFigure,
        "ref-in": refractionFigure,
        "moon-day": moonFigure,
        "ter-day": terrainFigure,
        "com-far": compassFigure,
        "hold-aim": holdFigure,
        "spot-km": spotFigure,
      };
      for (const [control, draw] of Object.entries(figures)) if ($(control)) draw(core);
      document.documentElement.dataset.figures = "live";
    },
    (error: unknown) => console.error("The figures stay as pictures:", error),
  );
