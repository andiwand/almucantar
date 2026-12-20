import { expect, test } from "vitest";
import { compassWord, fistsUp } from "../src/angles";
import { findBlobs, nextTrack } from "../src/sunTrack";
import type { SunTrack } from "../src/sunTrack";
import { availableTargets, nextTarget, pickStar } from "../src/targets";
import type { TargetSky } from "../src/targets";

const at = (azimuthDeg: number, altitudeDeg: number) => ({ azimuthDeg, altitudeDeg });
const day: TargetSky = {
  hasPlace: true,
  camera: true,
  sun: at(180, 30),
  moon: at(90, 20),
  moonFraction: 0.5,
  bright: [{ name: "Sirius", mag: -1.5, direction: at(150, 20) }],
  terrain: [0, 5],
  placeErrorM: 25,
};

test("the order of the targets", () => {
  expect(availableTargets(day)).toEqual(["sun", "moon", "ridge", "landmark"]);
  expect(availableTargets({ ...day, sun: at(0, -20), moon: at(90, -5), terrain: null })).toEqual([
    "star",
    "landmark",
  ]);
  expect(availableTargets({ ...day, sun: at(180, 76), moonFraction: 0.05 })).toEqual([
    "ridge",
    "landmark",
  ]);
  expect(availableTargets({ ...day, camera: false })).toEqual(["ridge", "landmark"]);
  expect(availableTargets({ ...day, hasPlace: false })).toEqual([]);
  expect(availableTargets({ ...day, terrain: [0, 1] })).not.toContain("ridge");
  // The terrain line is the one of the place, so a rough place has no ridge.
  expect(availableTargets({ ...day, placeErrorM: 850 })).toContain("ridge");
  expect(availableTargets({ ...day, placeErrorM: 870 })).not.toContain("ridge");
});

test("the next target starts again after the last one", () => {
  expect(nextTarget(["sun", "landmark"], "sun")).toBe("landmark");
  expect(nextTarget(["sun", "landmark"], "landmark")).toBe("sun");
  expect(nextTarget([], "sun")).toBeNull();
});

test("the star is the brightest one at a good height that stands alone", () => {
  const star = (name: string, mag: number, az: number, alt: number) => ({
    name,
    mag,
    direction: at(az, alt),
  });
  const low = star("low", -2, 10, 10);
  const pair = [star("a", 0, 100, 40), star("b", 1, 103, 40)];
  const alone = star("alone", 1.5, 200, 50);
  expect(pickStar([low, ...pair, alone])?.name).toBe("alone");
  expect(pickStar([low, ...pair])).toBeNull();
  expect(pickStar([alone], at(201, 50))).toBeNull();
});

test("the detector finds a bright region, and the track needs a moment", () => {
  const [w, h] = [40, 20];
  const rgba = new Uint8ClampedArray(w * h * 4);
  for (let y = 8; y < 12; y++)
    for (let x = 10; x < 14; x++) rgba.fill(255, 4 * (y * w + x), 4 * (y * w + x) + 4);
  expect(findBlobs(rgba, w, h)).toEqual([{ x: 12, y: 10, radius: 2 }]);

  const candidates = [{ direction: at(100, 30), radiusDeg: 1 }];
  let track: SunTrack | null = null;
  for (let i = 0; i <= 8; i++) track = nextTrack(track, candidates, at(105, 30), 20, i * 0.05);
  expect(track!.shown).toBe(true);
  expect(track!.direction.azimuthDeg).toBeCloseTo(100, 6);
  expect(nextTrack(track, [], at(105, 30), 20, 0.8)).not.toBeNull();
  expect(nextTrack(track, [], at(105, 30), 20, 2)).toBeNull();
  // An overexposed sky is not the sun.
  expect(
    nextTrack(null, [{ direction: at(100, 30), radiusDeg: 8 }], at(105, 30), 20, 0),
  ).toBeNull();
});

test("directions in words", () => {
  expect(compassWord(247, true)).toBe("west-southwest");
  expect(compassWord(359)).toBe("north");
  expect(fistsUp(20)).toBe("two fists up");
  expect(fistsUp(12)).toBe("one fist up");
});
