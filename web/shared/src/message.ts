// The message at the top of the screen: one line for a short time, with one action on request.

import { icon } from "./icons";

const SHOW_MS = 7000;
let timer: ReturnType<typeof setTimeout> | undefined;
let onGone: (() => void) | undefined;

export function showMessage(
  text: string | null,
  action?: { label: string; run(): void },
  showMs = SHOW_MS,
  /** A cross that closes the message. */
  close = false,
  /** Runs when the message goes, also when another message takes its place. */
  gone?: () => void,
): void {
  const before = onGone;
  onGone = text === null ? undefined : gone;
  before?.();
  const box = document.getElementById("message")!;
  clearTimeout(timer);
  box.textContent = text ?? "";
  box.classList.toggle("hidden", text === null);
  if (text === null) return;
  if (action) {
    const button = document.createElement("button");
    button.textContent = action.label;
    button.addEventListener("click", () => {
      showMessage(null);
      action.run();
    });
    box.append(button);
  }
  if (close) {
    const cross = document.createElement("button");
    cross.className = "cross";
    cross.innerHTML = icon("close");
    cross.setAttribute("aria-label", "Close");
    cross.addEventListener("click", () => showMessage(null));
    box.append(cross);
  }
  timer = setTimeout(() => showMessage(null), showMs);
}
