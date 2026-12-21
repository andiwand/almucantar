import { afterEach, expect, test, vi } from "vitest";
import { onDockPull } from "../src/sheet";
import { Strip, altitudeAt, gestureOf, keyValue } from "../src/strip";
import { FakeElement, fakePage } from "./fakeDom";

const limits = { min: 0, max: 100, step: 5, bigStep: 30 };
afterEach(() => vi.unstubAllGlobals());

test("the keys move a strip in steps and stop at its ends", () => {
  expect(keyValue("ArrowRight", 10, limits)).toBe(15);
  expect(keyValue("ArrowDown", 10, limits)).toBe(5);
  expect(keyValue("PageUp", 90, limits)).toBe(100);
  expect(keyValue("PageDown", 10, limits)).toBe(0);
  expect(keyValue("Home", 10, limits)).toBe(0);
  expect(keyValue("End", 10, limits)).toBe(100);
  expect(keyValue("a", 10, limits)).toBeNull();
});

test("a sideways drag is for the strip, and a vertical pull is not", () => {
  expect(gestureOf(3, 3)).toBeNull();
  expect(gestureOf(20, 8)).toBe("drag");
  expect(gestureOf(8, -20)).toBe("pull");
});

/** A strip of 100 values on 100 pixels, in a dock. */
function setup(dial = false) {
  fakePage();
  const canvas = Object.assign(new FakeElement(), {
    clientWidth: 118,
    setPointerCapture() {},
    getBoundingClientRect: () => ({ left: 0 }),
  });
  const values: number[] = [];
  const options = { label: "", ...limits, step: 1, text: String, draw() {}, dial };
  new Strip(
    canvas as unknown as HTMLCanvasElement,
    { ...options, onInput: (v) => values.push(v) },
    50,
  );
  const pulls: boolean[] = [];
  onDockPull(canvas as unknown as HTMLElement, (up) => pulls.push(up));
  const send = (type: string, x: number, y: number) => {
    const event = () => Object.assign(new Event(type), { clientX: x, clientY: y, pointerId: 1 });
    canvas.dispatchEvent(event());
    if (type !== "pointerdown") window.dispatchEvent(event());
  };
  return { values, pulls, send };
}

test("a tap takes the value when the finger goes up", () => {
  const { values, send } = setup();
  send("pointerdown", 29, 0);
  expect(values).toEqual([]);
  send("pointerup", 30, 1);
  expect(values).toEqual([21]);
});

test("a vertical pull belongs to the dock", () => {
  const { values, pulls, send } = setup();
  send("pointerdown", 29, 100);
  for (const y of [90, 70, 50]) send("pointermove", 30, y);
  send("pointerup", 60, 50);
  expect(values).toEqual([]);
  expect(pulls).toEqual([true]);
});

test("a sideways drag moves the strip, also if it then goes up", () => {
  const { values, pulls, send } = setup();
  send("pointerdown", 29, 100);
  send("pointermove", 49, 100);
  send("pointermove", 59, 20);
  send("pointerup", 59, 20);
  expect(values).toEqual([40, 50]);
  expect(pulls).toEqual([]);
});

test("a dial moves under its mark, and a tap brings a value to the mark", () => {
  const { values, send } = setup(true);
  send("pointerdown", 60, 0);
  send("pointermove", 50, 0);
  send("pointerup", 50, 0);
  expect(values).toEqual([60]);
  send("pointerdown", 69, 0);
  send("pointerup", 69, 0);
  expect(values).toEqual([60, 70]);
});

test("altitudeAt interpolates between the points and holds the ends", () => {
  const points: [number, number][] = [
    [0, -10],
    [60, 10],
    [120, 30],
  ];
  expect(altitudeAt(points, 30)).toBe(0);
  expect(altitudeAt(points, 90)).toBe(20);
  expect(altitudeAt(points, -5)).toBe(-10);
  expect(altitudeAt(points, 500)).toBe(30);
  expect(altitudeAt([], 10)).toBe(0);
});
