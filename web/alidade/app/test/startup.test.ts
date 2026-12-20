import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { click, fakePage } from "../../../shared/test/fakeDom";
import type { FakeElement } from "../../../shared/test/fakeDom";

vi.mock("@almucantar/core", () => ({
  Body: {},
  DayKind: {},
  EclipseKind: {},
  Planet: {},
  load: async () => ({}),
}));

let page: ReturnType<typeof fakePage>;
/** A plan from the location of the phone. The eclipses need no terrain. */
const SPOT = { latitudeDeg: 47.26, longitudeDeg: 11.39, name: "where I am", groundM: 600 };
const PLAN = JSON.stringify({ spot: SPOT, view: { lon: 11, lat: 47, zoom: 9 } });
const permission = (state: string) =>
  Object.assign(navigator, { permissions: { query: async () => ({ state }) } });
const home = () => page.element("page").innerHTML;
const asking = () => (document.body as unknown as FakeElement).classes.has("asking");

beforeEach(() => {
  vi.resetModules();
  vi.stubGlobal(
    "ResizeObserver",
    class {
      observe() {}
    },
  );
  vi.stubGlobal("history", { replaceState() {}, pushState() {} });
  page = fakePage();
});
afterEach(() => vi.unstubAllGlobals());

test("the first start asks for nothing before the tap", async () => {
  // There is no base map here, and the app says so in the console.
  vi.spyOn(console, "error").mockImplementation(() => {});
  await import("../src/main");
  expect(asking()).toBe(true);
  expect(page.getCurrentPosition).not.toHaveBeenCalled();
  expect(page.getUserMedia).not.toHaveBeenCalled();
  click(page.element("first-location"));
  expect(page.getCurrentPosition).toHaveBeenCalledOnce();
});

test("the map of the first start covers the question, and a way back asks again", async () => {
  vi.spyOn(console, "error").mockImplementation(() => {});
  // The map draws nothing here.
  const nothing = new Proxy({}, { get: () => () => ({ addColorStop() {} }), set: () => true });
  page.element("map").getContext = () => nothing;
  await import("../src/main");
  click(page.element("first-choose"));
  expect(asking()).toBe(false);
  expect(page.element("map-screen").classes.has("hidden")).toBe(false);
  expect(page.element("map-card").innerHTML).toContain("Where do you stand?");
  window.dispatchEvent(Object.assign(new Event("popstate"), { state: 1 }));
  expect(asking()).toBe(true);
});

test("an old location is not where I am, if the app cannot look", async () => {
  vi.spyOn(console, "error").mockImplementation(() => {});
  page = fakePage({ "alidade-state-v2": PLAN });
  permission("prompt");
  await import("../src/main");
  await Promise.resolve();
  expect(home()).not.toContain("where I am");
  expect(home()).toContain("your last place");
  expect(home()).toContain("Use my location");
  expect(page.getCurrentPosition).not.toHaveBeenCalled();
});

test("with the permission, the spot follows the phone", async () => {
  vi.spyOn(console, "error").mockImplementation(() => {});
  page = fakePage({ "alidade-state-v2": PLAN });
  permission("granted");
  page.getCurrentPosition.mockImplementation((found: (p: unknown) => void) =>
    found({ coords: { latitude: 48.2, longitude: 16.37, accuracy: 20 } }),
  );
  await import("../src/main");
  await vi.waitFor(() => expect(home()).toContain("where I am"));
  expect(home()).not.toContain("Use my location");
  expect(JSON.parse(page.storage.get("alidade-state-v2")!).spot.latitudeDeg).toBe(48.2);
});
