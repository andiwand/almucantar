import { afterEach, beforeEach, expect, test, vi } from "vitest";
import type { Horizontal, View } from "@almucantar/core";
import { Heading } from "../src/heading";
import { setupLineUp } from "../src/lineUp";
import type { CameraView } from "../src/sensors";
import type { BrightObject } from "../src/targets";
import { click, fakePage } from "./fakeDom";

// The screen of the alignment with a small sky: 10 pixels are 1°, and the core is a stub.

const view = { camera: { cx: 200, cy: 400, width: 400, height: 800, fx: 570 } } as unknown as View;
const down = { azimuthDeg: 0, altitudeDeg: -40 };

/** A context that accepts each call of the drawing. */
const drawing = (extra = {}) =>
  new Proxy(extra as Record<string, unknown>, { get: (o, k) => o[k as string] ?? (() => {}) });

let page: ReturnType<typeof fakePage>;
let nowS = 0;
let sun: Horizontal;
let moon: Horizontal;
let bright: BrightObject[];
let center: Horizontal;
/** The bright region in the camera image, in pixels of the screen, or null. */
let blob: { x: number; y: number } | null;
let terrainCalls = 0;
let heading: Heading;
let lineUp: ReturnType<typeof setupLineUp>;
let profile: { altitudeDeg: number[] } | null;
const camera = { on: false, start: vi.fn(), stop: vi.fn() };

const text = (id: string) => page.element(`line-up-${id}`).textContent;
const shows = (id: string) => !page.element(`line-up-${id}`).classes.has("hidden");
const press = (id: string) => click(page.element(`line-up-${id}`));
const run = (seconds: number) => {
  for (let i = 0; i < seconds * 50; i++) {
    nowS += 0.02;
    lineUp.frame(view);
  }
};

beforeEach(() => {
  page = fakePage();
  nowS = 1000;
  vi.spyOn(Date, "now").mockImplementation(() => nowS * 1000);
  vi.spyOn(performance, "now").mockImplementation(() => nowS * 1000);
  [sun, moon, bright, blob, profile] = [down, down, [], null, null];
  center = { azimuthDeg: 100, altitudeDeg: 30 };
  page.element("line-up-canvas").getContext = () => drawing();
  // The small copy of the camera image: 160 × 320, with a white square at the region.
  document.createElement = (() => ({
    getContext: () =>
      drawing({
        getImageData: () => {
          const data = new Uint8ClampedArray(160 * 320 * 4);
          if (blob)
            for (let dy = -2; dy <= 2; dy++)
              for (let dx = -2; dx <= 2; dx++) {
                const x = Math.round(blob.x * 0.4) + dx;
                const y = Math.round(blob.y * 0.4) + dy;
                data.fill(255, (y * 160 + x) * 4, (y * 160 + x) * 4 + 4);
              }
          return { data };
        },
      }),
  })) as unknown as typeof document.createElement;
  const core = {
    sunPosition: () => sun,
    moonPosition: () => moon,
    moonIlluminatedFraction: () => 0.8,
    magneticDeclinationDeg: () => 0,
    headingPredict: (e: object) => e,
    headingUpdate: (_: object, m: object) => m,
    project: () => ({ valid: false, point: { x: 0, y: 0 } }),
    projectLine: () => [],
    unproject: (_: View, p: { x: number; y: number }) => ({
      azimuthDeg: center.azimuthDeg + (p.x - 200) / 10,
      altitudeDeg: center.altitudeDeg - (p.y - 400) / 10,
    }),
    terrainAltitudeDeg: () => (terrainCalls++, 3),
  } as never;
  heading = new Heading(core);
  heading.start("compass", { latitudeDeg: 48, longitudeDeg: 16 }, nowS);
  camera.on = false;
  camera.start.mockReset().mockImplementation(async () => (camera.on = true));
  camera.stop.mockReset().mockImplementation(() => (camera.on = false));
  lineUp = setupLineUp({
    almucantar: core,
    heading,
    camera: camera as unknown as CameraView,
    video: { videoWidth: 400, videoHeight: 800 } as HTMLVideoElement,
    baseMapUrl: "",
    observer: () => ({ latitudeDeg: 48, longitudeDeg: 16 }),
    hasPlace: () => true,
    placeErrorM: () => 25,
    bright: () => bright,
    terrain: () => profile as never,
    word: "sky",
    openPlace: () => {},
    onOpen: () => {},
    onClose: () => {},
  });
});
afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

