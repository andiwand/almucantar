// The terrain as a line around the observer. The line of a profile does not change, so a frame only
// projects it.

import type { Almucantar, HorizonProfile, Horizontal } from "@almucantar/core";

const lines = new WeakMap<HorizonProfile, Map<number, Horizontal[]>>();

/** The points from 0° to 360°, every `stepDeg`. A direction without data has the altitude 0°. */
export function terrainLine(
  core: Pick<Almucantar, "terrainAltitudeDeg">,
  profile: HorizonProfile,
  stepDeg = 0.5,
): Horizontal[] {
  let bySteps = lines.get(profile);
  if (!bySteps) lines.set(profile, (bySteps = new Map()));
  let line = bySteps.get(stepDeg);
  if (!line) {
    line = [];
    for (let i = 0; i <= 360 / stepDeg; i++) {
      const azimuthDeg = (i * stepDeg) % 360;
      const altitudeDeg = core.terrainAltitudeDeg(profile, azimuthDeg);
      line.push({ azimuthDeg, altitudeDeg: Number.isNaN(altitudeDeg) ? 0 : altitudeDeg });
    }
    bySteps.set(stepDeg, line);
  }
  return line;
}
