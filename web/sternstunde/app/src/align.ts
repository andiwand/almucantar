// The alignment: finds the object that the user tapped in the camera image. The same rules as
// `android/sternstunde/.../Align.kt`. The functions are pure, so `test/align.test.ts` tests them
// without the core.

import type { Horizontal } from "@almucantar/core";

/** The alignment takes only objects to this magnitude, because the user must see them. */
export const ALIGN_MAX_MAG = 2.5;

/**
 * The error of the altitude of a tap, in degrees: the tap, the tilt of the phone, and the
 * refraction. The orientation sensors give the tilt well, so this error is small.
 */
const ALT_SIGMA_DEG = 1.5;

/** The smallest and the largest error of the heading for the search, in degrees. */
const AZ_SIGMA_MIN_DEG = 5;
const AZ_SIGMA_MAX_DEG = 90;

/** A tapped object must be in this number of errors of the tap. */
const GATE = 3;

/**
 * The weight of the magnitude in the score. It is small, so a brighter object wins only a near tie:
 * from a star of magnitude 2.5 to the moon, it is about one error of the tap.
 */
const MAG_WEIGHT = 0.3;

/** An object for the alignment, with its true direction and its magnitude. */
export interface AlignCandidate<T> {
  target: T;
  direction: Horizontal;
  mag: number;
}

/** The result of the search: the object, or the reason that there is none. */
export type AlignPick<T> =
  | { kind: "found"; target: T; direction: Horizontal }
  /** The selected object is not at the altitude of the tap. */
  | { kind: "selected-elsewhere"; target: T; altitudeDeg: number }
  | { kind: "not-found" };

/** The difference a − b of two azimuths, from −180° to 180°. */
export function azimuthDifference(a: number, b: number): number {
  const d = (a - b) % 360;
  return d > 180 ? d - 360 : d < -180 ? d + 360 : d;
}

/**
 * Finds the object that the user tapped in the camera image. The drawn objects are not in the
 * right place, because the heading is wrong: that is the reason for the alignment. So the search
 * does not use the distance on the screen. It uses the direction of the tap: its altitude is good,
 * and its azimuth has the error of the heading (`headingSigmaDeg`).
 *
 * A selected object wins if it is at the altitude of the tap. Else the search takes the bright
 * object with the smallest difference, in units of the errors; a brighter object wins a near tie.
 *
 * `tap` is the direction of the tap with the current heading.
 */
export function pickAlignTarget<T>(
  tap: Horizontal,
  headingSigmaDeg: number,
  candidates: AlignCandidate<T>[],
  selected: AlignCandidate<T> | null,
): AlignPick<T> {
  if (
    selected &&
    Math.abs(selected.direction.altitudeDeg - tap.altitudeDeg) <= GATE * ALT_SIGMA_DEG
  )
    return { kind: "found", target: selected.target, direction: selected.direction };
  const sigmaAz = Math.min(AZ_SIGMA_MAX_DEG, Math.max(AZ_SIGMA_MIN_DEG, headingSigmaDeg));
  let best: AlignCandidate<T> | null = null;
  let bestScore = Infinity;
  for (const c of candidates) {
    if (c.mag > ALIGN_MAX_MAG) continue;
    const alt = (c.direction.altitudeDeg - tap.altitudeDeg) / ALT_SIGMA_DEG;
    const az = azimuthDifference(c.direction.azimuthDeg, tap.azimuthDeg) / sigmaAz;
    if (Math.abs(alt) > GATE || Math.abs(az) > GATE) continue;
    const score = alt * alt + az * az + MAG_WEIGHT * Math.min(ALIGN_MAX_MAG, Math.max(-3, c.mag));
    if (score < bestScore) {
      best = c;
      bestScore = score;
    }
  }
  if (best) return { kind: "found", target: best.target, direction: best.direction };
  if (selected)
    return {
      kind: "selected-elsewhere",
      target: selected.target,
      altitudeDeg: selected.direction.altitudeDeg,
    };
  return { kind: "not-found" };
}
