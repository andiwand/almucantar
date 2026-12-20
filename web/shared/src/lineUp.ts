// "Line up": the screen of the new alignment. The user puts a known object into the ring and holds
// the phone still (aimHold.ts), or drags the terrain line onto the real ridge. The app picks the
// target (targets.ts). The app draws the sky below this screen and calls frame() for each frame.

import type { Almucantar, HorizonProfile, Horizontal, Observer, View } from "@almucantar/core";
import { AimHold, RING_DEG } from "./aimHold";
import { AimEntry } from "./aimEntry";
import {
  MAX_LANDMARK_ALTITUDE_DEG,
  aimText,
  landmarkErrorDeg,
  offText,
  ridgeErrorDeg,
} from "./aimText";
import { angleBetweenDeg, compassWord, fistsUp, wrap180, wrap360 } from "./angles";
import type { Heading } from "./heading";
import { icon } from "./icons";
import { setupLandmarkMap } from "./landmarkMap";
import type { Landmark } from "./landmarkMap";
import { towardSun } from "./moon";
import type { CameraView } from "./sensors";
import { findBlobs, nextTrack } from "./sunTrack";
import type { SunCandidate, SunTrack } from "./sunTrack";
import { availableTargets, nextTarget, pickStar } from "./targets";
import type { BrightObject, TargetKind } from "./targets";
import { terrainLine } from "./terrainLine";

export const LINE_UP_HTML = `
<section id="line-up" class="hidden" role="dialog" aria-label="Line up the compass" tabindex="-1">
  <canvas id="line-up-canvas"></canvas>
  <div class="top-bar"><span></span>
    <button id="line-up-close" class="round" aria-label="Close">${icon("close")}</button></div>
  <div id="line-up-message" class="glass" role="status"><b id="line-up-title"></b><span id="line-up-text"></span><span id="line-up-warning"></span></div>
  <div id="line-up-buttons">
    <button id="line-up-other" class="wide"></button>
    <button id="line-up-main" class="wide primary"></button>
  </div>
</section>
<section id="landmark" class="hidden" role="dialog" aria-label="Pick a landmark" tabindex="-1">
  <canvas id="landmark-map" role="img" aria-label="The map: tap the landmark"></canvas>
  <div class="top-bar">
    <input id="landmark-search" class="field" type="search" placeholder="A town that you can see" autocomplete="off" aria-label="Search a town" />
    <button id="landmark-close" class="round" aria-label="Close">${icon("close")}</button></div>
  <div id="landmark-results" class="list glass hidden"></div>
  <div id="landmark-zoom"><button id="landmark-in" class="round" aria-label="Zoom in">+</button><button id="landmark-out" class="round" aria-label="Zoom out">−</button></div>
  <p id="landmark-hint" class="glass"></p>
</section>`;

export interface LineUpDeps {
  almucantar: Pick<
    Almucantar,
    | "sunPosition"
    | "moonPosition"
    | "moonIlluminatedFraction"
    | "project"
    | "projectLine"
    | "unproject"
    | "terrainAltitudeDeg"
    | "sight"
  >;
  heading: Heading;
  camera: CameraView;
  video: HTMLVideoElement;
  baseMapUrl: string;
  observer(): Observer;
  hasPlace(): boolean;
  /** The error of the place, in meters. */
  placeErrorM(): number;
  /** The bright stars and planets at a time, as far as the app has them. */
  bright(unixS: number): BrightObject[];
  terrain(): HorizonProfile | null;
  /** Asks for the place. */
  openPlace(): void;
  /** The app goes to the real sky of now, and back after the screen closes. */
  onOpen(): void;
  onClose(): void;
  /** What was off, in the text of the result. */
  word: "path" | "sky";
  /** The minutes of the sun for one degree; without it, the result is in degrees only. */
  minutesPerDegree?(): number | null;
}

export interface LineUp {
  readonly active: boolean;
  readonly target: TargetKind | null;
  /** A change of the heading while the user drags the ridge. The view adds it. */
  readonly extraOffsetDeg: number;
  open(): Promise<void>;
  close(): void;
  frame(view: View): void;
}

/** The finger moves this much farther than the ridge, so the ridge is easy to place. */
const RIDGE_GEAR = 4;
/** The text after an undo stays for this time. */
const UNDONE_S = 4;
/** The width of the small copy of the camera image for the detection. */
const DETECT_WIDTH = 160;
const DETECT_EVERY_S = 0.06;
/** The search for the sun or the moon goes this far from the middle of the ring. */
const SEARCH_DEG = 1.5 * RING_DEG;

