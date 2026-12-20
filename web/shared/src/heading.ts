// The heading of the sky views: the angle from the frame of the orientation sensors to true north,
// with its error, and the state of the compass button. A browser gives no raw magnetometer, so the
// estimate has one state (the filter of the core with headingUpdate).

import type { Almucantar, HeadingEstimate, HeadingMeasurement, Observer } from "@almucantar/core";
import { wrap180 } from "./angles";

type Core = Pick<
  Almucantar,
  "headingUpdate" | "headingPredict" | "magneticDeclinationDeg" | "sunPosition"
>;

/** The error of the compass of a browser, in degrees. */
export const COMPASS_SIGMA_DEG = 15;
/** The error of a heading that is not known. */
export const UNKNOWN_SIGMA_DEG = 180;
/** The button turns yellow above the first error, and quiet again below the second one. */
export const UNSURE_DEG = 5;
export const SURE_DEG = 3;
/** With this error or more, the app has no direction. */
export const UNKNOWN_DEG = 90;
/** A measurement that differs by more than this many combined errors shows a wrong heading. */
const WRONG_SIGMAS = 3;

/**
 * The source of the orientation. `compass`: magnetic north. `relative`: the zero direction is
 * arbitrary, so the heading is not known before the user lines up.
 */
export type HeadingSource = "compass" | "relative";

export class Heading {
  estimate: HeadingEstimate = { offsetDeg: 0, varianceDeg2: UNKNOWN_SIGMA_DEG ** 2 };
  source: HeadingSource | null = null;
  /** It changes with each new start of the sensors: an earlier direction is not valid then. */
  epoch = 0;
  private declinationDeg = 0;
  private lastS: number | null = null;
  private before: { estimate: HeadingEstimate; atS: number } | null = null;

  constructor(private readonly core: Core) {}

  get sigmaDeg(): number {
    return Math.sqrt(this.estimate.varianceDeg2);
  }

  /**
   * Starts again, for a new source or a new zero direction. Without a place the declination is not
   * known: it is 0 until `move()`.
   */
  start(source: HeadingSource, observer: Observer | null, unixS: number): void {
    this.source = source;
    this.epoch++;
    this.lastS = unixS;
    this.before = null;
    this.declinationDeg = observer ? this.core.magneticDeclinationDeg(observer, unixS) : 0;
    const sigma = source === "compass" ? COMPASS_SIGMA_DEG : UNKNOWN_SIGMA_DEG;
    this.estimate = {
      offsetDeg: source === "compass" ? this.declinationDeg : 0,
      varianceDeg2: sigma ** 2,
    };
  }

  /** A new place changes only the declination, so an alignment stays. */
  move(observer: Observer, unixS: number): void {
    if (this.source !== "compass") return;
    const next = this.core.magneticDeclinationDeg(observer, unixS);
    const shifted = (e: HeadingEstimate): HeadingEstimate => ({
      ...e,
      offsetDeg: e.offsetDeg + next - this.declinationDeg,
    });
    this.estimate = shifted(this.estimate);
    // undo() gives a heading for the new place.
    if (this.before) this.before = { ...this.before, estimate: shifted(this.before.estimate) };
    this.declinationDeg = next;
  }

  /** The error grows slowly with the time. It is never larger than that of the source. */
  predict(unixS: number): void {
    if (this.lastS === null) this.lastS = unixS;
    const dt = unixS - this.lastS;
    // Once per second is enough.
    if (dt < 1) return;
    this.lastS = unixS;
    this.estimate = this.grown(this.estimate, dt);
  }

  private grown(estimate: HeadingEstimate, dtS: number): HeadingEstimate {
    const limit = (this.source === "compass" ? COMPASS_SIGMA_DEG : UNKNOWN_SIGMA_DEG) ** 2;
    const next = this.core.headingPredict(estimate, Math.max(0, dtS));
    return {
      ...next,
      varianceDeg2: Math.max(estimate.varianceDeg2, Math.min(limit, next.varianceDeg2)),
    };
  }

  /**
   * Takes one measurement. The state from before stays for undo(). Returns the change in degrees.
   * A measurement far outside the error says that the old heading is wrong, so it corrects it fully.
   */
  apply(measurement: HeadingMeasurement, unixS: number): number {
    const old = this.estimate;
    this.before = { estimate: old, atS: unixS };
    const differenceDeg = Math.abs(wrap180(measurement.offsetDeg - old.offsetDeg));
    const errorDeg = Math.sqrt(old.varianceDeg2 + measurement.varianceDeg2);
    const prior =
      differenceDeg > WRONG_SIGMAS * errorDeg ? { ...old, varianceDeg2: UNKNOWN_DEG ** 2 } : old;
    this.estimate = this.core.headingUpdate(prior, measurement);
    return Math.abs(wrap180(this.estimate.offsetDeg - old.offsetDeg));
  }

  /** Puts back the state from before the last measurement, with the time since then. */
  undo(unixS: number): boolean {
    if (!this.before) return false;
    this.estimate = this.grown(this.before.estimate, unixS - this.before.atS);
    this.before = null;
    this.lastS = unixS;
    return true;
  }

  /** After this, undo() is not possible. */
  keep(): void {
    this.before = null;
  }
}

/** The state of the compass button, with a hysteresis: `true` is yellow. */
export function isUnsure(before: boolean, sigmaDeg: number): boolean {
  return before ? !(sigmaDeg < SURE_DEG) : !(sigmaDeg <= UNSURE_DEG);
}

/** The minutes that the sun needs for one degree of azimuth, or Infinity if it stands still. */
export function minutesPerDegree(
  core: Pick<Core, "sunPosition">,
  observer: Observer,
  unixS: number,
): number {
  const a = core.sunPosition(unixS - 120, observer);
  const b = core.sunPosition(unixS + 120, observer);
  const speed = Math.abs(wrap180(b.azimuthDeg - a.azimuthDeg)) / 4;
  return speed > 0 ? 1 / speed : Infinity;
}

/** A longer error is easier to read in degrees. */
const MAX_MINUTES = 90;

/** The error as a text: in minutes of the sun if `minutesPerDeg` is given, else in degrees. */
export function errorText(sigmaDeg: number, minutesPerDeg: number | null = null): string {
  if (!(sigmaDeg < UNKNOWN_DEG)) return "";
  const minutes = minutesPerDeg === null ? Infinity : sigmaDeg * minutesPerDeg;
  return minutes <= MAX_MINUTES ? `±${Math.round(minutes)} min` : `±${Math.round(sigmaDeg)}°`;
}
