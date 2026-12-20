import { expect, test } from "vitest";
import { between, crossings } from "../src/night";
import { needsBinoculars, planetKind, starColorWord } from "../src/words";

test("the colors of the stars", () => {
  expect([-0.03, -0.02, 0.3, 0.99, 1, 1.6].map(starColorWord)).toEqual([
    "Blue",
    "White",
    "Yellow",
    "Yellow",
    "Orange",
    "Red",
  ]);
});

test("a weak planet needs binoculars", () => {
  expect(planetKind(5.2)).toBe("Planet");
  expect(planetKind(5.3)).toBe("Planet for binoculars");
  expect([5.8, 5.29, null].map(needsBinoculars)).toEqual([true, false, false]);
});

// The sun from noon to noon.
const sun: [number, number][] = [
  [0, 20],
  [400, -20],
  [1000, -20],
  [1440, 20],
];

test("the night is from the dusk to the dawn", () => {
  expect(crossings(sun, 0)).toEqual({ down: 200, up: 1220 });
  expect(crossings(sun, -30)).toEqual({ down: null, up: null });
});

test("a part of a curve has a point at both ends", () => {
  expect(between(sun, 200, 1220)).toEqual([
    [200, 0],
    [400, -20],
    [1000, -20],
    [1220, 0],
  ]);
  expect(between(sun, 0, 400)).toEqual([
    [0, 20],
    [400, -20],
  ]);
});
