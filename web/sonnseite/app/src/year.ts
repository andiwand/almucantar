// The answer for the whole year: how high the sun is in one direction on each day, and the seasons
// when it is above a mark. Pure functions: the app gives the height of the sun on a day.

/** One day of a year, from 0. */
export interface YearPoint {
  day: number;
  /** The altitude of the sun in the direction of the mark, or null if it does not come there. */
  altitudeDeg: number | null;
}

/** A season when the sun is above the mark: the first and the last day, also over New Year. */
export interface Season {
  first: number;
  last: number;
}

const STEP_DAYS = 5;
const YEAR_S = 365 * 86400;

/** The next time of each date after `startS`, the first one that comes first. */
export const nextDates = (timesS: number[], startS: number): number[] =>
  timesS.map((t) => (t < startS ? t + YEAR_S : t)).sort((a, b) => a - b);

/** The answer in one sentence. `name` gives the text of a day. */
export function yearText(seasons: Season[], name: (day: number) => string): string {
  if (isWholeYear(seasons)) return "The sun is above your mark on every day of the year.";
  if (!seasons.length) return "The sun never gets above your mark in this direction.";
  const parts = seasons.map((s) => `from ${name(s.first)} to ${name(s.last)}`);
  return `The sun is above your mark ${parts.join(", and ")}.`;
}

export const isWholeYear = (seasons: Season[]): boolean =>
  seasons.length === 1 && seasons[0].last - seasons[0].first === 364;

export function yearCurve(
  altitudeOn: (day: number) => number | null,
  daysInYear = 365,
): YearPoint[] {
  const points: YearPoint[] = [];
  for (let day = 0; day < daysInYear; day += STEP_DAYS)
    points.push({ day, altitudeDeg: altitudeOn(day) });
  return points;
}

/**
 * The seasons with the sun above `markDeg`. An empty list is never, and one season from day 0 to
 * the last day is the whole year.
 */
export function seasonsAbove(
  curve: YearPoint[],
  markDeg: number,
  altitudeOn: (day: number) => number | null,
  daysInYear = 365,
): Season[] {
  const above = (altitude: number | null) => altitude !== null && altitude >= markDeg;
  const up = curve.map((p) => above(p.altitudeDeg));
  if (up.every((u) => u)) return [{ first: 0, last: daysInYear - 1 }];
  if (!up.some((u) => u)) return [];
  const mod = (day: number) => ((day % daysInYear) + daysInYear) % daysInYear;
  const n = curve.length;
  const starts: number[] = [];
  const ends: number[] = [];
  for (let i = 0; i < n; i++) {
    const next = (i + 1) % n;
    if (up[i] === up[next]) continue;
    // The exact day is between the two samples.
    const to = next ? curve[next].day : daysInYear;
    let day = curve[i].day + 1;
    while (day < to && above(altitudeOn(mod(day))) === up[i]) day++;
    if (up[next]) starts.push(mod(day));
    else ends.push(mod(day - 1));
  }
  // Each start belongs to the next end in the circle of the year.
  return starts.map((first) => {
    const last = ends.reduce((best, end) => (mod(end - first) < mod(best - first) ? end : best));
    return { first, last };
  });
}
