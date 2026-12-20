import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { VIENNA, click, fakePage } from "../../../shared/test/fakeDom";
import type { FakeElement } from "../../../shared/test/fakeDom";

vi.mock("@almucantar/core", () => ({
  DayKind: {},
  GALACTIC_CENTER: { longitudeDeg: 0, latitudeDeg: 0 },
  load: async () => ({ magneticDeclinationDeg: () => 0 }),
}));

let page: ReturnType<typeof fakePage>;

beforeEach(() => {
  vi.resetModules();
  page = fakePage();
  stubStars();
});
afterEach(() => vi.unstubAllGlobals());

function stubStars() {
  const none = { ra: [], dec: [], pm_ra: [], pm_dec: [], mag: [], bv: [], hr: [], ly: [] };
  const json = {
    version: 1,
    stars: none,
    names: [],
    constellations: [],
    objects: [],
    facts: {},
    attribution: "",
  };
  vi.stubGlobal("fetch", async () => ({ json: async () => json }));
}

/** The motion sensors of iOS: they need a permission. */
function sensors(answer: string) {
  const orientation = { requestPermission: vi.fn(async () => answer) };
  vi.stubGlobal("DeviceOrientationEvent", orientation);
  Object.assign(window, { DeviceOrientationEvent: orientation });
  return orientation;
}

test("the first start asks for nothing before the tap", async () => {
  const orientation = sensors("granted");
  await import("../src/main");
  expect((document.body as unknown as FakeElement).classes.has("asking")).toBe(true);
  expect(page.getCurrentPosition).not.toHaveBeenCalled();
  expect(page.getUserMedia).not.toHaveBeenCalled();
  expect(orientation.requestPermission).not.toHaveBeenCalled();
  click(page.element("first-location"));
  // Both in the same tap, because iOS gives the sensors only in a tap.
  expect(orientation.requestPermission).toHaveBeenCalledOnce();
  expect(page.getCurrentPosition).toHaveBeenCalledOnce();
});

test("a stored place skips the first start", async () => {
  page = fakePage({ "sternstunde-place": VIENNA, "sternstunde-terrain-on": "false" });
  await import("../src/main");
  // The page shows the first start only after a call of show().
  expect(page.element("first-start").classes.size).toBe(0);
  expect((document.body as unknown as FakeElement).classes.has("asking")).toBe(false);
  expect(page.element("place-name").textContent).toBe("Vienna");
  expect(page.getCurrentPosition).not.toHaveBeenCalled();
});

test("denied motion sensors still allow the location", async () => {
  sensors("denied");
  await import("../src/main");
  click(page.element("first-location"));
  expect(page.getCurrentPosition).toHaveBeenCalledOnce();
  await vi.waitFor(() =>
    expect(page.element("message").textContent).toBe(
      "The motion sensors are not allowed. Drag to look around.",
    ),
  );
});

test("camera requests do not overlap and failed playback releases the stream", async () => {
  const stop = vi.fn();
  let grant!: (stream: unknown) => void;
  page.getUserMedia.mockReturnValue(new Promise((resolve) => (grant = resolve)));
  page.element("camera").play.mockRejectedValue(new Error("Playback failed"));
  await import("../src/main");
  click(page.element("camera-button"));
  click(page.element("camera-button"));
  expect(page.getUserMedia).toHaveBeenCalledOnce();
  grant({ getTracks: () => [{ stop }] });
  await vi.waitFor(() => expect(stop).toHaveBeenCalledOnce());
  expect(page.element("camera").srcObject).toBeNull();
  expect(page.element("camera-button").getAttribute("aria-pressed")).toBe("false");
});
