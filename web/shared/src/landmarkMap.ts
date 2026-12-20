// The map to pick a landmark for the alignment: the offline base map, a tap, or the name of a town.

import type { Observer } from "@almucantar/core";
import {
  decodeBaseMap,
  drawBaseMap,
  fromWorld,
  nearestPlace,
  screenToPlace,
  searchPlaces,
  toWorld,
} from "./basemap";
import type { BaseMap, MapView } from "./basemap";
import { MAX_LANDMARK_ERROR_DEG, landmarkErrorDeg } from "./aimText";
import { distanceM } from "./terrain";

export interface Landmark {
  at: Observer;
  name: string;
  km: number;
  /** The error of the place of the user and of the point on the map, in meters. */
  errorM: number;
}

export interface LandmarkMapDeps {
  baseMapUrl: string;
  observer(): Observer;
  /** The error of the place of the user, in meters. */
  errorM(): number;
  onPick(landmark: Landmark): void;
  onCancel(): void;
}

/** A finger hits the map within these pixels. */
const TAP_ERROR_PX = 4;
/** The width of a pixel of the map at the zoom 0 on the equator, in meters. */
const METERS_PER_PIXEL = 156_543;
const HINT = "Tap a thing that you can see from here, some kilometers away.";

export function setupLandmarkMap(deps: LandmarkMapDeps): { open(): void } {
  const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
  const panel = $("landmark");
  const canvas = $<HTMLCanvasElement>("landmark-map");
  const search = $<HTMLInputElement>("landmark-search");
  const results = $("landmark-results");
  const hint = $("landmark-hint");
  let baseMap: BaseMap | null = null;
  let view: MapView = { lon: 0, lat: 0, zoom: 10 };

  function draw() {
    const [w, h] = [canvas.clientWidth, canvas.clientHeight];
    if (!baseMap || !w) return;
    const dpr = window.devicePixelRatio || 1;
    [canvas.width, canvas.height] = [Math.round(w * dpr), Math.round(h * dpr)];
    const ctx = canvas.getContext("2d")!;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    drawBaseMap(ctx, baseMap, view, w, h, deps.observer());
  }

  function close() {
    panel.classList.add("hidden");
  }

  function pick(at: Observer, name?: string) {
    const distance = distanceM(deps.observer(), at);
    const tapM = name
      ? 0
      : (TAP_ERROR_PX * METERS_PER_PIXEL * Math.cos((at.latitudeDeg * Math.PI) / 180)) /
        2 ** view.zoom;
    const errorM = deps.errorM() + tapM;
    if (landmarkErrorDeg(errorM, distance) > MAX_LANDMARK_ERROR_DEG) {
      hint.textContent = "Pick something farther away";
      return;
    }
    close();
    const near = baseMap && nearestPlace(baseMap.places, at);
    const label = name ?? (near && distanceM(near2(near), at) < 2000 ? near.name : "the landmark");
    deps.onPick({ at, name: label, km: distance / 1000, errorM });
  }
  const near2 = (p: { lat: number; lon: number }): Observer => ({
    latitudeDeg: p.lat,
    longitudeDeg: p.lon,
  });

  function showResults() {
    const found = baseMap ? searchPlaces(baseMap.places, search.value, 6) : [];
    results.classList.toggle("hidden", found.length === 0);
    results.replaceChildren(
      ...found.map((p) => {
        const b = document.createElement("button");
        b.textContent = `${p.name}, ${p.country}`;
        b.addEventListener("click", () => {
          search.value = "";
          showResults();
          pick(near2(p), p.name);
        });
        return b;
      }),
    );
  }
  search.addEventListener("input", showResults);

  let drag: { x: number; y: number; moved: boolean } | null = null;
  canvas.addEventListener("pointerdown", (e) => {
    drag = { x: e.clientX, y: e.clientY, moved: false };
    canvas.setPointerCapture(e.pointerId);
  });
  canvas.addEventListener("pointermove", (e) => {
    if (!drag) return;
    const [dx, dy] = [e.clientX - drag.x, e.clientY - drag.y];
    if (!drag.moved && Math.hypot(dx, dy) < 5) return;
    const [x, y] = toWorld(view.lon, view.lat, view.zoom);
    const [lon, lat] = fromWorld(x - dx, y - dy, view.zoom);
    view = { ...view, lon, lat };
    drag = { x: e.clientX, y: e.clientY, moved: true };
    draw();
  });
  canvas.addEventListener("pointerup", (e) => {
    const r = canvas.getBoundingClientRect();
    if (drag && !drag.moved)
      pick(screenToPlace(view, r.width, r.height, e.clientX - r.left, e.clientY - r.top));
    drag = null;
  });
  canvas.addEventListener("pointercancel", () => (drag = null));
  const zoom = (step: number) => {
    view = { ...view, zoom: Math.max(4, Math.min(14, view.zoom + step)) };
    draw();
  };
  canvas.addEventListener(
    "wheel",
    (e) => {
      e.preventDefault();
      zoom(-Math.sign(e.deltaY) * 0.5);
    },
    { passive: false },
  );
  $("landmark-in").addEventListener("click", () => zoom(1));
  $("landmark-out").addEventListener("click", () => zoom(-1));
  const cancel = () => {
    close();
    deps.onCancel();
  };
  $("landmark-close").addEventListener("click", cancel);
  panel.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    e.preventDefault();
    cancel();
  });
  window.addEventListener("resize", () => {
    if (!panel.classList.contains("hidden")) draw();
  });

  return {
    open() {
      const at = deps.observer();
      view = { lon: at.longitudeDeg, lat: at.latitudeDeg, zoom: 10 };
      hint.textContent = HINT;
      panel.classList.remove("hidden");
      panel.focus?.({ preventScroll: true });
      draw();
      if (baseMap) return;
      fetch(deps.baseMapUrl)
        .then(async (r) => {
          baseMap = decodeBaseMap(await r.json());
          draw();
        })
        .catch(() => (hint.textContent = "The map is not available."));
    },
  };
}
