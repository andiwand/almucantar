// What the alignment says. The table is in design/2026-12-20-implementation.md, section 2, and it is
// the same on Android and iOS. Pure functions.

import type { HoldPhase } from "./aimHold";
import type { TargetKind } from "./targets";

export const SUN_WARNING = "Look at the screen, not at the sun";
/** A longer error is easier to read in degrees. */
const MAX_MINUTES = 90;

export interface AimText {
  title: string;
  text: string;
  /** The warning of the sun, if the second line has another text. */
  warning: string;
}

const capital = (text: string) => text.charAt(0).toUpperCase() + text.slice(1);

/** The text for a target. `where` says where it is, for example "Two fists up, southeast". */
export function aimText(o: {
  kind: TargetKind;
  /** The name in a sentence: "the sun", "Sirius". */
  name: string;
  phase: HoldPhase;
  where: string;
  /** True for a moment after an undo. `mustLeave`: the body is still in the ring. */
  undone?: boolean;
  mustLeave?: boolean;
}): AimText {
  const { kind, name } = o;
  const [title, text] = ((): [string, string] => {
    if (o.undone)
      return [
        "The old heading is back",
        o.mustLeave ? "Turn away and aim again" : kind === "ridge" ? "" : "Aim again",
      ];
    if (kind === "ridge") return ["Drag the line onto the ridge", ""];
    switch (o.phase) {
      case "holding":
      case "locked":
        return ["Hold still", ""];
      case "moving":
        return ["Hold a little stiller", `Keep ${name} in the ring`];
      case "lost":
        return [`${capital(name)} went away`, `Hold on, it continues when ${name} is back`];
      case "wrongHeight":
        return [`That isn't ${name}`, "It is too high or too low"];
      default:
        return [`Put ${name} in the ring`, kind === "sun" ? "" : o.where];
    }
  })();
  // While the target is the sun, the warning is always there.
  if (kind !== "sun") return { title, text, warning: "" };
  return text ? { title, text, warning: SUN_WARNING } : { title, text: SUN_WARNING, warning: "" };
}

/**
 * How far the heading was off. `word` is "path" in Sonnseite and "sky" in the other apps. The sun
 * needs `minutesPerDeg` for one degree, or null for a text in degrees only.
 */
export function offText(
  turnedDeg: number,
  word: "path" | "sky",
  minutesPerDeg: number | null = null,
  sigmaBeforeDeg = 0,
): string {
  if (sigmaBeforeDeg > 90) return "The app knows the direction now";
  const off = Math.abs(turnedDeg);
  if (off < 1) return "It was right already";
  const minutes = minutesPerDeg === null ? Infinity : Math.round(off * minutesPerDeg);
  const time =
    minutes >= 1 && minutes <= MAX_MINUTES
      ? `, about ${minutes} ${minutes === 1 ? "minute" : "minutes"}`
      : "";
  return `The ${word} was ${Math.round(off)}° off${time}`;
}

/** A landmark or a ridge with a larger error is refused. */
export const MAX_LANDMARK_ERROR_DEG = 5;
/** A landmark is near the horizon, so a phone that points higher does not aim at it. */
export const MAX_LANDMARK_ALTITUDE_DEG = 25;

/** The error of the direction to a landmark: an error e of the places at a distance d is atan(e/d). */
export const landmarkErrorDeg = (errorM: number, distanceM: number): number =>
  (Math.atan2(errorM, Math.max(1, distanceM)) * 180) / Math.PI;

/** The hand puts the line on the ridge with this error. */
const RIDGE_HAND_DEG = 1;
/** The usual distance of a ridge on the horizon. */
const RIDGE_DISTANCE_M = 10_000;

/** The error of the ridge: the terrain line is the one of a place with the error `placeErrorM`. */
export const ridgeErrorDeg = (placeErrorM: number): number =>
  Math.hypot(RIDGE_HAND_DEG, landmarkErrorDeg(placeErrorM, RIDGE_DISTANCE_M));
