// The hold of the alignment: the user aims at a known object and holds the phone still. The rules
// and the numbers are in design/2026-12-20-implementation.md, section 1, and they are the same on
// Android and iOS. The class is pure: each frame gives it the time and the observation.

import type { Horizontal } from "@almucantar/core";
import { angleBetweenDeg, wrap180, wrap360 } from "./angles";

/** The time of a full hold. */
export const HOLD_S = 1.5;
/** The largest distance of a detected body from the center of the ring. */
export const RING_DEG = 4;
/** Without a detection: the largest distance of the center from the mean of the hold. */
export const STILL_DEG = 1.5;
/** The largest difference of the measured and the true altitude. */
export const ALTITUDE_GATE_DEG = 5;
/** The progress stays for this time after the target is lost. */
export const GRACE_S = 1;
/** After that, a full ring drains in this time. */
export const DRAIN_S = 3;
/** A lock needs this number of samples. */
export const MIN_SAMPLES = 15;
/** A hold with a larger scatter does not lock. */
export const MAX_SCATTER_DEG = 1.5;
/** The error that stays also in a perfect hold, with and without a detection. */
export const DETECTED_FLOOR_DEG = 0.3;
export const AIMED_FLOOR_DEG = 0.7;
/** The longest step of one frame, so a pause does not complete a hold. */
const MAX_STEP_S = 0.1;

const DEG = Math.PI / 180;

export type HoldPhase = "searching" | "holding" | "moving" | "lost" | "wrongHeight" | "locked";

/** What one frame shows. All measured directions have a heading offset of 0. */
export interface HoldObservation {
  timeS: number;
  /** The true direction of the target at this time. */
  truth: Horizontal;
  /** The direction of the center of the ring. */
  center: Horizontal;
  /**
   * The detected body in the camera image. `null`: the app looks for the body and does not see it.
   * `undefined`: the app does not detect this target, so the center of the ring is the measurement.
   */
  detected?: Horizontal | null;
  /** False if the center cannot be the target, so the hold does not start. The default is true. */
  plausible?: boolean;
}

/** The result of a hold: a measurement for the heading filter of the core. */
export interface HoldResult {
  offsetDeg: number;
  varianceDeg2: number;
  /** The error on the sky, in degrees. */
  errorDeg: number;
  scatterDeg: number;
  samples: number;
}

interface Sample {
  offsetDeg: number;
  direction: Horizontal;
  detected: boolean;
}

/** The mean of angles on the circle. */
function circularMean(angles: number[]): number {
  let x = 0;
  let y = 0;
  for (const a of angles) {
    x += Math.cos(a * DEG);
    y += Math.sin(a * DEG);
  }
  return wrap360(Math.atan2(y, x) / DEG);
}

export class AimHold {
  phase: HoldPhase = "searching";
  /** From 0 to 1. */
  progress = 0;
  result: HoldResult | null = null;

  private samples: Sample[] = [];
  private lastS: number | null = null;
  private goodS = -Infinity;
  /** True after a hold with too much scatter, until the ring is empty. */
  private draining = false;

  reset(): void {
    this.phase = "searching";
    this.progress = 0;
    this.result = null;
    this.samples = [];
    this.lastS = null;
    this.goodS = -Infinity;
    this.draining = false;
  }

  /** The measured offsets of the hold, relative to their mean: the dots in the ring. */
  scatter(): number[] {
    if (!this.samples.length) return [];
    const mean = circularMean(this.samples.map((s) => s.offsetDeg));
    return this.samples.map((s) => wrap180(s.offsetDeg - mean));
  }

  update(o: HoldObservation): HoldPhase {
    if (this.phase === "locked") return this.phase;
    const dt = this.lastS === null ? 0 : Math.min(MAX_STEP_S, Math.max(0, o.timeS - this.lastS));
    this.lastS = o.timeS;
    const problem = this.problemOf(o);
    if (problem || this.draining) {
      this.wait(o.timeS, dt);
      this.phase = problem ?? "moving";
      return this.phase;
    }
    const measured = o.detected ?? o.center;
    this.goodS = o.timeS;
    this.samples.push({
      offsetDeg: wrap360(o.truth.azimuthDeg - measured.azimuthDeg),
      direction: measured,
      detected: o.detected !== undefined,
    });
    this.progress = Math.min(1, this.progress + dt / HOLD_S);
    this.phase = "holding";
    // The sum of the steps can stop just below 1.
    if (this.progress >= 1 - 1e-9 && this.samples.length >= MIN_SAMPLES)
      this.finish(o.truth.altitudeDeg);
    return this.phase;
  }

  /** The reason why this frame does not count, or null. */
  private problemOf(o: HoldObservation): HoldPhase | null {
    const away = this.progress > 0 ? "lost" : "searching";
    if (o.detected === null || o.plausible === false) return away;
    const measured = o.detected ?? o.center;
    if (o.detected && angleBetweenDeg(o.detected, o.center) > RING_DEG) return away;
    if (Math.abs(measured.altitudeDeg - o.truth.altitudeDeg) > ALTITUDE_GATE_DEG)
      return "wrongHeight";
    if (o.detected === undefined && this.samples.length) {
      const n = this.samples.length;
      const mean = {
        azimuthDeg: circularMean(this.samples.map((s) => s.direction.azimuthDeg)),
        altitudeDeg: this.samples.reduce((sum, s) => sum + s.direction.altitudeDeg, 0) / n,
      };
      if (angleBetweenDeg(mean, o.center) > STILL_DEG) return "moving";
    }
    return null;
  }

  /** The progress stays for a moment, then it drains. An empty ring forgets its samples. */
  private wait(timeS: number, dt: number): void {
    if (this.draining || timeS - this.goodS > GRACE_S)
      this.progress = Math.max(0, this.progress - dt / DRAIN_S);
    if (this.progress === 0) {
      this.samples = [];
      this.draining = false;
    }
  }

  private finish(altitudeDeg: number): void {
    // One sample without a detection is enough for the larger error.
    const detected = this.samples.every((s) => s.detected);
    const offsets = this.samples.map((s) => s.offsetDeg);
    const mean = circularMean(offsets);
    const cos = Math.cos(altitudeDeg * DEG);
    const square = offsets.reduce((sum, v) => sum + wrap180(v - mean) ** 2, 0) / offsets.length;
    const scatterDeg = Math.sqrt(square) * cos;
    if (scatterDeg > MAX_SCATTER_DEG) {
      this.draining = true;
      this.phase = "moving";
      return;
    }
    const errorDeg = Math.hypot(detected ? DETECTED_FLOOR_DEG : AIMED_FLOOR_DEG, scatterDeg);
    this.result = {
      offsetDeg: mean,
      varianceDeg2: (errorDeg / cos) ** 2,
      errorDeg,
      scatterDeg,
      samples: offsets.length,
    };
    this.phase = "locked";
  }
}
