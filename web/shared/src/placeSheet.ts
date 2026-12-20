// The sheet behind the place button, and the sheet of the camera lens. The apps add their own
// switches and texts.

import { icon } from "./icons";
import type { PlacePanel } from "./placePanel";
import type { StoredPlace } from "./place";
import { setupSheet } from "./sheet";
import type { Sheet } from "./sheet";

/** A switch of a setting. `id` is the id of its checkbox. */
export const switchRow = (id: string, label: string, note = ""): string =>
  `<label class="switch"><span>${label}${note}</span><input id="${id}" type="checkbox" role="switch" /></label>`;

export const placeSheetHtml = (settings: string): string => `
<section id="place-sheet" class="sheet hidden" role="dialog" aria-label="Place and view" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2 id="sheet-place"></h2>
  <p id="sheet-source" class="soft"></p>
  <p id="sheet-day"></p>
  <div class="place-rows">
    <button id="search-place" class="row">${icon("search")}<span>Another town</span>${icon("chevron")}</button>
    <button id="my-location" class="row">${icon("pin")}<span>Use my location</span>${icon("chevron")}</button>
    <button id="map-place" class="row">${icon("map")}<span>Choose on the map</span>${icon("chevron")}</button>
    <button id="keep-place" class="row">${icon("download")}<span>Keep the terrain offline<small id="kept-status" class="soft"></small></span>${icon("chevron")}</button>
  </div>
  <div class="view-rows">
    <h3>This view</h3>
    ${settings}
    <button id="lens" class="row">${icon("lens")}<span>Camera lens, privacy, sources</span>${icon("chevron")}</button>
  </div>
</section>`;

export const TERRAIN_SWITCH = switchRow(
  "terrain-on",
  "Mountains on the horizon",
  '<small id="terrain-status" class="soft"></small>',
);

/** The privacy policy of the website. It is a relative link, so it works for each deployment. */
export const PRIVACY_ROW = `<a class="row" href="../../privacy/" target="_blank" rel="noopener"><span>Privacy policy</span>${icon("chevron")}</a>`;

/** `what` is the thing of the old alignment, for example "the sun". */
export const lensSheetHtml = (what: string, sources: string): string => `
<section id="lens-sheet" class="sheet hidden" role="dialog" aria-label="Camera lens, privacy, sources" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2>Camera lens</h2>
  <p class="soft">If the sky fits in the middle of the camera image but not at its edges, change the field of view.</p>
  <label><span class="soft">Field of view <b id="fov-label"></b></span><input id="fov" type="range" min="40" max="100" /></label>
  <button id="tap-align" class="row"><span>Line up with a tap<small class="soft">On ${what} in the camera image, for a comparison</small></span>${icon("chevron")}</button>
  <h3>Privacy</h3>
  ${PRIVACY_ROW}
  <h3>Sources</h3>
  <p class="soft">Terrain: <a href="https://registry.opendata.aws/terrain-tiles/" target="_blank" rel="noopener">Terrain Tiles on AWS</a>
  (<a href="https://github.com/tilezen/joerd/blob/master/docs/attribution.md" target="_blank" rel="noopener">sources and attribution</a>).
  Map: Natural Earth. ${sources}</p>
</section>`;

export const placeSource = (place: StoredPlace): string =>
  place.probable
    ? "A guess from your time zone"
    : place.manual
      ? "The place you chose"
      : "From your location";

export interface PlaceSheetDeps {
  panel(): PlacePanel;
  useLocation(): void;
  tapAlign(): void;
  /** The key of the setting of the field of view. */
  fovKey: string;
}

export interface PlaceSheet {
  readonly sheet: Sheet;
  /** The horizontal field of view of the camera, in degrees. */
  readonly fovDeg: number;
}

export function setupPlaceSheet(deps: PlaceSheetDeps): PlaceSheet {
  const $ = (id: string) => document.getElementById(id)!;
  const sheet = setupSheet($("place-sheet"));
  const lensSheet = setupSheet($("lens-sheet"));
  let fovDeg = Number(localStorage.getItem(deps.fovKey)) || 65;
  $("place").addEventListener("click", () => {
    $("kept-status").textContent = deps.panel().keptText();
    sheet.show();
  });
  const openMap = (first: "search" | "map" | "keep") => () => {
    sheet.hide();
    deps.panel().open(first);
  };
  $("search-place").addEventListener("click", openMap("search"));
  $("map-place").addEventListener("click", openMap("map"));
  $("keep-place").addEventListener("click", openMap("keep"));
  $("my-location").addEventListener("click", () => {
    sheet.hide();
    deps.useLocation();
  });
  $("lens").addEventListener("click", () => {
    sheet.hide();
    lensSheet.show();
  });
  $("tap-align").addEventListener("click", () => {
    lensSheet.hide();
    deps.tapAlign();
  });
  const input = $("fov") as HTMLInputElement;
  const show = () => ($("fov-label").textContent = `${fovDeg}°`);
  input.value = String(fovDeg);
  show();
  input.addEventListener("input", () => {
    fovDeg = Number(input.value);
    localStorage.setItem(deps.fovKey, String(fovDeg));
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
