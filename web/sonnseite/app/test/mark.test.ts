import { expect, test } from "vitest";
import { markText } from "../src/mark";

const at = (altitudeDeg: number, o: Partial<Parameters<typeof markText>[0]> = {}) =>
  markText({
    crossing: { unixUtc: 1000, altitudeDeg },
    markAltitudeDeg: 20,
    groundDeg: NaN,
    roughMinutes: null,
    time: (t) => `t${t}`,
    ...o,
  });

test("the time of the sun at the mark", () => {
  expect(at(20.2)).toEqual({ title: "t1000", text: "sun at your mark", small: false });
  expect(at(30).text).toBe("sun above your mark");
  expect(at(10).text).toBe("sun below your mark");
  expect(at(10, { groundDeg: 12 })).toEqual({
    title: "t1000",
    text: "sun behind the mountains",
    small: false,
  });
});

test("a sun that nobody sees comes before the error of the compass", () => {
  expect(at(30, { roughMinutes: 40 })).toEqual({
    title: "about t900",
    text: "40 min either way",
    small: true,
  });
  expect(at(30, { roughMinutes: 500 }).text).toBe("the compass is too rough");
  expect(at(10, { roughMinutes: 40, groundDeg: 12 }).text).toBe("sun behind the mountains");
  expect(at(-1, { roughMinutes: 40 }).text).toBe("sun below the horizon");
  expect(at(-1).text).toBe("sun below the horizon");
  expect(at(0, { roughMinutes: 40, crossing: null }).title).toBe("No sun here");
});
