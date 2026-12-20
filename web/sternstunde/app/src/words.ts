// The words for the things in the sky (design/2026-12-20-implementation.md, section 7).

/** The color of a star from its color index B−V. */
export function starColorWord(bv: number): string {
  if (bv < -0.02) return "Blue";
  if (bv < 0.3) return "White";
  if (bv < 1) return "Yellow";
  return bv < 1.6 ? "Orange" : "Red";
}

/** A thing that the eye does not see easily needs binoculars. */
export const needsBinoculars = (mag: number | null): boolean => mag !== null && mag >= 5.3;

export const planetKind = (mag: number): string =>
  needsBinoculars(mag) ? "Planet for binoculars" : "Planet";
