import { expect, test } from "vitest";
import { pickFocus, ringDeg } from "../src/focus";

const at = (key: string, distanceDeg: number, mag = 1) => ({ key, target: key, distanceDeg, mag });

test("the ring is 8 % of the shorter field of view, at most 5°", () => {
  // 90° by 127°, and 30° by 56°.
  expect(ringDeg(200, 400, 100)).toBe(5);
  expect(ringDeg(400, 200, 100 / Math.tan(Math.PI / 12))).toBeCloseTo(2.4, 6);
});

test("the object in the ring gets the focus, and a bright one wins", () => {
  expect(pickFocus([at("a", 5.1)], null, 5)).toBeNull();
  expect(pickFocus([at("a", 4.9)], null, 5)?.key).toBe("a");
  // The scores are 0.904 and 0.826.
  expect(pickFocus([at("A", 2, 2.8), at("B", 2.6, 1.7)], null, 5)?.key).toBe("B");
});

test("the name stays while the hand shakes", () => {
  // Outside of the ring, but not far enough to lose it.
  expect(pickFocus([at("a", 6.9)], "a", 5)?.key).toBe("a");
  expect(pickFocus([at("a", 7.1)], "a", 5)).toBeNull();
  // Another object must be better by 0.25.
  expect(pickFocus([at("A", 2, 2.8), at("B", 2.6, 1.7)], "A", 5)?.key).toBe("A");
  expect(pickFocus([at("a", 3), at("b", 1.8)], "a", 5)?.key).toBe("a");
  expect(pickFocus([at("a", 3), at("b", 1.7)], "a", 5)?.key).toBe("b");
});
