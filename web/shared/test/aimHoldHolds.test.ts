import { readFileSync } from "node:fs";
import { expect, test } from "vitest";
import { AimHold } from "../src/aimHold";

// The same holds as in the tests of Android and iOS. scripts/aimhold.py writes the file.
type Frame = [number, number, number | null, number, number, number | null, number | null, boolean];
interface Hold {
  name: string;
  frames: Frame[];
  states: [number, string][];
  progress: [number, number][];
  result: { offsetDeg: number; errorDeg: number; varianceDeg2: number } | null;
}
const url = new URL("../../../assets/aimhold/holds.json", import.meta.url);
const { holds } = JSON.parse(readFileSync(url, "utf8")) as { holds: Hold[] };

test.each(holds)("the hold is the same on each platform: $name", (c) => {
  const hold = new AimHold();
  const progress = new Map(c.progress);
  const states: [number, string][] = [];
  c.frames.forEach(([timeS, azimuth, altitude, cAz, cAlt, dAz, dAlt, seen], i) => {
    hold.update({
      timeS,
      truth: { azimuthDeg: azimuth, altitudeDeg: altitude ?? cAlt },
      center: { azimuthDeg: cAz, altitudeDeg: cAlt },
      detected: !seen ? null : dAz === null ? undefined : { azimuthDeg: dAz, altitudeDeg: dAlt! },
    });
    if (states.at(-1)?.[1] !== hold.phase) states.push([i, hold.phase]);
    if (progress.has(i)) expect(hold.progress).toBeCloseTo(progress.get(i)!, 3);
  });
  expect(states).toEqual(c.states);
  if (!c.result) return expect(hold.result).toBeNull();
  expect(hold.result!.offsetDeg).toBeCloseTo(c.result.offsetDeg, 3);
  expect(hold.result!.errorDeg).toBeCloseTo(c.result.errorDeg, 3);
  expect(hold.result!.varianceDeg2).toBeCloseTo(c.result.varianceDeg2, 3);
});
