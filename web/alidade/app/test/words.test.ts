import { expect, test, vi } from "vitest";
import {
  inSentence,
  isAtSpot,
  lightWord,
  mapLinks,
  moonWord,
  shotLines,
  theSubject,
  titleOf,
} from "../src/words";

vi.mock("@almucantar/core", () => ({ Body: {}, EclipseKind: {} }));

test("the light is one word", () => {
  expect(lightWord(0, true)).toBe("Daylight");
  expect(lightWord(-5, true)).toBe("Dusk");
  expect(lightWord(-17, false)).toBe("Dawn");
  expect(lightWord(-18.1, false)).toBe("Night");
});

test("the moon has a word at both ends", () => {
  expect(moonWord(0.97)).toBe("full moon");
  expect(moonWord(0.78)).toBe("78% lit");
  expect(moonWord(0.1)).toBe("10% lit");
  expect(moonWord(0.09)).toBe("thin crescent");
});

test("the titles name the subject and the landmark", () => {
  expect(titleOf("Moon", "Großglockner")).toBe("Moon behind Großglockner");
  expect(titleOf("Moon", "Peak to the ENE")).toBe("Moon behind the peak to the ENE");
  expect(titleOf("Venus", null)).toBe("Venus over the horizon");
  expect(inSentence("Peak 7")).toBe("Peak 7");
  expect(theSubject("milkyway", "Milky Way")).toBe("the Milky Way");
  expect(theSubject("moon", "Moon")).toBe("the moon");
  expect(theSubject("mars", "Mars")).toBe("Mars");
});

test("the name of a landmark cannot add HTML", () => {
  const name = "<img src=x onerror=alert(1)>";
  expect(shotLines(titleOf("Moon", name), ["Dusk", ""])).toBe(
    "Moon behind &lt;img src=x onerror=alert(1)&gt;<br />Dusk",
  );
});

test("the phone is at the spot within 300 m, or within the error of its location", () => {
  expect(isAtSpot(299, 20)).toBe(true);
  expect(isAtSpot(301, 20)).toBe(false);
  expect(isAtSpot(900, 1000)).toBe(true);
});

test("the user chooses the map app", () => {
  expect(mapLinks(47.0436, 12.8411, "Mozilla/5.0 (Linux; Android 15)")).toEqual([
    { name: "Map app", url: "geo:47.04360,12.84110?q=47.04360,12.84110" },
  ]);
  const names = (agent: string) => mapLinks(47, 12, agent).map((l) => l.name);
  expect(names("Mozilla/5.0 (iPhone)")).toEqual(["Apple Maps", "Google Maps", "OpenStreetMap"]);
  expect(names("Mozilla/5.0 (X11; Linux x86_64)")).toEqual(["Google Maps", "OpenStreetMap"]);
});
