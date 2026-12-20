import { expect, test, vi } from "vitest";
import { Kept } from "../src/kept";
import type { Shot } from "../src/search";
import { sentence, settle } from "../src/sentence";
import type { Plan } from "../src/sentence";

vi.mock("@almucantar/core", () => ({ Body: {}, EclipseKind: {} }));

const plan: Plan = {
  subject: "moon",
  behind: "landmark",
  from: "spot",
  landmark: "Großglockner",
  spot: "where I am",
  days: "the next 14 days",
};
const text = (p: Partial<Plan>) =>
  sentence({ ...plan, ...p })
    .map((x) => (typeof x === "string" ? x : `[${x.text}]`))
    .join("");

test("the plan is one sentence", () => {
  expect(text({})).toBe("The [moon] behind [Großglockner] from [where I am]");
  expect(text({ subject: "venus", from: "anywhere" })).toBe(
    "[Venus] behind [Großglockner] from [wherever it works]",
  );
  expect(text({ subject: "all", behind: "horizon" })).toBe(
    "[Everything] over [the horizon] from [where I am] in [the next 14 days]",
  );
  expect(text({ subject: "eclipse" })).toBe("The next [eclipses] from [where I am]");
});

test("each change gives a plan that has a search", () => {
  // Everything and the eclipses have no landmark.
  expect(settle({ ...plan, subject: "all" }, "subject").behind).toBe("horizon");
  expect(settle({ ...plan, subject: "eclipse" }, "behind").subject).toBe("moon");
  // The line of the spots needs a landmark.
  expect(settle({ ...plan, behind: "horizon", from: "anywhere" }, "from").behind).toBe("landmark");
  expect(settle({ ...plan, behind: "horizon", from: "anywhere" }, "behind").from).toBe("spot");
});

const spot = { latitudeDeg: 47, longitudeDeg: 12 };
const shot = (unixUtc: number, extra: Partial<Shot> = {}): Shot => ({
  subject: "moon",
  unixUtc,
  spot,
  target: null,
  separationDeg: 0,
  body: { azimuthDeg: 0, altitudeDeg: 0 },
  pathStartUtc: unixUtc - 3600,
  pathEndUtc: unixUtc + 3600,
  ...extra,
});

test("kept shots and places come back, the next ones first", () => {
  const data = new Map<string, string>();
  const storage = {
    getItem: (k: string) => data.get(k) ?? null,
    setItem: (k: string, v: string) => void data.set(k, v),
  };
  const eclipse = {
    event: { peakUtc: 900_000, kind: NaN },
    local: {},
  } as unknown as Shot["eclipse"];
  const load = () => new Kept(storage, () => eclipse);
  const kept = load();
  for (const t of [500_000, 100_000, 300_000]) kept.setShot(shot(t), true);
  kept.setShot(shot(900_000, { eclipse }), true);
  kept.setShot(shot(300_000), true);
  kept.setPlace({ ...spot, name: "The hut", groundM: 1800 }, true);

  const again = load();
  expect(again.shots(250_000).map((s) => s.unixUtc)).toEqual([300_000, 500_000, 900_000, 100_000]);
  expect(again.shots(250_000)[2].eclipse).toBe(eclipse);
  expect(again.hasShot(shot(500_000))).toBe(true);
  expect(again.places[0].name).toBe("The hut");
  again.setShot(shot(500_000), false);
  again.setPlace(again.places[0], false);
  expect(load().hasShot(shot(500_000))).toBe(false);
  expect(load().places).toHaveLength(0);
});
