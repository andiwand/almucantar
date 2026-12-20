// The targets of the alignment (design/2026-12-20-implementation.md, section 2): the app offers the
// first one that is available, and the user never chooses from a menu. Pure functions.

import type { Horizontal } from "@almucantar/core";
import { MAX_LANDMARK_ERROR_DEG, ridgeErrorDeg } from "./aimText";
import { angleBetweenDeg } from "./angles";

export type TargetKind = "sun" | "moon" | "star" | "ridge" | "landmark";

/** A higher target is not offered, because its azimuth is badly defined. */
export const MAX_TARGET_ALTITUDE_DEG = 75;
const MIN_SUN_DEG = 2;
const MIN_MOON_DEG = 5;
const MIN_MOON_FRACTION = 0.1;
/** The stars need a dark sky. */
const STAR_SUN_DEG = -6;
const MIN_STAR_DEG = 15;
const MAX_STAR_DEG = 65;
const BRIGHT_MAG = 2.5;
const ALONE_DEG = 5;
/** The terrain line needs this difference of its heights to fit in one place only. */
const MIN_RIDGE_DEG = 2;

/** A star or a planet that can be a target. */
export interface BrightObject {
  name: string;
  mag: number;
  direction: Horizontal;
}

export interface TargetSky {
  hasPlace: boolean;
  /** False if the user did not allow the camera, or if there is none. */
  camera: boolean;
  sun: Horizontal;
  moon: Horizontal;
  moonFraction: number;
  bright: BrightObject[];
  /** The altitudes of the terrain line, or null without a terrain. */
  terrain: ArrayLike<number> | null;
  /** The error of the place, in meters. */
  placeErrorM: number;
}

/** The brightest object at a good height without another bright object near it, or null. */
export function pickStar(
  objects: BrightObject[],
  moon: Horizontal | null = null,
): BrightObject | null {
  const bright = objects.filter((o) => o.mag <= BRIGHT_MAG);
  let best: BrightObject | null = null;
  for (const o of bright) {
    const altitude = o.direction.altitudeDeg;
    if (altitude < MIN_STAR_DEG || altitude > MAX_STAR_DEG) continue;
    if (best && best.mag <= o.mag) continue;
    if (moon && angleBetweenDeg(moon, o.direction) < ALONE_DEG) continue;
    if (bright.some((p) => p !== o && angleBetweenDeg(p.direction, o.direction) < ALONE_DEG))
      continue;
    best = o;
  }
  return best;
}

/** The difference between the highest and the lowest point of the terrain line. */
export function ridgeRange(terrain: ArrayLike<number>): number {
  let low = Infinity;
  let high = -Infinity;
  for (let i = 0; i < terrain.length; i++) {
    if (Number.isNaN(terrain[i])) continue;
    low = Math.min(low, terrain[i]);
    high = Math.max(high, terrain[i]);
  }
  return high > low ? high - low : 0;
}

/** The targets that are available now, the best first. */
export function availableTargets(sky: TargetSky): TargetKind[] {
  const list: TargetKind[] = [];
  const reachable = (d: Horizontal, min: number) =>
    d.altitudeDeg >= min && d.altitudeDeg <= MAX_TARGET_ALTITUDE_DEG;
  if (sky.hasPlace && sky.camera) {
    if (reachable(sky.sun, MIN_SUN_DEG)) list.push("sun");
    if (reachable(sky.moon, MIN_MOON_DEG) && sky.moonFraction >= MIN_MOON_FRACTION)
      list.push("moon");
    if (sky.sun.altitudeDeg < STAR_SUN_DEG && pickStar(sky.bright, sky.moon)) list.push("star");
  }
  if (sky.hasPlace) {
    const fits = ridgeErrorDeg(sky.placeErrorM) <= MAX_LANDMARK_ERROR_DEG;
    if (sky.terrain && fits && ridgeRange(sky.terrain) >= MIN_RIDGE_DEG) list.push("ridge");
    list.push("landmark");
  }
  return list;
}

/** The target after `current`, and the first one after the last one. */
export function nextTarget(list: TargetKind[], current: TargetKind | null): TargetKind | null {
  if (!list.length) return null;
  return list[(list.indexOf(current as TargetKind) + 1) % list.length];
}
