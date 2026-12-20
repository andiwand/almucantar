// The live view of a shot: the real sky behind the plan, with the path of the subject, the place
// where it meets the landmark, and the time until then. The compass button lines the view up.

import type { Almucantar, Horizontal, Observer, View } from "@almucantar/core";
import { setupCompassButton } from "@almucantar/web-shared/compassButton";
import { Heading } from "@almucantar/web-shared/heading";
import { setupLineUp } from "@almucantar/web-shared/lineUp";
import type { LineUp } from "@almucantar/web-shared/lineUp";
import { showMessage } from "@almucantar/web-shared/message";
import { towardSun } from "@almucantar/web-shared/moon";
import { screenAngleDeg, screenRotation, upright } from "@almucantar/web-shared/orientation";
import { css, skyColors } from "@almucantar/web-shared/panorama";
import { placeErrorM } from "@almucantar/web-shared/place";
import { CameraView, Sensors } from "@almucantar/web-shared/sensors";
import { PLANETS } from "@almucantar/web-shared/stars";
import { terrainLine } from "@almucantar/web-shared/terrainLine";
import type { Horizon } from "./horizon";
import { LightStrip } from "./lightStrip";
import { subjectOf } from "./search";
import type { Shot } from "./search";
import { inSentence, theSubject } from "./words";

export interface LiveDeps {
  almucantar: Almucantar;
  baseMapUrl: string;
  /** Where the phone is, if the app knows it, else null. */
  here(): Observer | null;
  /** The error of that location, in meters. */
  accuracyM(): number;
  /** Asks for the location. Returns false without one. */
  askLocation(): Promise<boolean>;
  near(shot: Shot): boolean;
  format(unixS: number, at: Observer, parts: "date" | "time"): string;
  fovDeg(): number;
}

/** "24 min", "5 h", or "12 days" until a time, or how long ago it was. */
export function untilText(seconds: number): { value: string; past: boolean } {
  const s = Math.abs(seconds);
  const past = seconds < -60;
  if (s < 60) return { value: "Now", past: false };
  if (s < 5400) return { value: `${Math.round(s / 60)} min`, past };
  if (s < 36 * 3600) return { value: `${Math.round(s / 3600)} h`, past };
  return { value: `${Math.round(s / 86_400)} days`, past };
}

export interface Live {
  show(shot: Shot, horizon: Horizon): void;
  hide(): void;
  startSensors(): Promise<void>;
}

