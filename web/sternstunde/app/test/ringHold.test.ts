import { expect, test } from "vitest";
import { RingHold } from "../src/ringHold";
import type { RingUpdate } from "../src/ringHold";

const thing = (key: string) => ({ key, target: key });

/** A hold with a clock: each call is one frame at a time. The other states are off, or as before. */
function ring() {
  const hold = new RingHold<string>();
  const state = { open: false, otherTime: false, dragging: false };
  const at = (time: number, pick: string | null, next: Partial<RingUpdate<string>> = {}) => {
    Object.assign(state, next);
    return hold.update({ ...state, time, pick: pick === null ? null : thing(pick) })?.key ?? null;
  };
  return { hold, at };
}

test("the first name comes at once, and another one after a quarter of a second", () => {
  const { at } = ring();
  expect(at(0, null)).toBeNull();
  expect(at(0.1, "a")).toBe("a");
  expect(at(0.2, "b")).toBe("a");
  expect(at(0.44, "b")).toBe("a");
  expect(at(0.46, "b")).toBe("b");
});

test("a name that flickers does not come", () => {
  const { at } = ring();
  at(0, "a");
  for (let t = 0.1; t < 3; t += 0.2) {
    expect(at(t, "b")).toBe("a");
    expect(at(t + 0.1, t % 0.4 < 0.2 ? "a" : "c")).toBe("a");
  }
});

test("an empty ring keeps its name for 0.6 seconds", () => {
  const { at } = ring();
  at(0, "a");
  expect(at(1, null)).toBe("a");
  expect(at(1.5, null)).toBe("a");
  expect(at(1.55, "a")).toBe("a");
  expect(at(2, null)).toBe("a");
  expect(at(2.5, null)).toBe("a");
  expect(at(2.7, null)).toBeNull();
  expect(at(2.8, "b")).toBe("b");
});

test("the open dock follows its thing until it closes", () => {
  const { hold, at } = ring();
  at(0, "a");
  expect(hold.held).toBe(false);
  expect(at(1, "b", { open: true })).toBe("a");
  expect(hold.held).toBe(true);
  expect(at(9, "b")).toBe("a");
  // After that, the ring is calm as before.
  expect(at(10, "b", { open: false })).toBe("a");
  expect(hold.held).toBe(false);
  expect(at(10.3, "b")).toBe("b");
});

test("another time follows the thing from before the change, until it is now again", () => {
  const { at } = ring();
  at(0, "a");
  expect(at(1, "b", { otherTime: true, dragging: true })).toBe("a");
  expect(at(5, null, { dragging: false })).toBe("a");
  expect(at(6, null, { otherTime: false })).toBe("a");
  expect(at(6.7, null)).toBeNull();
});

test("the dock that closes at another time still follows", () => {
  const { at } = ring();
  at(0, "a");
  at(1, "a", { open: true });
  at(2, "a", { otherTime: true });
  expect(at(9, "b", { open: false })).toBe("a");
});

test("the cross frees the ring until the next change of the time", () => {
  const { hold, at } = ring();
  at(0, "a", { open: true });
  at(1, "a", { otherTime: true });
  hold.letGo();
  expect(hold.shown).toBeNull();
  expect(at(2, "b")).toBe("b");
  expect(hold.held).toBe(false);
  expect(at(3, "c")).toBe("b");
  expect(at(3.3, "c")).toBe("c");
  expect(at(4, "d", { dragging: true })).toBe("c");
  expect(hold.held).toBe(true);
});

test("the ring takes no new thing during a drag and 0.8 seconds after it", () => {
  const { at } = ring();
  at(0, null);
  expect(at(1, "a", { dragging: true, otherTime: true })).toBeNull();
  expect(at(2, "a")).toBeNull();
  expect(at(2.1, "a", { dragging: false })).toBeNull();
  expect(at(2.7, "a")).toBeNull();
  expect(at(2.81, "a")).toBe("a");
});

test("a finger on the strip does not let the name go", () => {
  const { at } = ring();
  at(0, "a");
  expect(at(1, null, { dragging: true })).toBe("a");
  expect(at(3, null)).toBe("a");
});

test("a tapped thing stays until the cross, and it comes before a followed one", () => {
  const { hold, at } = ring();
  at(0, "a", { open: true });
  at(1, "a", { otherTime: true });
  hold.pin(thing("x"));
  expect(hold.shown?.key).toBe("x");
  expect(at(2, "b", { open: false, otherTime: false })).toBe("x");
  expect(at(50, null)).toBe("x");
  hold.letGo();
  expect(at(51, null)).toBeNull();
  expect(at(52, "b")).toBe("b");
});