test("the sun locks on its own, and an undo waits until it left the ring", async () => {
  sun = { azimuthDeg: 111, altitudeDeg: 30 };
  blob = { x: 200, y: 400 };
  await lineUp.open();
  run(0.1);
  expect(shows("main")).toBe(false);
  run(3);
  expect(text("title")).toBe("Locked");
  expect(text("text")).toBe("The sky was 11° off");
  expect(heading.estimate.offsetDeg).toBeCloseTo(11, 0);

  press("other");
  expect(heading.estimate.offsetDeg).toBeCloseTo(0);
  expect(text("title")).toBe("The old heading is back");
  expect(text("warning")).toBe("Look at the screen, not at the sun");
  run(10);
  expect(text("title")).toBe("The old heading is back");
  blob = { x: 330, y: 400 };
  run(1);
  blob = { x: 200, y: 400 };
  run(3);
  expect(text("title")).toBe("Locked");
});

test("a new start of the sensors ends the lock, because there is no undo for it", async () => {
  sun = { azimuthDeg: 111, altitudeDeg: 30 };
  blob = { x: 200, y: 400 };
  await lineUp.open();
  run(3);
  expect(text("other")).toBe("Undo");
  blob = null;
  heading.start("compass", { latitudeDeg: 48, longitudeDeg: 16 }, nowS);
  run(0.1);
  expect(text("title")).toBe("Put the sun in the ring");
  expect(text("other")).toBe("I can't see the sun");
});

test("a moon that the camera does not find has the button", async () => {
  moon = { azimuthDeg: 103, altitudeDeg: 30 };
  await lineUp.open();
  run(2);
  expect(text("title")).toBe("Put the moon in the ring");
  expect(text("main")).toBe("It's in the ring");
  expect(shows("main")).toBe(true);
  press("main");
  run(2);
  expect(text("title")).toBe("Locked");
});

test("a tap at a wrong height says so for 3 s", async () => {
  sun = { azimuthDeg: 0, altitudeDeg: -20 };
  bright = [{ name: "Sirius", mag: -1.4, direction: { azimuthDeg: 100, altitudeDeg: 45 } }];
  await lineUp.open();
  run(0.1);
  expect(text("title")).toBe("Put Sirius in the ring");
  press("main");
  run(2.5);
  expect(text("title")).toBe("That isn't Sirius");
  expect(shows("main")).toBe(false);
  run(1);
  expect(shows("main")).toBe(true);
});

test("the line of the ridge reads the terrain one time", async () => {
  profile = { altitudeDeg: [0, 10] };
  await lineUp.open();
  terrainCalls = 0;
  run(1);
  expect(text("title")).toBe("Drag the line onto the ridge");
  expect(terrainCalls).toBeGreaterThan(0);
  expect(terrainCalls).toBeLessThan(1000);
  press("main");
  expect(text("text")).toBe("It was right already");
});

test("without another target, a cancel of the map stays in the alignment", async () => {
  await lineUp.open();
  run(0.1);
  expect(page.element("landmark").classes.has("hidden")).toBe(false);
  click(page.element("landmark-close"));
  run(0.1);
  expect(page.element("landmark").classes.has("hidden")).toBe(true);
  expect(lineUp.active).toBe(true);
  expect(text("main")).toBe("Choose it on the map");
});

test("a close while the camera starts turns it off", async () => {
  let allow = () => {};
  camera.start.mockImplementation(() => new Promise<void>((done) => (allow = done)));
  const opening = lineUp.open();
  lineUp.close();
  allow();
  await opening;
  expect(camera.stop).toHaveBeenCalled();
  expect(lineUp.active).toBe(false);
});

test("the sun in the ring is found also with a confident but wrong heading", async () => {
  heading.estimate = { offsetDeg: 0, varianceDeg2: 0.25 };
  sun = { azimuthDeg: 130, altitudeDeg: 30 };
  blob = { x: 200, y: 400 };
  await lineUp.open();
  run(3);
  expect(text("title")).toBe("Locked");
  expect(heading.estimate.offsetDeg).toBeCloseTo(30, 0);
});

test("a bright region far from the ring is not the sun", async () => {
  sun = { azimuthDeg: 110, altitudeDeg: 30 };
  blob = { x: 300, y: 400 };
  await lineUp.open();
  run(3);
  expect(text("title")).toBe("Put the sun in the ring");
});

test("the text about the camera stays until the camera starts", async () => {
  sun = { azimuthDeg: 111, altitudeDeg: 30 };
  let allow = () => {};
  camera.start.mockImplementation(() => new Promise<void>((done) => (allow = done)));
  const opening = lineUp.open();
  run(2);
  expect(text("text")).toBe("Allow the camera to see the real sky");
  expect(shows("main")).toBe(false);
  expect(shows("other")).toBe(false);
  camera.on = true;
  allow();
  await opening;
  run(0.1);
  expect(text("title")).toBe("Put the sun in the ring");
});
