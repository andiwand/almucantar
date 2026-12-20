// A sheet from the bottom of the screen: the place, the settings, the details of an answer. The
// markup is a <section class="sheet hidden" id="..."> in the page. Escape, the grab handle, and a
// tap beside the sheet close it.

import { showMessage } from "./message";
import { gestureOf } from "./strip";

/** A pull this long opens or closes a sheet. */
const PULL_PX = 18;

export interface Sheet {
  readonly open: boolean;
  show(): void;
  hide(): void;
}

export function setupSheet(element: HTMLElement, onClose: () => void = () => {}): Sheet {
  let last: HTMLElement | null = null;
  const scrim = document.getElementById("scrim");
  const sheet: Sheet = {
    get open() {
      return !element.classList.contains("hidden");
    },
    show() {
      if (sheet.open) return;
      // An old message would cover the sheet.
      showMessage(null);
      last = document.activeElement as HTMLElement | null;
      element.classList.remove("hidden");
      scrim?.classList.remove("hidden");
      element.scrollTop = 0;
      element.focus?.({ preventScroll: true });
    },
    hide() {
      if (!sheet.open) return;
      element.classList.add("hidden");
      scrim?.classList.add("hidden");
      // The focus goes back to the control that opened the sheet.
      last?.focus?.({ preventScroll: true });
      onClose();
    },
  };
  element.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    // The page can have its own Escape, for example to go back.
    e.preventDefault();
    sheet.hide();
  });
  scrim?.addEventListener("click", () => sheet.hide());
  const grip = element.querySelector?.<HTMLElement>(".grip");
  if (grip)
    onPull(
      grip,
      (up) => !up && sheet.hide(),
      () => sheet.hide(),
    );
  return sheet;
}

/**
 * The dock: a vertical pull that starts anywhere on it, also on its strip. The grab handle has its
 * own pull, and the open part (`.fold`) scrolls. A pull that starts on a button is not a tap on the button.
 */
export function onDockPull(dock: HTMLElement, pull: (up: boolean) => void) {
  let start: { x: number; y: number } | null = null;
  let vertical = false;
  let pulled = false;
  dock.addEventListener("pointerdown", (e) => {
    pulled = vertical = false;
    const own = (e.target as HTMLElement | null)?.closest?.(".grip, .fold");
    start = own ? null : { x: e.clientX, y: e.clientY };
  });
  window.addEventListener("pointermove", (e) => {
    if (!start) return;
    const dy = e.clientY - start.y;
    const gesture = vertical ? "pull" : gestureOf(e.clientX - start.x, dy);
    // A strip takes a sideways drag.
    if (gesture === "drag") start = null;
    vertical = gesture === "pull";
    if (!vertical || Math.abs(dy) < PULL_PX) return;
    pulled = true;
    start = null;
    pull(dy < 0);
  });
  for (const type of ["pointerup", "pointercancel"])
    window.addEventListener(type, () => (start = null));
  dock.addEventListener(
    "click",
    (e) => {
      if (pulled) e.stopPropagation();
      pulled = false;
    },
    { capture: true },
  );
}

/** A grab handle: a pull up or down, and a tap (also with the keyboard, because it is a button). */
export function onPull(handle: HTMLElement, pull: (up: boolean) => void, tap: () => void) {
  let start: number | null = null;
  let pulled = false;
  handle.addEventListener("pointerdown", (e) => {
    start = e.clientY;
    pulled = false;
    handle.setPointerCapture(e.pointerId);
  });
  handle.addEventListener("pointermove", (e) => {
    if (start === null || Math.abs(e.clientY - start) < PULL_PX) return;
    pulled = true;
    pull(e.clientY < start);
    start = null;
  });
  handle.addEventListener("pointercancel", () => (start = null));
  handle.addEventListener("click", () => {
    start = null;
    if (!pulled) tap();
    pulled = false;
  });
}
