import { expect, test } from "vitest";
import { AimHold } from "../src/aimHold";
import type { HoldObservation } from "../src/aimHold";
import { wrap180 } from "../src/angles";

const TRUTH = { azimuthDeg: 200, altitudeDeg: 30 };
const at = (azimuthDeg: number, altitudeDeg = 30) => ({ azimuthDeg, altitudeDeg });

/** Runs a hold with 30 frames per second from `from` for `seconds`. */
function run(
  hold: AimHold,
  from: number,
  seconds: number,
  frame: (i: number) => Partial<HoldObservation>,
): number {
  const n = Math.round(seconds * 30);
  for (let i = 0; i < n; i++)
    hold.update({ timeS: from + i / 30, truth: TRUTH, center: at(190), ...frame(i) });
  return from + n / 30;
}

test("a still hold locks after 1.5 s with the correct offset", () => {
  const hold = new AimHold();
  run(hold, 0, 1.4, () => ({ detected: at(189) }));
  expect(hold.phase).toBe("holding");
  expect(hold.progress).toBeGreaterThan(0.9);
  run(hold, 1.4, 0.2, () => ({ detected: at(189) }));
  expect(hold.phase).toBe("locked");
  expect(hold.result!.offsetDeg).toBeCloseTo(11, 6);
  expect(hold.result!.errorDeg).toBeCloseTo(0.3, 6);
  // The azimuth has a larger error than the direction, because the target is 30° up.
  expect(hold.result!.varianceDeg2).toBeCloseTo((0.3 / Math.cos(Math.PI / 6)) ** 2, 6);
});

test("samples on both sides of 360° average correctly", () => {
  const hold = new AimHold();
  run(hold, 0, 2, (i) => ({ detected: at(i % 2 ? 199.5 : 200.5), center: at(200) }));
  expect(hold.phase).toBe("locked");
  expect(Math.abs(wrap180(hold.result!.offsetDeg))).toBeLessThan(0.05);
});

test("a short loss keeps the progress, and a long loss clears it", () => {
  const hold = new AimHold();
  let t = run(hold, 0, 1, () => ({ detected: at(190) }));
  const before = hold.progress;
  t = run(hold, t, 0.8, () => ({ detected: null }));
  expect(hold.phase).toBe("lost");
  expect(hold.progress).toBe(before);
  run(hold, t, 5, () => ({ detected: null }));
  expect(hold.progress).toBe(0);
  expect(hold.phase).toBe("searching");
  expect(hold.scatter()).toEqual([]);
});

test("a height that is 6° wrong never locks", () => {
  const hold = new AimHold();
  run(hold, 0, 10, () => ({ detected: at(190, 36), center: at(190, 36) }));
  expect(hold.phase).toBe("wrongHeight");
  expect(hold.progress).toBe(0);
});

test("a body outside the ring does not count", () => {
  const hold = new AimHold();
  run(hold, 0, 3, () => ({ detected: at(196) }));
  expect(hold.phase).toBe("searching");
});

test("one long frame does not lock", () => {
  const hold = new AimHold();
  hold.update({ timeS: 0, truth: TRUTH, center: at(190), detected: at(190) });
  hold.update({ timeS: 60, truth: TRUTH, center: at(190), detected: at(190) });
  expect(hold.phase).toBe("holding");
  expect(hold.progress).toBeLessThan(0.1);
});

test("a slow frame rate still needs enough samples", () => {
  const hold = new AimHold();
  let n = 0;
  while (hold.phase !== "locked" && n < 100)
    hold.update({ timeS: n++ * 0.5, truth: TRUTH, center: at(190), detected: at(190) });
  expect(hold.result!.samples).toBeGreaterThanOrEqual(15);
});

test("a scatter of 3° does not lock, and the ring drains", () => {
  const hold = new AimHold();
  const frame = (i: number) => ({ detected: at(i % 2 ? 187 : 193.9, 30), center: at(190.4) });
  run(hold, 0, 1.7, frame);
  expect(hold.phase).toBe("moving");
  expect(hold.progress).toBeLessThan(1);
  run(hold, 1.7, 20, frame);
  expect(hold.phase).not.toBe("locked");
});

test("the error of a noisy hold is larger than that of a still hold", () => {
  const still = new AimHold();
  const noisy = new AimHold();
  run(still, 0, 2, () => ({ detected: at(190) }));
  run(noisy, 0, 2, (i) => ({ detected: at(190 + (i % 2 ? 1 : -1)) }));
  expect(noisy.phase).toBe("locked");
  expect(noisy.result!.errorDeg).toBeGreaterThan(still.result!.errorDeg + 0.4);
});

test("without a detection, the center is the measurement, and a turn stops the hold", () => {
  const hold = new AimHold();
  let t = run(hold, 0, 1, () => ({}));
  t = run(hold, t, 0.2, () => ({ center: at(194) }));
  expect(hold.phase).toBe("moving");
  run(hold, t, 1, () => ({}));
  expect(hold.phase).toBe("locked");
  expect(hold.result!.offsetDeg).toBeCloseTo(10, 6);
  expect(hold.result!.errorDeg).toBeCloseTo(0.7, 6);
});

test("a direction that cannot be the target does not start a hold", () => {
  const hold = new AimHold();
  run(hold, 0, 3, () => ({ plausible: false }));
  expect(hold.phase).toBe("searching");
});
