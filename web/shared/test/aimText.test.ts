import { expect, test } from "vitest";
import {
  MAX_LANDMARK_ERROR_DEG,
  SUN_WARNING,
  aimText,
  landmarkErrorDeg,
  offText,
  ridgeErrorDeg,
} from "../src/aimText";
import type { HoldPhase } from "../src/aimHold";

const sun = (phase: HoldPhase) => aimText({ kind: "sun", name: "the sun", phase, where: "" });
const star = (phase: HoldPhase) =>
  aimText({ kind: "star", name: "Sirius", phase, where: "Two fists up, southeast" });

test("the texts are the ones of the table", () => {
  expect(sun("searching").title).toBe("Put the sun in the ring");
  expect(star("searching")).toEqual({
    title: "Put Sirius in the ring",
    text: "Two fists up, southeast",
    warning: "",
  });
  expect(star("holding")).toEqual({ title: "Hold still", text: "", warning: "" });
  expect(star("moving")).toMatchObject({
    title: "Hold a little stiller",
    text: "Keep Sirius in the ring",
  });
  expect(sun("lost")).toMatchObject({
    title: "The sun went away",
    text: "Hold on, it continues when the sun is back",
  });
  expect(sun("wrongHeight")).toMatchObject({
    title: "That isn't the sun",
    text: "It is too high or too low",
  });
  expect(aimText({ kind: "ridge", name: "the ridge", phase: "searching", where: "" })).toEqual({
    title: "Drag the line onto the ridge",
    text: "",
    warning: "",
  });
});

test("the warning of the sun is there in each phase, one time", () => {
  for (const phase of ["searching", "holding", "moving", "lost", "wrongHeight"] as const) {
    const { text, warning } = sun(phase);
    expect([text, warning].filter((line) => line === SUN_WARNING)).toHaveLength(1);
  }
  const undone = { kind: "sun", name: "the sun", phase: "searching", where: "" } as const;
  expect(aimText({ ...undone, undone: true, mustLeave: true })).toEqual({
    title: "The old heading is back",
    text: "Turn away and aim again",
    warning: SUN_WARNING,
  });
});

test("the result says how far the heading was off", () => {
  expect(offText(11, "path", 3.45)).toBe("The path was 11° off, about 38 minutes");
  expect(offText(-11.2, "sky")).toBe("The sky was 11° off");
  expect(offText(40, "path", 4)).toBe("The path was 40° off");
  expect(offText(0.9, "path", 4)).toBe("It was right already");
  expect(offText(120, "sky", null, 180)).toBe("The app knows the direction now");
});

test("a near landmark with a rough place has a large error", () => {
  expect(landmarkErrorDeg(25, 5000)).toBeCloseTo(0.286, 2);
  expect(landmarkErrorDeg(505, 3000)).toBeGreaterThan(MAX_LANDMARK_ERROR_DEG);
  expect(landmarkErrorDeg(505, 10_000)).toBeLessThan(MAX_LANDMARK_ERROR_DEG);
});

test("the error of the ridge has the error of the place", () => {
  expect(ridgeErrorDeg(0)).toBe(1);
  expect(ridgeErrorDeg(505)).toBeCloseTo(3.06, 2);
});
