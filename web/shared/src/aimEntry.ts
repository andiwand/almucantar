// Decides which frames can start a hold (design/2026-12-20-implementation.md, sections 1 and 7). The
// camera finds the sun and the moon. For all other targets, and for a moon that the camera does not
// find, the user taps "It's in the ring": without that, a still phone at the correct height would
// lock on nothing. The Android apps have the same rules (AimEntry.kt). Pure code.

import type { Horizontal } from "@almucantar/core";
import { ALTITUDE_GATE_DEG, RING_DEG } from "./aimHold";
import type { HoldObservation } from "./aimHold";
import { angleBetweenDeg } from "./angles";
import type { TargetKind } from "./targets";

/** A tap that starts no hold, for example at a wrong height, ends after this time. */
export const TAP_WAIT_S = 3;
/** Without a detection for this time, the body left the ring. */
export const LEFT_AFTER_S = 0.5;

export class AimEntry {
  /** True if the button "It's in the ring" has a use now. */
  asksForTap: boolean;
  /** True after an undo, until the detected body left the ring one time. */
  mustLeave: boolean;
  private tapped = false;
  private started = false;
  private emptyS: number | null = null;
  private unseenS: number | null = null;

  constructor(
    private readonly kind: TargetKind | null,
    afterUndo = false,
  ) {
    this.mustLeave = afterUndo && (kind === "sun" || kind === "moon");
    this.asksForTap = this.needsTap && !this.mustLeave;
  }

  private get needsTap(): boolean {
    return this.kind !== null && this.kind !== "sun" && this.kind !== "ridge";
  }

  /** The user says that the target is in the ring. The tap is good for one hold. */
  tap(): void {
    this.tapped = true;
    this.started = false;
    this.emptyS = null;
    this.asksForTap = false;
  }

  /** The observation for the hold. `seen` is the body that the camera found, anywhere. */
  frame(
    timeS: number,
    truth: Horizontal,
    center: Horizontal,
    seen: Horizontal | null,
  ): HoldObservation {
    const inRing = !!seen && angleBetweenDeg(seen, center) <= RING_DEG;
    const found = inRing && Math.abs(seen.altitudeDeg - truth.altitudeDeg) <= ALTITUDE_GATE_DEG;
    if (this.mustLeave) {
      if (seen) this.unseenS = null;
      else this.unseenS ??= timeS;
      // A detection can fail for some frames, so a short loss is not a leave.
      if ((seen && !inRing) || (this.unseenS !== null && timeS - this.unseenS >= LEFT_AFTER_S))
        this.mustLeave = false;
    }
    this.asksForTap = this.needsTap && !this.tapped && !this.mustLeave && !found;
    const o = { timeS, truth, center };
    if (this.mustLeave) return { ...o, detected: null };
    if (this.kind !== "sun" && this.kind !== "moon") return { ...o, plausible: this.tapped };
    // A lamp beside the moon does not stop the user who sees the moon in the ring.
    return this.tapped && !found ? o : { ...o, detected: seen };
  }

  /** Takes the progress of the hold after each frame. An empty ring ends the tap. */
  after(timeS: number, progress: number): void {
    if (!this.tapped) return;
    if (progress > 0) {
      this.started = true;
      return;
    }
    this.emptyS ??= timeS;
    if (!this.started && timeS - this.emptyS < TAP_WAIT_S) return;
    this.tapped = false;
    this.asksForTap = this.needsTap && !this.mustLeave;
  }
}
