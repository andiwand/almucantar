// The gear at the top right, and the sheet "Settings": the switches of the app, the camera lens, the
// privacy, and the sources. It is one sheet (design/2026-12-20-implementation.md, section 8).

import { icon } from "./icons";
import { setupSheet } from "./sheet";
import type { Sheet } from "./sheet";

export const SETTINGS_BUTTON_HTML = `<button id="settings" class="round" aria-label="Settings">${icon("gear")}</button>`;

/** A switch of a setting. `id` is the id of its checkbox. */
export const switchRow = (id: string, label: string, note = ""): string =>
  `<label class="switch"><span>${label}${note}</span><input id="${id}" type="checkbox" role="switch" /></label>`;

export const TERRAIN_SWITCH = switchRow(
  "terrain-on",
  "Mountains on the horizon",
  '<small id="terrain-status" class="soft"></small>',
);

/** The privacy policy of the website. It is a relative link, so it works for each deployment. */
const PRIVACY_ROW = `<a class="row" href="../../privacy/" target="_blank" rel="noopener"><span>Privacy policy</span>${icon("chevron")}</a>`;

export interface SettingsHtml {
  /** The rows before all the others. */
  first?: string;
  /** The switches of "This view". */
  view?: string;
  /** The thing of the old alignment, for example "the sun". Without it, the row is not there. */
  tap?: string;
  /** The sources that only this app has, as HTML. */
  sources?: string;
}

export const settingsSheetHtml = ({
  first = "",
  view = "",
  tap,
  sources = "",
}: SettingsHtml): string => `
<section id="settings-sheet" class="sheet hidden" role="dialog" aria-label="Settings" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2>Settings</h2>
  ${first}
  ${view && `<h3>This view</h3>${view}`}
  <h3>Camera lens</h3>
  <p class="soft">If the sky fits in the middle of the camera image but not at its edges, change the field of view.</p>
  <label><span class="soft">Field of view <b id="fov-label"></b></span><input id="fov" type="range" min="40" max="100" /></label>
  ${tap ? `<button id="tap-align" class="row"><span>Line up with a tap<small class="soft">On ${tap} in the camera image, for a comparison</small></span>${icon("chevron")}</button>` : ""}
  <h3>About</h3>
  ${PRIVACY_ROW}
  <p class="soft sources">Terrain: <a href="https://registry.opendata.aws/terrain-tiles/" target="_blank" rel="noopener">Terrain Tiles on AWS</a>
  (<a href="https://github.com/tilezen/joerd/blob/master/docs/attribution.md" target="_blank" rel="noopener">sources and attribution</a>).
  Map: Natural Earth. ${sources}</p>
</section>`;

export interface Settings {
  readonly sheet: Sheet;
  /** The horizontal field of view of the camera, in degrees. */
  readonly fovDeg: number;
}

/** `fovKey` is the key of the setting of the field of view. */
export function setupSettings(fovKey: string, tapAlign?: () => void): Settings {
  const $ = (id: string) => document.getElementById(id)!;
  const sheet = setupSheet($("settings-sheet"));
  let fovDeg = Number(localStorage.getItem(fovKey)) || 65;
  if (tapAlign)
    $("tap-align").addEventListener("click", () => {
      sheet.hide();
      tapAlign();
    });
  const input = $("fov") as HTMLInputElement;
  const show = () => ($("fov-label").textContent = `${fovDeg}°`);
  input.value = String(fovDeg);
  show();
  input.addEventListener("input", () => {
    fovDeg = Number(input.value);
    localStorage.setItem(fovKey, String(fovDeg));
    show();
  });
  return {
    sheet,
    get fovDeg() {
      return fovDeg;
    },
  };
}

/** Connects a switch to a setting in localStorage. */
export function setupSwitch(
  id: string,
  key: string,
  on: boolean,
  change: (on: boolean) => void,
): void {
  const box = document.getElementById(id) as HTMLInputElement;
  box.checked = on;
  box.addEventListener("change", () => {
    localStorage.setItem(key, String(box.checked));
    change(box.checked);
  });
}
