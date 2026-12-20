import { readFileSync } from "node:fs";
import { expect, test } from "vitest";
import { starFacts } from "../src/facts";

interface Case {
  ly: number;
  mag: number;
  year: number;
  facts: [string, string][];
}
const cases = JSON.parse(
  readFileSync(new URL("../../../../assets/stars/facts-cases.json", import.meta.url), "utf8"),
) as Case[];

test("the facts of the stars are the ones of the script", () => {
  expect(cases.length).toBeGreaterThan(80);
  for (const c of cases) expect(starFacts(c.ly, c.mag, c.year), JSON.stringify(c)).toEqual(c.facts);
});

test("the numbers at the edges", () => {
  const power = (ly: number, mag: number) => starFacts(ly, mag, 2026).at(-1)![1];
  // 10 parsecs: the magnitude is the absolute one.
  expect(power(32.6156, 4.83)).toBe("about the same as the Sun");
  expect(power(32.6156, 4.83 - 2.5)).toBe("about 10 times the Sun");
  // 9.96 times: the places come from the number before the rounding.
  expect(power(32.6156, 4.83 - 2.5 * Math.log10(9.96))).toBe("about 10.0 times the Sun");
  expect(power(32.6156, 4.83 + 5)).toBe("about 1% of the Sun");
  expect(starFacts(0, 1, 2026)).toEqual([["Distance", "not measured well"]]);
});
