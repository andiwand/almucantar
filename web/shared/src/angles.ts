// Small helpers for angles and directions, and the words for them.

import type { Horizontal } from "@almucantar/core";

const DEG = Math.PI / 180;

/** An angle from -180° to 180°. */
export const wrap180 = (deg: number): number => ((((deg + 180) % 360) + 360) % 360) - 180;

/** An angle from 0° to 360°. */
export const wrap360 = (deg: number): number => ((deg % 360) + 360) % 360;

/** The angle between two directions on the sky, in degrees. */
export function angleBetweenDeg(a: Horizontal, b: Horizontal): number {
  const h1 = a.altitudeDeg * DEG;
  const h2 = b.altitudeDeg * DEG;
  const dz = (b.azimuthDeg - a.azimuthDeg) * DEG;
  const s = Math.sin((h2 - h1) / 2) ** 2 + Math.cos(h1) * Math.cos(h2) * Math.sin(dz / 2) ** 2;
  return (2 * Math.asin(Math.min(1, Math.sqrt(s)))) / DEG;
}

const POINTS = [
  "north",
  "north-northeast",
  "northeast",
  "east-northeast",
  "east",
  "east-southeast",
  "southeast",
  "south-southeast",
  "south",
  "south-southwest",
  "southwest",
  "west-southwest",
  "west",
  "west-northwest",
  "northwest",
  "north-northwest",
];

/** The compass point of an azimuth in words, one of 8, or one of 16 with `fine`. */
export function compassWord(azimuthDeg: number, fine = false): string {
  const steps = fine ? 16 : 8;
  const i = Math.round(wrap360(azimuthDeg) / (360 / steps)) % steps;
  return POINTS[fine ? i : i * 2];
}

const COUNTS = ["", "one", "two", "three", "four", "five", "six", "seven", "eight"];

/** A height in fists at arm's length: one fist is about 10°. */
export function fistsUp(altitudeDeg: number): string {
  if (altitudeDeg < 0) return "below the horizon";
  if (altitudeDeg < 5) return "just over the horizon";
  if (altitudeDeg >= 80) return "almost straight up";
  const fists = Math.min(8, Math.max(1, Math.round(altitudeDeg / 10)));
  return `${COUNTS[fists]} ${fists === 1 ? "fist" : "fists"} up`;
}
