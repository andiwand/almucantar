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
