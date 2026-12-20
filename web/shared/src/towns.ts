// The name of the nearest town, from the offline base map. The app asks no server for it.

import type { Observer } from "@almucantar/core";
import { decodeBaseMap, nearestPlace } from "./basemap";
import type { BaseMap } from "./basemap";

let map: Promise<BaseMap> | null = null;

/** The base map, loaded one time. */
export function loadBaseMap(url: string): Promise<BaseMap> {
  map ??= fetch(url)
    .then((r) => r.json())
    .then(decodeBaseMap);
  // A later call tries again.
  map.catch(() => (map = null));
  return map;
}

/** The name of the nearest town, or null if the map is not available. */
export async function townAt(url: string, at: Observer): Promise<string | null> {
  try {
    return nearestPlace((await loadBaseMap(url)).places, at)?.name ?? null;
  } catch {
    return null;
  }
}