const DEG = Math.PI / 180;

export function setupLineUp(deps: LineUpDeps): LineUp {
  const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
  const core = deps.almucantar;
  const panel = $("line-up");
  const canvas = $<HTMLCanvasElement>("line-up-canvas");
  const ctx = canvas.getContext("2d")!;
  const mainButton = $<HTMLButtonElement>("line-up-main");
  const otherButton = $<HTMLButtonElement>("line-up-other");
  const hold = new AimHold();

  let active = false;
  /** True until the camera starts or fails: the text explains the question of the browser. */
  let starting = false;
  let target: TargetKind | null = null;
  let star: string | null = null;
  let landmark: Landmark | null = null;
  let entry = new AimEntry(null);
  let ridgeDeg = 0;
  /** The text of the result, or null before the lock. */
  let locked: string | null = null;
  /** The time of the last undo, while its text shows. */
  let undoneS: number | null = null;
  /** The start of the sensors that the hold belongs to. */
  let epoch = 0;
  let session = 0;
  let cameraBefore = false;
  let track: SunTrack | null = null;
  let detectedS = 0;
  let opener: HTMLElement | null = null;
  let lastView: View | null = null;

  const now = () => Date.now() / 1000;
  const detects = () => target === "sun" || target === "moon";

  const landmarkMap = setupLandmarkMap({
    baseMapUrl: deps.baseMapUrl,
    observer: deps.observer,
    errorM: deps.placeErrorM,
    onPick: (picked) => {
      landmark = picked;
      again();
      refresh();
      panel.focus?.({ preventScroll: true });
    },
    onCancel: () => panel.focus?.({ preventScroll: true }),
  });

  let available: { atS: number; list: TargetKind[] } | null = null;
  function targets(): TargetKind[] {
    const t = now();
    // The sky changes slowly, so once per second is enough.
    if (available && Math.abs(t - available.atS) < 1) return available.list;
    const at = deps.observer();
    const list = availableTargets({
      hasPlace: deps.hasPlace(),
      camera: deps.camera.on,
      sun: core.sunPosition(t, at),
      moon: core.moonPosition(t, at),
      moonFraction: core.moonIlluminatedFraction(t),
      bright: deps.bright(t),
      terrain: deps.terrain()?.altitudeDeg ?? null,
      placeErrorM: deps.placeErrorM(),
    });
    available = { atS: t, list };
    return list;
  }

  /** A new attempt with the same target. */
  function again(undone = false) {
    hold.reset();
    track = null;
    locked = null;
    ridgeDeg = 0;
    entry = new AimEntry(target, undone);
    undoneS = undone ? performance.now() / 1000 : null;
    epoch = deps.heading.epoch;
  }

  function choose(next: TargetKind | null) {
    target = next;
    again();
    star =
      next === "star"
        ? (pickStar(deps.bright(now()), core.moonPosition(now(), deps.observer()))?.name ?? null)
        : null;
    if (next === "landmark") {
      landmark = null;
      landmarkMap.open();
    }
    refresh();
  }

  /** The true direction of the target, or null if the app does not know it. */
  function truth(center: Horizontal): Horizontal | null {
    const at = deps.observer();
    switch (target) {
      case "sun":
        return core.sunPosition(now(), at);
      case "moon":
        return core.moonPosition(now(), at);
      case "star":
        return deps.bright(now()).find((b) => b.name === star)?.direction ?? null;
      case "landmark": {
        if (!landmark) return null;
        const site = { ...landmark.at, elevationM: 0 };
        // The map does not give the height of a tower, so only the azimuth counts.
        return {
          azimuthDeg: core.sight({ ...at, elevationM: 0 }, site).direction.azimuthDeg,
          altitudeDeg: center.altitudeDeg,
        };
      }
      default:
        return null;
    }
  }

  function lock(offsetDeg: number, varianceDeg2: number) {
    const before = deps.heading.sigmaDeg;
    const turned = deps.heading.apply({ offsetDeg: wrap360(offsetDeg), varianceDeg2 }, now());
    locked = offText(turned, deps.word, deps.minutesPerDegree?.() ?? null, before);
    ridgeDeg = 0;
    navigator.vibrate?.(40);
    refresh();
    mainButton.focus?.({ preventScroll: true });
  }

  // --- The texts --------------------------------------------------------------------------------

  const targetName = () =>
    ({
      sun: "the sun",
      moon: "the moon",
      star: star ?? "the star",
      ridge: "the ridge",
      landmark: landmark?.name ?? "the landmark",
    })[target ?? "landmark"];

  function message() {
    if (locked !== null) return { title: "Locked", text: locked, warning: "" };
    if (target === "landmark" && !landmark)
      return {
        title: "Pick something you can see",
        text: "A tower or a summit, some kilometers away",
        warning: "",
      };
    return aimText({
      kind: target ?? "landmark",
      name: targetName(),
      phase: hold.phase,
      where: whereIs(),
      undone: undoneS !== null,
      mustLeave: entry.mustLeave,
    });
  }

  /** Where the target is, in words: "two fists up, southeast". */
  function whereIs(): string {
    if (target === "landmark")
      return landmark ? `It is ${landmark.km.toFixed(landmark.km < 10 ? 1 : 0)} km away` : "";
    const d = truth({ azimuthDeg: 0, altitudeDeg: 0 });
    if (!d) return "";
    const words = `${fistsUp(d.altitudeDeg)}, ${compassWord(d.azimuthDeg)}`;
    return words[0].toUpperCase() + words.slice(1);
  }

  let shownText = "";
  function refresh() {
    if (!active || starting) return;
    const { title, text, warning } = message();
    const main =
      locked !== null
        ? "Done"
        : target === "ridge"
          ? "Lock it"
          : target === "landmark" && !landmark
            ? "Choose it on the map"
            : entry.asksForTap
              ? "It's in the ring"
              : "";
    const other =
      locked !== null
        ? "Undo"
        : targets().length > 1
          ? `I can't see ${targetName()}`
          : target === "landmark" && landmark
            ? "Choose another landmark"
            : "";
    const key = [title, text, warning, main, other].join("|");
    if (key === shownText) return;
    shownText = key;
    $("line-up-title").textContent = title;
    $("line-up-text").textContent = text;
    $("line-up-warning").textContent = warning;
    for (const [button, label] of [
      [mainButton, main],
      [otherButton, other],
    ] as const) {
      button.textContent = label;
      button.classList.toggle("hidden", !label);
    }
  }

  // --- The detection ----------------------------------------------------------------------------

  const small = document.createElement?.("canvas") as HTMLCanvasElement | undefined;

  /** The saturated regions of the camera image, as directions with a heading offset of 0. */
  function candidates(view: View): SunCandidate[] {
    const { video } = deps;
    const [w, h] = [view.camera.width, view.camera.height];
    if (!small || !video.videoWidth || !w || !h) return [];
    small.width = DETECT_WIDTH;
    small.height = Math.max(1, Math.round((DETECT_WIDTH * h) / w));
    const c = small.getContext("2d", { willReadFrequently: true })!;
    // The part of the video that shows on the screen (object-fit: cover).
    const scale = Math.max(w / video.videoWidth, h / video.videoHeight);
    const [sw, sh] = [w / scale, h / scale];
    c.drawImage(
      video,
      (video.videoWidth - sw) / 2,
      (video.videoHeight - sh) / 2,
      sw,
      sh,
      0,
      0,
      small.width,
      small.height,
    );
    const { data } = c.getImageData(0, 0, small.width, small.height);
    const k = w / small.width;
    return findBlobs(data, small.width, small.height).map((b) => {
      const direction = core.unproject(view, { x: b.x * k, y: b.y * k });
      const edge = core.unproject(view, { x: (b.x + b.radius) * k, y: b.y * k });
      return { direction, radiusDeg: angleBetweenDeg(direction, edge) };
    });
  }

  /** The search starts at the middle of the ring. It does not use the heading, which can be wrong. */
  function detect(view: View, center: Horizontal, timeS: number): Horizontal | null {
    if (timeS - detectedS >= DETECT_EVERY_S) {
      detectedS = timeS;
      track = nextTrack(track, candidates(view), center, SEARCH_DEG, timeS);
    }
    // A track without a new region stays for a moment for the smoothing, but it is not a sample.
    return track?.shown && timeS - track.lastSeenS < 0.25 ? track.direction : null;
  }

  // --- The frame --------------------------------------------------------------------------------

  function frame(view: View) {
    if (!active) return;
    lastView = view;
    const raw = { ...view, headingOffsetDeg: 0 };
    const { cx, cy } = view.camera;
    const center = core.unproject(raw, { x: cx, y: cy });
    const timeS = performance.now() / 1000;
    // After a new start of the sensors, the old directions are not valid, and there is no undo.
    if (deps.heading.epoch !== epoch) again();
    const direction = truth(center);
    let seen: Horizontal | null = null;
    if (locked === null && target !== "ridge" && direction) {
      if (detects()) seen = detect(raw, center, timeS);
      const observation = entry.frame(timeS, direction, center, seen);
      if (target === "landmark" && Math.abs(center.altitudeDeg) > MAX_LANDMARK_ALTITUDE_DEG)
        observation.plausible = false;
      const phase = hold.update(observation);
      entry.after(timeS, hold.progress);
      if (phase === "locked" && hold.result) {
        const extra =
          target === "landmark" && landmark
            ? landmarkErrorDeg(landmark.errorM, landmark.km * 1000) ** 2
            : 0;
        lock(hold.result.offsetDeg, hold.result.varianceDeg2 + extra);
      }
    }
    if (
      undoneS !== null &&
      !entry.mustLeave &&
      (hold.progress > 0 || ridgeDeg !== 0 || timeS - undoneS > UNDONE_S)
    )
      undoneS = null;
    refresh();
    draw(view, direction, seen);
  }

  function draw(view: View, direction: Horizontal | null, seen: Horizontal | null) {
    const dpr = window.devicePixelRatio || 1;
    const [w, h] = [view.camera.width, view.camera.height];
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr))
      [canvas.width, canvas.height] = [Math.round(w * dpr), Math.round(h * dpr)];
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    if (target === "ridge" && locked === null) return drawRidge(view);
    const { cx, cy, fx } = view.camera;
    const radius = Math.max(34, fx * Math.tan(RING_DEG * DEG) + 14);
    // Where the app thinks that the target is.
    if (
      direction &&
      !seen &&
      target !== "landmark" &&
      deps.heading.sigmaDeg < 60 &&
      locked === null
    ) {
      const p = core.project(view, direction);
      const inside = p.valid && p.point.x > 0 && p.point.x < w && p.point.y > 0 && p.point.y < h;
      if (inside) {
        ctx.strokeStyle = "#7fd8ff";
        ctx.lineWidth = 2;
        circle(p.point.x, p.point.y, 9);
        ctx.stroke();
        if (star) {
          ctx.fillStyle = "#7fd8ff";
          ctx.font = "600 13px system-ui";
          ctx.textAlign = "left";
          ctx.fillText(star, p.point.x + 15, p.point.y + 5);
        }
      }
      if (!inside || Math.hypot(p.point.x - cx, p.point.y - cy) > radius + 70)
        drawArrow(view, direction, radius);
    }
    if (seen) {
      const p = core.project({ ...view, headingOffsetDeg: 0 }, seen);
      if (p.valid) {
        ctx.strokeStyle = "rgba(255, 255, 255, 0.9)";
        ctx.lineWidth = 1.5;
        circle(p.point.x, p.point.y, 15);
        ctx.stroke();
      }
    }
    ctx.shadowColor = "rgba(0, 0, 0, 0.45)";
    ctx.shadowBlur = 5;
    ctx.strokeStyle = "#fff";
    ctx.lineWidth = 3;
    circle(cx, cy, radius);
    ctx.stroke();
    ctx.shadowBlur = 0;
    if (hold.progress > 0) {
      ctx.strokeStyle = "#ffc83d";
      ctx.lineWidth = 7;
      ctx.lineCap = "round";
      ctx.beginPath();
      ctx.arc(cx, cy, radius, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * hold.progress);
      ctx.stroke();
      ctx.lineCap = "butt";
    }
    if (!detects()) {
      ctx.fillStyle = "#fff";
      circle(cx, cy, 2.5);
      ctx.fill();
    }
    if (locked !== null) {
      const [x, y] = [cx + radius * 0.72, cy - radius * 0.72];
      ctx.fillStyle = "#ffc83d";
      circle(x, y, 14);
      ctx.fill();
      ctx.strokeStyle = "#2b1d00";
      ctx.lineWidth = 3;
      ctx.beginPath();
      ctx.moveTo(x - 6, y + 0.5);
      ctx.lineTo(x - 1.5, y + 5);
      ctx.lineTo(x + 6, y - 4);
      ctx.stroke();
    }
  }

  function circle(x: number, y: number, r: number) {
    ctx.beginPath();
    ctx.arc(x, y, r, 0, 2 * Math.PI);
  }

  /** An arrow at the ring that leads to the target, also if it is behind the camera. */
  function drawArrow(view: View, direction: Horizontal, radius: number) {
    const { cx, cy } = view.camera;
    const center = core.unproject(view, { x: cx, y: cy });
    const step = core.project(view, towardSun(center, direction, 3));
    if (!step.valid) return;
    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(Math.atan2(step.point.y - cy, step.point.x - cx));
    ctx.fillStyle = "#fff";
    ctx.shadowColor = "rgba(0, 0, 0, 0.45)";
    ctx.shadowBlur = 5;
    ctx.beginPath();
    ctx.moveTo(radius + 13, -9);
    ctx.lineTo(radius + 34, 0);
    ctx.lineTo(radius + 13, 9);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
  }

  function drawRidge(view: View) {
    const profile = deps.terrain();
    if (!profile) return;
    const line = terrainLine(core, profile);
    for (const [color, width] of [
      ["rgba(90, 45, 0, 0.35)", 7],
      ["#ffc83d", 3.5],
    ] as const) {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      for (const part of core.projectLine(view, line)) {
        ctx.beginPath();
        part.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y)));
        ctx.stroke();
      }
    }
  }

  // --- The input --------------------------------------------------------------------------------

  let dragX: number | null = null;
  canvas.addEventListener("pointerdown", (e) => {
    if (target !== "ridge" || locked !== null) return;
    dragX = e.clientX;
    canvas.setPointerCapture(e.pointerId);
  });
  canvas.addEventListener("pointermove", (e) => {
    if (dragX === null || !lastView) return;
    // With an unknown heading, the ridge must come from far away, so it follows the finger.
    const gear = deps.heading.sigmaDeg > 30 ? 1 : RIDGE_GEAR;
    const degrees = (e.clientX - dragX) / ((lastView.camera.fx * DEG) as number) / gear;
    dragX = e.clientX;
    // A larger offset turns the view to the right, so the sky moves to the left.
    ridgeDeg = wrap180(ridgeDeg - degrees);
  });
  for (const type of ["pointerup", "pointercancel"] as const)
    canvas.addEventListener(type, () => (dragX = null));
  panel.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      e.preventDefault();
      lineUp.close();
    }
    if (target !== "ridge" || locked !== null) return;
    if (e.key === "ArrowLeft") ridgeDeg = wrap180(ridgeDeg + 0.5);
    if (e.key === "ArrowRight") ridgeDeg = wrap180(ridgeDeg - 0.5);
  });

  mainButton.addEventListener("click", () => {
    if (locked !== null) return lineUp.close();
    if (target === "ridge")
      return lock(
        deps.heading.estimate.offsetDeg + ridgeDeg,
        ridgeErrorDeg(deps.placeErrorM()) ** 2,
      );
    if (target === "landmark" && !landmark) return landmarkMap.open();
    hold.reset();
    entry.tap();
    undoneS = null;
    refresh();
    panel.focus?.({ preventScroll: true });
  });
  otherButton.addEventListener("click", () => {
    if (locked !== null) {
      deps.heading.undo(now());
      again(true);
      return refresh();
    }
    if (target === "landmark" && targets().length < 2) return landmarkMap.open();
    choose(nextTarget(targets(), target));
  });
  $("line-up-close").addEventListener("click", () => lineUp.close());

  const lineUp: LineUp = {
    get active() {
      return active;
    },
    get target() {
      return target;
    },
    get extraOffsetDeg() {
      return active && target === "ridge" && locked === null ? ridgeDeg : 0;
    },
    async open() {
      if (active) return;
      if (!deps.hasPlace()) return deps.openPlace();
      active = true;
      starting = true;
      opener = document.activeElement as HTMLElement | null;
      cameraBefore = deps.camera.on;
      shownText = "";
      target = null;
      locked = null;
      available = null;
      const current = ++session;
      deps.onOpen();
      panel.classList.remove("hidden");
      $("line-up-title").textContent = "One moment";
      $("line-up-text").textContent = "Allow the camera to see the real sky";
      $("line-up-warning").textContent = "";
      mainButton.classList.add("hidden");
      otherButton.classList.add("hidden");
      panel.focus?.({ preventScroll: true });
      await deps.camera.start();
      available = null;
      if (!active || current !== session) return;
      starting = false;
      choose(targets()[0] ?? null);
    },
    close() {
      if (!active) return;
      active = false;
      deps.heading.keep();
      panel.classList.add("hidden");
      if (!cameraBefore) deps.camera.stop();
      opener?.focus?.({ preventScroll: true });
      deps.onClose();
    },
    frame,
  };
  return lineUp;
}
