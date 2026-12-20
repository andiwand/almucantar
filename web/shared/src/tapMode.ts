// "Line up with a tap": the next tap on the camera image is the object. The message shows this mode,
// so the mode ends when the message goes: after "Cancel", after a time, or for another message.

import { showMessage } from "./message";

/** The user has this time to find the object in the image. */
const WAIT_MS = 60_000;

export class TapMode {
  private on = false;

  get active(): boolean {
    return this.on;
  }

  start(text: string): void {
    showMessage(text, { label: "Cancel", run: () => {} }, WAIT_MS, false, () => (this.on = false));
    this.on = true;
  }

  stop(): void {
    if (this.on) showMessage(null);
  }

  /** Each frame: the mode needs the camera, the sky of now, and no other alignment. */
  check(possible: boolean): void {
    if (!possible) this.stop();
  }
}
