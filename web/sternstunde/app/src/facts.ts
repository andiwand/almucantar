// The facts that the app calculates for a star. The rules are the ones of `star_facts` in
// scripts/stars/build_stars.py, and assets/stars/facts-cases.json has the cases for the test.

import type { Fact } from "@almucantar/web-shared/stars";

/** The absolute V magnitude of the sun. */
const SUN_MAGNITUDE = 4.83;
const LY_PER_PARSEC = 3.26156;

const group = (value: number, places: number) =>
  value.toLocaleString("en-US", { minimumFractionDigits: places, maximumFractionDigits: places });

/** A number with some significant digits and a comma every three digits. */
function grouped(value: number, digits: number): string {
  // The places come from the number before the rounding, as in the script: 9.96 gives "10.0".
  const places = digits - 1 - Math.floor(Math.log10(value));
  return group(Number(value.toPrecision(digits)), Math.max(0, places));
}

/** `ly` is the distance in light years, or 0 if it is not known well. */
export function starFacts(ly: number, mag: number, year: number): Fact[] {
  if (!ly) return [["Distance", "not measured well"]];
  const facts: Fact[] = [
    ["Distance", `${ly < 100 ? ly.toFixed(1) : `about ${group(ly, 0)}`} light years`],
  ];
  const left = year - ly;
  if (ly < 30) facts.push(["Its light left", `in ${Math.floor(left + 0.5)}`]);
  else if (ly <= 1000) {
    const step = ly < 300 ? 10 : 50;
    facts.push(["Its light left", `around ${Math.floor(left / step + 0.5) * step}`]);
  }
  const absolute = mag - 5 * Math.log10(ly / LY_PER_PARSEC / 10);
  const power = 10 ** ((SUN_MAGNITUDE - absolute) / 2.5);
  const text =
    power >= 1.5
      ? `about ${grouped(power, power >= 1000 ? 1 : 2)} times the Sun`
      : power >= 0.67
        ? "about the same as the Sun"
        : `about ${grouped(power * 100, 1)}% of the Sun`;
  return [...facts, ["True brightness", text]];
}
