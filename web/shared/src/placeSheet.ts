// The sheet behind the place button: the name of the place, its day, and the ways to another place.

import { icon } from "./icons";
import type { PlacePanel } from "./placePanel";
import type { StoredPlace } from "./place";
import { setupSheet } from "./sheet";
import type { Sheet } from "./sheet";

export const PLACE_SHEET_HTML = `
<section id="place-sheet" class="sheet hidden" role="dialog" aria-label="Place" tabindex="-1">
  <button class="grip" aria-label="Close"></button>
  <h2 id="sheet-place"></h2>
  <p id="sheet-source" class="soft"></p>
  <p id="sheet-day"></p>
  <button id="search-place" class="row">${icon("search")}<span>Another town</span>${icon("chevron")}</button>
  <button id="my-location" class="row">${icon("pin")}<span>Use my location</span>${icon("chevron")}</button>
  <button id="map-place" class="row">${icon("map")}<span>Choose on the map</span>${icon("chevron")}</button>
  <button id="keep-place" class="row">${icon("download")}<span>Keep the terrain offline<small id="kept-status" class="soft"></small></span>${icon("chevron")}</button>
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
}

export function setupPlaceSheet(deps: PlaceSheetDeps): Sheet {
  const $ = (id: string) => document.getElementById(id)!;
  const sheet = setupSheet($("place-sheet"));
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
  return sheet;
}
