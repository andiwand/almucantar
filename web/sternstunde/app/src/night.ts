// The curves over a night, from noon to noon: pairs of the minutes after noon and the altitude.

type Curve = [number, number][];

/** The altitude of the sun at the sunset and the sunrise, with the refraction in the altitude. */
export const SUNSET_DEG = -0.27;

const at = ([x0, y0]: [number, number], [x1, y1]: [number, number], y: number) =>
  x0 + ((x1 - x0) * (y - y0)) / (y1 - y0);

/** The minutes when the curve goes below and above a height, or null. */
export function crossings(curve: Curve, heightDeg: number) {
  let down: number | null = null;
  let up: number | null = null;
  for (let i = 1; i < curve.length; i++) {
    const [a, b] = [curve[i - 1], curve[i]];
    if (a[1] >= heightDeg === b[1] >= heightDeg) continue;
    const minute = Math.round(at(a, b, heightDeg));
    if (a[1] >= heightDeg) down ??= minute;
    else up = minute;
  }
  return { down, up };
}

/** The part of a curve between two minutes, with a point at both ends. */
export function between(curve: Curve, from: number, to: number): Curve {
  const end = (minute: number): Curve => {
    const i = curve.findIndex(([m]) => m >= minute);
    if (i < 0) return [];
    if (i === 0 || curve[i][0] === minute) return [[minute, curve[i][1]]];
    const [[x0, y0], [x1, y1]] = [curve[i - 1], curve[i]];
    return [[minute, y0 + ((y1 - y0) * (minute - x0)) / (x1 - x0)]];
  };
  return [...end(from), ...curve.filter(([m]) => m > from && m < to), ...end(to)];
}
