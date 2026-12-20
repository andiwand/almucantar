import { describe, expect, test } from "vitest";
import { AimEntry, LEFT_AFTER_S, TAP_WAIT_S } from "../src/aimEntry";
import { AimHold } from "../src/aimHold";
import type { HoldPhase } from "../src/aimHold";
import type { TargetKind } from "../src/targets";

const at = (azimuthDeg: number, altitudeDeg: number) => ({ azimuthDeg, altitudeDeg });
const truth = at(180, 30);

/** A hold and its entry, at 50 frames per second. */
function setup(kind: TargetKind, afterUndo = false) {
  const hold = new AimHold();
  const entry = new AimEntry(kind, afterUndo);
  let t = 100;
  const run = (seconds: number, center = truth, seen: typeof truth | null = null): HoldPhase => {
    for (const end = t + seconds; t < end && hold.phase !== "locked"; t += 0.02) {
      hold.update(entry.frame(t, truth, center, seen));
      entry.after(t, hold.progress);
    }
    return hold.phase;
  };
  return { hold, entry, run };
}

describe("the tap", () => {
  test("a still phone locks on a star only after a tap", () => {
    const { entry, run } = setup("star");
    expect(run(10)).toBe("searching");
    expect(entry.asksForTap).toBe(true);
    entry.tap();
    expect(entry.asksForTap).toBe(false);
    expect(run(2)).toBe("locked");
  });

  test("at a wrong height it ends after 3 s", () => {
    const { entry, run } = setup("star");
    entry.tap();
    expect(run(TAP_WAIT_S - 0.2, at(180, 40))).toBe("wrongHeight");
    expect(entry.asksForTap).toBe(false);
    run(0.4, at(180, 40));
    expect(entry.asksForTap).toBe(true);
    // Later at the correct height, nothing locks without a new tap.
    expect(run(5)).toBe("searching");
  });

  test("it is good for one hold: an empty ring asks again", () => {
    const { entry, hold, run } = setup("star");
    entry.tap();
    run(0.5);
    expect(hold.progress).toBeGreaterThan(0);
    run(5, at(200, 30));
    expect(hold.progress).toBe(0);
    expect(entry.asksForTap).toBe(true);
  });

  test("the sun and the ridge never ask for it", () => {
    expect(new AimEntry("sun").asksForTap).toBe(false);
    expect(new AimEntry("ridge").asksForTap).toBe(false);
  });
});

describe("the moon", () => {
  test("a found moon locks without a tap, and hides the button", () => {
    const { entry, run } = setup("moon");
    run(0.5, truth, at(180.5, 30));
    expect(entry.asksForTap).toBe(false);
    expect(run(2, truth, at(180.5, 30))).toBe("locked");
  });

  test("a moon that the camera does not find locks with a tap", () => {
    const { entry, hold, run } = setup("moon");
    expect(run(3)).toBe("searching");
    expect(entry.asksForTap).toBe(true);
    entry.tap();
    expect(run(2)).toBe("locked");
    // The center of the ring is the measurement, so the error is the larger one.
    expect(hold.result!.errorDeg).toBeGreaterThanOrEqual(0.7);
  });

  test("a lamp beside the moon does not hide the button or stop the tap", () => {
    const lamps = [at(195, 30), at(181, 38)];
    for (const lamp of lamps) {
      const { entry, run } = setup("moon");
      run(0.5, truth, lamp);
      expect(entry.asksForTap).toBe(true);
      entry.tap();
      expect(run(2, truth, lamp)).toBe("locked");
    }
  });
});

describe("after an undo", () => {
  test("the sun in the ring does not lock again before it leaves the ring", () => {
    const { entry, run } = setup("sun", true);
    const sun = at(180.3, 30);
    expect(run(10, truth, sun)).toBe("searching");
    expect(entry.mustLeave).toBe(true);
    run(0.1, truth, at(190, 30));
    expect(entry.mustLeave).toBe(false);
    expect(run(2, truth, sun)).toBe("locked");
  });

  test("a short loss of the detection is not a leave, 0.5 s is one", () => {
    const { entry, run } = setup("sun", true);
    run(LEFT_AFTER_S - 0.1);
    run(0.1, truth, truth);
    run(LEFT_AFTER_S - 0.1);
    expect(entry.mustLeave).toBe(true);
    run(0.2);
    expect(entry.mustLeave).toBe(false);
  });

  test("a star needs only a new tap", () => {
    const { entry } = setup("star", true);
    expect(entry.mustLeave).toBe(false);
    expect(entry.asksForTap).toBe(true);
  });
});
