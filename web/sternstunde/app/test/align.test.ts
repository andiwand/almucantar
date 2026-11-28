import { expect, test } from "vitest";
import { azimuthDifference, pickAlignTarget } from "../src/align";

const h = (azimuthDeg: number, altitudeDeg: number) => ({ azimuthDeg, altitudeDeg });
const moon = { target: "moon", direction: h(120, 30), mag: -12 };
const vega = { target: "vega", direction: h(150, 31), mag: 0 };
const faint = { target: "faint", direction: h(100, 30), mag: 2.4 };
const tooFaint = { target: "too faint", direction: h(101, 30), mag: 3 };
const high = { target: "high", direction: h(101, 60), mag: -1 };

test("the moon wins although a star is drawn at the tap", () => {
  // The heading is 20° wrong: the tap on the moon has the azimuth 100°, where a star is drawn.
  const pick = pickAlignTarget(h(100, 30.2), 20, [moon, faint, tooFaint], null);
  expect(pick).toMatchObject({ kind: "found", target: "moon" });
});

test("the altitude decides, and a faint star is not a candidate", () => {
  expect(pickAlignTarget(h(101, 60.5), 20, [moon, high, tooFaint], null)).toMatchObject({
    target: "high",
  });
  expect(pickAlignTarget(h(101, 45), 20, [moon, high, tooFaint], null)).toEqual({
    kind: "not-found",
  });
});

test("the nearest azimuth wins between two objects at the same altitude", () => {
  expect(pickAlignTarget(h(147, 31), 20, [moon, vega], null)).toMatchObject({ target: "vega" });
});

test("a good heading limits the search", () => {
  // ±2° allows 15° (three times the smallest error of 5°): the moon at 30° is too far.
  expect(pickAlignTarget(h(90, 30), 2, [moon], null)).toEqual({ kind: "not-found" });
});

test("the selected object comes first, and else the search runs", () => {
  expect(pickAlignTarget(h(150, 30.5), 20, [moon, vega], moon)).toMatchObject({ target: "moon" });
  const sun = { target: "sun", direction: h(200, -10), mag: 0 };
  expect(pickAlignTarget(h(118, 30), 20, [moon], sun)).toMatchObject({ target: "moon" });
  expect(pickAlignTarget(h(118, 50), 20, [moon], sun)).toEqual({
    kind: "selected-elsewhere",
    target: "sun",
    altitudeDeg: -10,
  });
});

test("the azimuth difference goes across north", () => {
  expect(azimuthDifference(350, 10)).toBeCloseTo(-20, 12);
  expect(azimuthDifference(10, 350)).toBeCloseTo(20, 12);
  expect(azimuthDifference(-10, 10)).toBeCloseTo(-20, 12);
});
