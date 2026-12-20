// The sun or the moon in the camera image: the saturated regions of one frame, and the track of one
// region over time. The same rules as android/shared (SunDetector.kt and SunTrack.kt) and ios/Shared.

import type { Horizontal } from "@almucantar/core";
import { angleBetweenDeg, wrap180, wrap360 } from "./angles";

/** A connected region of saturated pixels, in the pixels of the image. */
export interface BrightBlob {
  x: number;
  y: number;
  /** The half size of the bounding box. */
  radius: number;
}

/** Finds the connected regions of saturated pixels in RGBA pixels. */
export function findBlobs(
  rgba: ArrayLike<number>,
  width: number,
  height: number,
  threshold = 250,
): BrightBlob[] {
  const size = width * height;
  const bright = new Uint8Array(size);
  for (let i = 0; i < size; i++) {
    const luma = 0.299 * rgba[4 * i] + 0.587 * rgba[4 * i + 1] + 0.114 * rgba[4 * i + 2];
    bright[i] = luma >= threshold ? 1 : 0;
  }
  const queue = new Int32Array(size);
  const blobs: BrightBlob[] = [];
  for (let start = 0; start < size; start++) {
    if (!bright[start]) continue;
    // A breadth-first search over the 4 neighbours. A visited pixel is not bright any more.
    let head = 0;
    let tail = 0;
    queue[tail++] = start;
    bright[start] = 0;
    let [sumX, sumY, minX, maxX, minY, maxY] = [0, 0, width, 0, height, 0];
    const visit = (i: number) => {
      if (!bright[i]) return;
      bright[i] = 0;
      queue[tail++] = i;
    };
    while (head < tail) {
      const i = queue[head++];
      const x = i % width;
      const y = (i - x) / width;
      sumX += x;
      sumY += y;
      minX = Math.min(minX, x);
      maxX = Math.max(maxX, x);
      minY = Math.min(minY, y);
      maxY = Math.max(maxY, y);
      if (x > 0) visit(i - 1);
      if (x < width - 1) visit(i + 1);
      if (y > 0) visit(i - width);
      if (y < height - 1) visit(i + width);
    }
    blobs.push({
      x: sumX / tail + 0.5,
      y: sumY / tail + 0.5,
      radius: (Math.max(maxX - minX, maxY - minY) + 1) / 2,
    });
  }
  return blobs;
}

/** A saturated region that can be the body: its direction and its angular radius. */
export interface SunCandidate {
  direction: Horizontal;
  radiusDeg: number;
}

export interface SunTrack {
  direction: Horizontal;
  radiusDeg: number;
  /** False until the region is there for SHOW_AFTER_S, so a short reflection does not count. */
  shown: boolean;
  firstSeenS: number;
  lastSeenS: number;
}

/** A new region with a larger radius is an overexposed sky, not the sun (0.27°). */
const MAX_RADIUS_DEG = 3;
/** The glare of a known sun can grow to this radius. */
const MAX_TRACKED_RADIUS_DEG = 5;
const MAX_STEP_DEG = 3;
const SHOW_AFTER_S = 0.3;
const LOST_AFTER_S = 0.7;
const TIME_CONSTANT_S = 0.15;

/**
 * The track after a frame. All directions are in the orientation frame (a heading offset of 0).
 * The search starts at `middle`, the middle of the ring. A region farther than `maxSeparationDeg`
 * from it is something else.
 */
export function nextTrack(
  track: SunTrack | null,
  candidates: SunCandidate[],
  middle: Horizontal,
  maxSeparationDeg: number,
  timeS: number,
): SunTrack | null {
  const near = (d: Horizontal) => angleBetweenDeg(d, middle) <= maxSeparationDeg;
  const old =
    track && timeS - track.lastSeenS <= LOST_AFTER_S && near(track.direction) ? track : null;
  const maxRadius = old ? MAX_TRACKED_RADIUS_DEG : MAX_RADIUS_DEG;
  const aim = old ? old.direction : middle;
  let found: SunCandidate | null = null;
  let distance = Infinity;
  for (const c of candidates) {
    if (c.radiusDeg > maxRadius || !near(c.direction)) continue;
    const d = angleBetweenDeg(c.direction, aim);
    if (d < distance) [found, distance] = [c, d];
  }
  if (!old) return found && { ...found, shown: false, firstSeenS: timeS, lastSeenS: timeS };
  if (!found || distance > MAX_STEP_DEG) return old;
  const part = 1 - Math.exp(-Math.max(0, timeS - old.lastSeenS) / TIME_CONSTANT_S);
  const [a, b] = [old.direction, found.direction];
  return {
    direction: {
      azimuthDeg: wrap360(a.azimuthDeg + wrap180(b.azimuthDeg - a.azimuthDeg) * part),
      altitudeDeg: a.altitudeDeg + (b.altitudeDeg - a.altitudeDeg) * part,
    },
    radiusDeg: old.radiusDeg + (found.radiusDeg - old.radiusDeg) * part,
    shown: old.shown || timeS - old.firstSeenS >= SHOW_AFTER_S,
    firstSeenS: old.firstSeenS,
    lastSeenS: timeS,
  };
}
