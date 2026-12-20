// The compass button, top right: quiet while the heading is sure, and yellow with "Line up" and the
// error when it is not (design/2026-12-20-implementation.md, section 3).

import { UNKNOWN_DEG, errorText, isUnsure } from "./heading";
import type { Heading } from "./heading";
import { compassIcon } from "./icons";
import type { Sensors } from "./sensors";

export const COMPASS_HTML = `<button id="compass" class="pill hidden"></button>`;

export interface CompassButton {
  /** True while the button is yellow. */
  readonly unsure: boolean;
  update(minutesPerDeg: number | null): void;
}

export function setupCompassButton(
  sensors: Sensors,
  heading: Heading,
  actions: { lineUp(): void; start(): void },
): CompassButton {
  const button = document.getElementById("compass") as HTMLButtonElement;
  let unsure = false;
  let key = "";
  // iOS gives the sensors only after a tap, also when the app has a place already.
  const mode = () =>
    sensors.active && heading.source
      ? unsure
        ? "unsure"
        : "sure"
      : sensors.needsPermission
        ? "start"
        : "none";
  button.addEventListener("click", () => (mode() === "start" ? actions.start() : actions.lineUp()));
  return {
    get unsure() {
      return unsure && sensors.active;
    },
    update(minutesPerDeg) {
      unsure = isUnsure(unsure, heading.sigmaDeg);
      const m = mode();
      const error =
        heading.sigmaDeg >= UNKNOWN_DEG
          ? "no direction yet"
          : errorText(heading.sigmaDeg, minutesPerDeg);
      const next = m === "unsure" ? `${m}${error}` : m;
      if (next === key) return;
      key = next;
      button.classList.toggle("hidden", m === "none");
      button.classList.toggle("unsure", m === "unsure" || m === "start");
      const text = m === "start" ? "Follow the phone" : m === "unsure" ? "Line up" : "";
      button.innerHTML =
        compassIcon(m !== "sure") +
        (text
          ? `<span>${text}${m === "unsure" ? `<i> · </i>${error.replace(" min", "&nbsp;min")}` : ""}</span>`
          : "");
      button.setAttribute(
        "aria-label",
        m === "sure"
          ? "The compass is lined up. Line up again"
          : m === "start"
            ? "Follow the phone"
            : error.startsWith("±")
              ? `Line up the compass, the error is ${error.replace("±", "plus or minus ")}`
              : `Line up the compass, ${error}`,
      );
    },
  };
}