export function setupLive(deps: LiveDeps): Live {
  const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
  const core = deps.almucantar;
  const canvas = $<HTMLCanvasElement>("sky");
  const ctx = canvas.getContext("2d")!;
  const heading = new Heading(core);
  let current: { shot: Shot; horizon: Horizon } | null = null;
  // The spot of the shot is not the place of the phone: without a location, the declination is not
  // known, and the alignment asks for the location.
  const sensors = new Sensors((source) => heading.start(source, deps.here(), Date.now() / 1000));
  const camera = new CameraView($<HTMLVideoElement>("camera"), () => {
    $("camera-button").setAttribute("aria-pressed", String(camera.on));
  });

  /** The selected time, or null for now. */
  let selected: number | null = null;
  let paused: number | null = null;
  let look = { azimuth: 0, pitch: 0 };
  let strip: LightStrip | null = null;

  const inRange = (t: number) =>
    !!current && t >= current.shot.pathStartUtc && t <= current.shot.pathEndUtc;
  const time = () => selected ?? Date.now() / 1000;

  const lineUp: LineUp = setupLineUp({
    almucantar: core,
    heading,
    camera,
    video: $<HTMLVideoElement>("camera"),
    baseMapUrl: deps.baseMapUrl,
    observer: () => deps.here()!,
    hasPlace: () => deps.here() !== null,
    placeErrorM: () => placeErrorM({ accuracyM: deps.accuracyM() }),
    word: "sky",
    bright: (t) =>
      PLANETS.map((p) => ({
        name: p.name,
        mag: core.planetMagnitude(p.planet, t),
        direction: core.planetPosition(p.planet, t, deps.here()!),
      })),
    // The terrain is the one of the spot, so it fits only there.
    terrain: () => (current && deps.near(current.shot) ? current.horizon.skyline : null),
    openPlace: () =>
      void deps.askLocation().then((found) => {
        if (!current) return;
        if (!found) return showMessage("To line up, the app needs the location of this phone.");
        takePlace();
        void lineUp.open();
      }),
    onOpen: () => {
      paused = selected;
      selected = null;
      document.body.classList.add("lining-up");
    },
    onClose: () => {
      selected = paused;
      document.body.classList.remove("lining-up");
    },
  });
  const compass = setupCompassButton(sensors, heading, {
    lineUp: () => {
      takePlace();
      void lineUp.open();
    },
    start: () => void startSensors(),
  });

  /** The declination of the place of the phone. */
  function takePlace() {
    const at = deps.here();
    if (at) heading.move(at, Date.now() / 1000);
  }

  async function startSensors() {
    if (!(await sensors.start()))
      showMessage("The motion sensors are not allowed. Drag to look around.");
  }

  $("camera-button").addEventListener("click", async () => {
    if (camera.on) return camera.stop();
    if (!(await camera.start())) showMessage("The camera is not available.");
  });
  $("live-now").addEventListener("click", () => (selected = null));

  let dragging: { x: number; y: number } | null = null;
  canvas.addEventListener("pointerdown", (e) => {
    dragging = { x: e.clientX, y: e.clientY };
    canvas.setPointerCapture(e.pointerId);
  });
  canvas.addEventListener("pointermove", (e) => {
    if (!dragging || sensors.active) return;
    turn(-(e.clientX - dragging.x) * 0.12, (e.clientY - dragging.y) * 0.12);
    dragging = { x: e.clientX, y: e.clientY };
  });
  for (const type of ["pointerup", "pointercancel"] as const)
    canvas.addEventListener(type, () => (dragging = null));
  canvas.addEventListener("keydown", (e) => {
    const step = { ArrowLeft: [-5, 0], ArrowRight: [5, 0], ArrowUp: [0, 5], ArrowDown: [0, -5] }[
      e.key
    ];
    if (!step || sensors.active) return;
    e.preventDefault();
    turn(step[0], step[1]);
  });
  function turn(azimuth: number, pitch: number) {
    look = {
      azimuth: (look.azimuth + azimuth + 360) % 360,
      pitch: Math.max(-80, Math.min(80, look.pitch + pitch)),
    };
  }

  function currentView(): View {
    const [width, height] = [canvas.clientWidth, canvas.clientHeight];
    const q = sensors.deviceToEnu;
    const fov = camera.on ? deps.fovDeg() : width < height ? 50 : 80;
    return {
      deviceToEnu: q ?? upright(look.azimuth, look.pitch),
      screenRotation: q ? screenRotation(screenAngleDeg()) : 0,
      headingOffsetDeg: q ? heading.estimate.offsetDeg + lineUp.extraOffsetDeg : 0,
      camera: core.cameraFromFov(width, height, fov),
    };
  }

  function stroke(view: View, line: Horizontal[], color: string, width: number, dash: number[]) {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.setLineDash(dash);
    for (const part of core.projectLine(view, line)) {
      ctx.beginPath();
      part.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
      ctx.stroke();
    }
    ctx.setLineDash([]);
  }

  function drawTerrain(view: View, horizon: Horizon, w: number, h: number) {
    const line = terrainLine(core, horizon.skyline);
    if (!camera.on) {
      // The ground below the skyline, in steps of half a degree around the view.
      const center = core.unproject(view, { x: view.camera.cx, y: view.camera.cy });
      const steps = line.length - 1;
      const middle = Math.round((center.azimuthDeg / 360) * steps) || 0;
      ctx.fillStyle = "#40344f";
      ctx.beginPath();
      for (let i = middle - 150; i < middle + 150; i++) {
        const [a, b] = [line[(i + steps) % steps], line[(i + 1 + steps) % steps]];
        const corners = [a, b, { ...b, altitudeDeg: -35 }, { ...a, altitudeDeg: -35 }].map((h) =>
          core.project(view, h),
        );
        if (!corners.every((c) => c.valid)) continue;
        corners.forEach((c, i) =>
          i ? ctx.lineTo(c.point.x, c.point.y) : ctx.moveTo(c.point.x, c.point.y),
        );
        ctx.closePath();
      }
      ctx.fill();
      const shade = ctx.createLinearGradient(0, h * 0.5, 0, h);
      shade.addColorStop(0, "rgba(20, 12, 30, 0)");
      shade.addColorStop(1, "rgba(20, 12, 30, 0.6)");
      ctx.fillStyle = shade;
      ctx.fillRect(0, h * 0.5, w, h * 0.5);
    }
    if (lineUp.active && lineUp.target === "ridge") return;
    stroke(view, line, "rgba(255, 236, 214, 0.6)", 1.2, []);
  }

  const path = new WeakMap<Shot, Horizontal[]>();
  function pathOf(shot: Shot): Horizontal[] {
    let line = path.get(shot);
    if (!line) {
      line = [];
      const { body } = subjectOf(shot.subject);
      for (let t = shot.pathStartUtc; t <= shot.pathEndUtc; t += 300)
        line.push(core.bodyPosition(body, t, shot.spot));
      path.set(shot, line);
    }
    return line;
  }

  let running = false;
  function frame() {
    running = !!current;
    if (!current) return;
    const { shot, horizon } = current;
    const dpr = window.devicePixelRatio || 1;
    const [w, h] = [canvas.clientWidth, canvas.clientHeight];
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr))
      [canvas.width, canvas.height] = [Math.round(w * dpr), Math.round(h * dpr)];
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const now = Date.now() / 1000;
    heading.predict(now);
    compass.update(null);
    const view = currentView();
    const t = time();
    const s = subjectOf(shot.subject);

    ctx.clearRect(0, 0, w, h);
    if (!camera.on) {
      const sun = core.sunPosition(t, shot.spot, { refraction: false }).altitudeDeg;
      const [top, low] = skyColors(sun);
      const gradient = ctx.createLinearGradient(0, 0, 0, h);
      gradient.addColorStop(0, css(top));
      gradient.addColorStop(0.7, css(low));
      ctx.fillStyle = gradient;
      ctx.fillRect(0, 0, w, h);
    }
    drawTerrain(view, horizon, w, h);
    stroke(view, pathOf(shot), "#fff0da", 2, [1.5, 7]);

    // The subject at the selected time.
    const body = core.bodyPosition(s.body, t, shot.spot);
    const b = core.project(view, body);
    if (b.valid) {
      ctx.strokeStyle = "#fff0da";
      ctx.lineWidth = 1.8;
      ctx.setLineDash([3, 4]);
      ctx.beginPath();
      ctx.arc(b.point.x, b.point.y, 10, 0, 2 * Math.PI);
      ctx.stroke();
      ctx.setLineDash([]);
      ctx.font = "600 13px system-ui";
      ctx.fillStyle = "#fff0da";
      ctx.textAlign = "center";
      ctx.fillText(s.name, b.point.x, b.point.y + 38);
    }

    if (!lineUp.active) showTarget(view, shot, now, w, h);
    lineUp.frame(view);
    if (!lineUp.active) showDock(shot, t);
    requestAnimationFrame(frame);
  }

  /** The place of the shot in the sky, with the time until then. */
  function showTarget(view: View, shot: Shot, now: number, w: number, h: number) {
    const target =
      shot.target?.direction ??
      core.bodyPosition(subjectOf(shot.subject).body, shot.unixUtc, shot.spot);
    const p = core.project(view, target);
    const { cx, cy } = view.camera;
    const inside =
      p.valid && p.point.x > 10 && p.point.x < w - 10 && p.point.y > 60 && p.point.y < h - 20;
    const at = inside ? p.point : { x: cx, y: cy };
    const box = $("countdown");
    const [bw, bh] = [box.offsetWidth, box.offsetHeight];
    const x = Math.min(w - bw - 10, Math.max(10, at.x - bw / 2));
    const y = Math.max(66, at.y - bh - 56);
    box.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
    ctx.strokeStyle = "white";
    ctx.lineWidth = 2.6;
    if (inside) {
      ctx.beginPath();
      ctx.arc(at.x, at.y, 20, 0, 2 * Math.PI);
      ctx.stroke();
      ctx.lineWidth = 1.6;
      ctx.beginPath();
      ctx.moveTo(at.x, at.y - 20);
      ctx.lineTo(at.x, y + bh);
      ctx.stroke();
    } else {
      const center = core.unproject(view, { x: cx, y: cy });
      const step = core.project(view, towardSun(center, target, 3));
      if (step.valid) {
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate(Math.atan2(step.point.y - cy, step.point.x - cx));
        ctx.fillStyle = "white";
        ctx.beginPath();
        ctx.moveTo(8, -10);
        ctx.lineTo(30, 0);
        ctx.lineTo(8, 10);
        ctx.closePath();
        ctx.fill();
        ctx.restore();
      }
    }
    const { value, past } = untilText(shot.unixUtc - now);
    const { id, name } = subjectOf(shot.subject);
    const subject = theSubject(id, name);
    setText("count-value", past ? `${value} ago` : value);
    setText(
      "count-text",
      value === "Now" || past
        ? `${subject.charAt(0).toUpperCase()}${subject.slice(1)} in the frame`
        : `until ${subject} ${shot.target ? `meets ${inSentence(shot.target.name)}` : "is here"}`,
    );
  }

  function showDock(shot: Shot, t: number) {
    setText("live-time", deps.format(t, shot.spot, "time"));
    const where = deps.near(shot) ? "you are at the spot" : "from the spot";
    setText("live-date", `${deps.format(t, shot.spot, "date")}, ${where}`);
    $("live-now").classList.toggle("hidden", selected === null);
    strip?.render(t);
  }

  function setText(id: string, text: string) {
    const element = $(id);
    if (element.textContent !== text) element.textContent = text;
  }

  return {
    startSensors,
    show(shot, horizon) {
      current = { shot, horizon };
      takePlace();
      // The plan is mostly for another day: then the view starts at the time of the shot.
      selected = inRange(Date.now() / 1000) ? null : shot.unixUtc;
      const target = shot.target?.direction ?? shot.body;
      look = { azimuth: target.azimuthDeg, pitch: target.altitudeDeg + 4 };
      const range = {
        startUtc: shot.pathStartUtc,
        endUtc: shot.pathEndUtc,
        markUtc: shot.unixUtc,
        at: shot.spot,
        format: (t: number) => deps.format(t, shot.spot, "time"),
      };
      if (strip) strip.set(range);
      else
        strip = new LightStrip(
          core,
          $<HTMLCanvasElement>("live-strip"),
          range,
          (t) => (selected = t),
        );
      void sensors.start();
      if (shot.subject === "sun")
        showMessage("Never look at the sun through a lens without a solar filter.");
      if (!running) requestAnimationFrame(frame);
      running = true;
    },
    hide() {
      // Also without a shot: a tap starts the sensors before the horizon is ready.
      sensors.stop();
      if (!current) return;
      if (lineUp.active) lineUp.close();
      camera.stop();
      current = null;
    },
  };
}
