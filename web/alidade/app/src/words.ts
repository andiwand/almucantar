// The words of a shot (design/2026-12-20-implementation.md, section 7), and the links to the map apps.
// Pure functions.

import { escapeHtml } from "@almucantar/web-shared/html";
import type { SubjectId } from "./search";

/** The light in one word, from the airless altitude of the sun and its direction. */
export function lightWord(sunDeg: number, sinks: boolean): string {
  if (sunDeg >= 0) return "Daylight";
  if (sunDeg < -18) return "Night";
  return sinks ? "Dusk" : "Dawn";
}

export function moonWord(fraction: number): string {
  if (fraction >= 0.97) return "full moon";
  return fraction < 0.1 ? "thin crescent" : `${Math.round(fraction * 100)}% lit`;
}

/** "Peak to the ENE" in a sentence: "the peak to the ENE". The name of a landmark stays. */
export const inSentence = (name: string): string =>
  name.startsWith("Peak to the ") ? `the p${name.slice(1)}` : name;

/** "the moon", "the Milky Way", but "Venus". */
export const theSubject = (id: SubjectId, name: string): string =>
  id === "milkyway"
    ? `the ${name}`
    : id === "moon" || id === "sun"
      ? `the ${name.toLowerCase()}`
      : name;

/** Moon behind Großglockner. */
export const titleOf = (subject: string, target: string | null): string =>
  target === null ? `${subject} over the horizon` : `${subject} behind ${inSentence(target)}`;

/** The two lines below the date of a shot, as HTML. */
export const shotLines = (what: string, details: string[]): string =>
  `${escapeHtml(what)}<br />${details.filter(Boolean).map(escapeHtml).join(", ")}`;

/** The phone is at a spot within this distance, or within the error of its location. */
const NEAR_M = 300;
export const isAtSpot = (distanceM: number, accuracyM: number): boolean =>
  distanceM <= Math.max(NEAR_M, accuracyM);

/**
 * The ways to the spot. On Android, a "geo" link lets the user choose the map app. The others have
 * no such link, so the app asks.
 */
export function mapLinks(
  latitudeDeg: number,
  longitudeDeg: number,
  userAgent: string,
): { name: string; url: string }[] {
  const at = `${latitudeDeg.toFixed(5)},${longitudeDeg.toFixed(5)}`;
  if (/Android/.test(userAgent)) return [{ name: "Map app", url: `geo:${at}?q=${at}` }];
  const all = [
    { name: "Google Maps", url: `https://www.google.com/maps/dir/?api=1&destination=${at}` },
    { name: "OpenStreetMap", url: `https://www.openstreetmap.org/directions?to=${at}` },
  ];
  // An iPad says that it is a Mac.
  return /iPhone|iPad|Mac OS/.test(userAgent)
    ? [{ name: "Apple Maps", url: `https://maps.apple.com/?daddr=${at}` }, ...all]
    : all;
}
