import { expect, test } from "vitest";
import { nextDates, seasonsAbove, yearCurve, yearText } from "../src/year";

// A simple sun: 45° at the summer solstice (day 171) and 0° at the winter solstice.
const north = (day: number) => 22.5 + 22.5 * Math.cos(((day - 171) / 365) * 2 * Math.PI);
const south = (day: number) => 45 - north(day);

test("a season in the summer, with the exact days", () => {
  const seasons = seasonsAbove(yearCurve(north), 30, north);
  expect(seasons).toHaveLength(1);
  const { first, last } = seasons[0];
  expect(north(first)).toBeGreaterThanOrEqual(30);
  expect(north(first - 1)).toBeLessThan(30);
  expect(north(last)).toBeGreaterThanOrEqual(30);
  expect(north(last + 1)).toBeLessThan(30);
});

test("a season over New Year", () => {
  const [season] = seasonsAbove(yearCurve(south), 30, south);
  expect(season.first).toBeGreaterThan(season.last);
});

test("the whole year, and never", () => {
  expect(seasonsAbove(yearCurve(north), -1, north)).toEqual([{ first: 0, last: 364 }]);
  expect(seasonsAbove(yearCurve(north), 60, north)).toEqual([]);
  expect(
    seasonsAbove(
      yearCurve(() => null),
      10,
      () => null,
    ),
  ).toEqual([]);
});

test("the sentence", () => {
  const name = (day: number) => `day ${day}`;
  expect(yearText([{ first: 90, last: 250 }], name)).toBe(
    "The sun is above your mark from day 90 to day 250.",
  );
  expect(yearText([{ first: 0, last: 364 }], name)).toContain("every day");
  expect(yearText([], name)).toContain("never");
});

test("the date that comes next is first, and a past one is in the next year", () => {
  const day = 86400;
  expect(nextDates([90 * day, 250 * day], 200 * day)).toEqual([250 * day, 455 * day]);
  expect(nextDates([90 * day, 250 * day], 80 * day)).toEqual([90 * day, 250 * day]);
});
