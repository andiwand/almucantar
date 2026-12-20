import { load } from "@almucantar/core";
import { expect, test } from "vitest";
import { Heading, errorText, isUnsure, minutesPerDegree } from "../src/heading";

const almucantar = await load();
const VIENNA = { latitudeDeg: 48.2082, longitudeDeg: 16.3738 };
const T = Date.UTC(2026, 7, 20, 14, 56) / 1000;

test("a compass starts at the declination, and a relative source knows nothing", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", VIENNA, T);
  expect(heading.estimate.offsetDeg).toBeCloseTo(almucantar.magneticDeclinationDeg(VIENNA, T), 6);
  expect(heading.sigmaDeg).toBe(15);
  heading.start("relative", VIENNA, T);
  expect(heading.sigmaDeg).toBe(180);
});

test("without a place the declination is 0 until there is one", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", null, T);
  expect(heading.estimate.offsetDeg).toBe(0);
  heading.move(VIENNA, T);
  expect(heading.estimate.offsetDeg).toBeCloseTo(almucantar.magneticDeclinationDeg(VIENNA, T), 6);
});

test("undo puts back the state from before the lock, with the time since then", () => {
  const heading = new Heading(almucantar);
  heading.start("relative", VIENNA, T);
  heading.apply({ offsetDeg: 10, varianceDeg2: 4 }, T);
  heading.keep();
  expect(heading.undo(T)).toBe(false);
  const first = heading.estimate;
  expect(heading.apply({ offsetDeg: 40, varianceDeg2: 0.1 }, T + 10)).toBeGreaterThan(20);
  expect(heading.undo(T + 70)).toBe(true);
  expect(heading.estimate.offsetDeg).toBeCloseTo(first.offsetDeg, 6);
  // One minute of drift is 1 square degree.
  expect(heading.estimate.varianceDeg2).toBeCloseTo(first.varianceDeg2 + 1, 3);
  expect(heading.undo(T + 70)).toBe(false);
});

test("the error grows with the time, up to the error of the source", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", VIENNA, T);
  heading.apply({ offsetDeg: 0, varianceDeg2: 0.1 }, T);
  heading.predict(T + 600);
  expect(heading.estimate.varianceDeg2).toBeCloseTo(10.1, 1);
  heading.predict(T + 1e6);
  expect(heading.sigmaDeg).toBeCloseTo(15, 6);
});

test("the button has a hysteresis between 3° and 5°", () => {
  expect(isUnsure(false, 4.9)).toBe(false);
  expect(isUnsure(false, 5.1)).toBe(true);
  expect(isUnsure(true, 3.1)).toBe(true);
  expect(isUnsure(true, 2.9)).toBe(false);
  expect(isUnsure(false, NaN)).toBe(true);
});

test("the minutes of one degree follow the speed of the sun", () => {
  expect(minutesPerDegree(almucantar, VIENNA, T)).toBeCloseTo(4.75, 1);
  expect(errorText(12, 3.9)).toBe("±47 min");
  expect(errorText(12)).toBe("±12°");
  expect(errorText(30, 4)).toBe("±30°");
  expect(errorText(180)).toBe("");
});

test("a hold corrects a wrong lock fully, and undo goes back", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", VIENNA, T);
  heading.estimate = { offsetDeg: 350, varianceDeg2: 0.5 ** 2 };
  const turned = heading.apply({ offsetDeg: 20, varianceDeg2: 0.5 ** 2 }, T);
  expect(turned).toBeCloseTo(30, 1);
  const offset = heading.estimate.offsetDeg;
  expect(Math.abs(((offset - 20 + 540) % 360) - 180)).toBeLessThan(0.5);
  expect(heading.sigmaDeg).toBeLessThan(0.6);
  expect(heading.undo(T)).toBe(true);
  expect(heading.estimate).toEqual({ offsetDeg: 350, varianceDeg2: 0.25 });
});

test("a hold within three errors is a normal update", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", VIENNA, T);
  heading.estimate = { offsetDeg: 10, varianceDeg2: 1 };
  heading.apply({ offsetDeg: 14, varianceDeg2: 1 }, T);
  expect(heading.estimate.offsetDeg).toBeCloseTo(12, 6);
});

test("a new place also changes the heading that undo puts back", () => {
  const heading = new Heading(almucantar);
  heading.start("compass", VIENNA, T);
  heading.apply({ offsetDeg: 60, varianceDeg2: 0.1 }, T);
  const oslo = { latitudeDeg: 59.91, longitudeDeg: 10.75 };
  heading.move(oslo, T);
  heading.undo(T);
  expect(heading.estimate.offsetDeg).toBeCloseTo(almucantar.magneticDeclinationDeg(oslo, T), 6);
});
