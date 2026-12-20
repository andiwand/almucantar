// The text of the bubble at the mark. Pure functions.

export interface MarkText {
  title: string;
  text: string;
  /** True for a title that is not an exact time. */
  small: boolean;
}

export function markText(o: {
  /** The time when the sun is in the direction of the mark, and its altitude, or null. */
  crossing: { unixUtc: number; altitudeDeg: number } | null;
  markAltitudeDeg: number;
  /** The altitude of the mountains in that direction, or NaN without them. */
  groundDeg: number;
  /** The error in minutes while the heading is not sure, else null. */
  roughMinutes: number | null;
  time(unixS: number): string;
}): MarkText {
  const { crossing, roughMinutes } = o;
  if (!crossing) return { title: "No sun here", text: "on this day", small: true };
  // A sun that nobody sees comes before the error of its time.
  const unseen =
    crossing.altitudeDeg < 0
      ? "sun below the horizon"
      : crossing.altitudeDeg < o.groundDeg
        ? "sun behind the mountains"
        : null;
  if (roughMinutes !== null) {
    return {
      title: `about ${o.time(Math.round(crossing.unixUtc / 300) * 300)}`,
      text:
        unseen ??
        (roughMinutes <= 90
          ? `${Math.round(roughMinutes)} min either way`
          : "the compass is too rough"),
      small: true,
    };
  }
  const above = crossing.altitudeDeg - o.markAltitudeDeg;
  const text =
    unseen ??
    (Math.abs(above) <= 0.5
      ? "sun at your mark"
      : above > 0
        ? "sun above your mark"
        : "sun below your mark");
  return { title: o.time(crossing.unixUtc), text, small: false };
}
