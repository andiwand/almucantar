import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { Clock } from "../src/clock";

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(Date.UTC(2026, 11, 20, 11, 30));
});
afterEach(() => void vi.useRealTimers());

test("the alignment goes to now and back to the selected time", () => {
  const clock = new Clock("Europe/Vienna");
  expect(clock.isNow).toBe(true);
  expect(clock.minute).toBe(12 * 60 + 30);
  clock.select(Date.UTC(2027, 0, 2, 5, 15) / 1000);
  expect(clock.dayOffset).toBe(13);
  expect(clock.minuteOfDay).toBe(6 * 60 + 15);
  expect(clock.time).toBe(Date.UTC(2027, 0, 2, 5, 15) / 1000);
  clock.pause();
  expect(clock.isNow).toBe(true);
  clock.resume();
  expect(clock.dayOffset).toBe(13);
});
