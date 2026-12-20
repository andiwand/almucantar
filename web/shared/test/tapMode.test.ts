import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { showMessage } from "../src/message";
import { TapMode } from "../src/tapMode";
import { click, fakePage } from "./fakeDom";
import type { FakeElement } from "./fakeDom";

let page: ReturnType<typeof fakePage>;
let mode: TapMode;
const hidden = () => page.element("message").classes.has("hidden");

beforeEach(() => {
  vi.useFakeTimers();
  page = fakePage();
  mode = new TapMode();
  mode.start("Tap the sun");
});
afterEach(() => {
  showMessage(null);
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

test("the message has a button that ends the mode", () => {
  expect(mode.active).toBe(true);
  const button = page.element("message").append.mock.calls[0][0] as FakeElement;
  expect(button.textContent).toBe("Cancel");
  click(button);
  expect(mode.active).toBe(false);
  expect(hidden()).toBe(true);
});

test("the mode ends with its message", () => {
  vi.advanceTimersByTime(59_000);
  expect(mode.active).toBe(true);
  vi.advanceTimersByTime(2000);
  expect(mode.active).toBe(false);
  mode.start("Tap the sun");
  showMessage("The camera is not available.");
  expect(mode.active).toBe(false);
});

test("the mode ends when it is not possible any more, and other messages stay", () => {
  mode.check(true);
  expect(mode.active).toBe(true);
  mode.check(false);
  expect(mode.active).toBe(false);
  expect(hidden()).toBe(true);
  showMessage("Another message");
  mode.check(false);
  expect(hidden()).toBe(false);
});
