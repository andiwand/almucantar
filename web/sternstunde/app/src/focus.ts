// The object in the ring: the app gives it a name without a tap. The rule is the same on each platform
// (design/2026-12-20-implementation.md, section 7). Pure functions.

const MAX_RING_DEG = 5;
/** The part of the shorter field of view. */
const RING_PART = 0.08;
/** An object leaves the ring at this part of its radius, so the name stays while the hand shakes. */
const LEAVE = 1.4;
/** The weight of a magnitude: a bright star wins over a faint one that is a little nearer. */
const MAG_WEIGHT = 0.18;
/** Another object must be better by this score to take the ring. */
const BETTER = 0.25;

export interface FocusCandidate<T> {
  key: string;
  target: T;
  distanceDeg: number;
  mag: number;
}

/** The radius of the ring for a screen with the focal length `fx`, both in pixels. */
export function ringDeg(width: number, height: number, fx: number): number {
  const fovDeg = (2 * Math.atan(Math.min(width, height) / 2 / fx) * 180) / Math.PI;
  return Math.min(MAX_RING_DEG, RING_PART * fovDeg);
}

/**
 * The object in the ring with the radius `radiusDeg` after `current` (its key), or null. The
 * candidates are above the horizon and in front of the terrain.
 */
export function pickFocus<T>(
  candidates: FocusCandidate<T>[],
  current: string | null,
  radiusDeg: number,
): FocusCandidate<T> | null {
  const score = (c: FocusCandidate<T>) =>
    c.distanceDeg / radiusDeg + MAG_WEIGHT * Math.min(6, Math.max(-3, c.mag));
  let best: FocusCandidate<T> | null = null;
  let held: FocusCandidate<T> | null = null;
  for (const c of candidates) {
    if (c.key === current && c.distanceDeg <= LEAVE * radiusDeg) held = c;
    if (c.distanceDeg > radiusDeg) continue;
    if (!best || score(c) < score(best)) best = c;
  }
  if (held && (!best || score(best) > score(held) - BETTER)) return held;
  return best;
}
