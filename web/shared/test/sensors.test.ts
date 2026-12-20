import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { CameraView } from "../src/sensors";
import { fakePage } from "./fakeDom";

let page: ReturnType<typeof fakePage>;
const stopTrack = vi.fn();
const stream = { getTracks: () => [{ stop: stopTrack }] };

beforeEach(() => {
  page = fakePage();
  stopTrack.mockReset();
});
afterEach(() => vi.unstubAllGlobals());

const cameraOf = () =>
  new CameraView(page.element("camera") as unknown as HTMLVideoElement, () => {});

test("a stop during the question of the browser gives the camera back", async () => {
  let allow = (_: unknown) => {};
  page.getUserMedia.mockReturnValue(new Promise((done) => (allow = done)));
  const camera = cameraOf();
  const start = camera.start();
  camera.stop();
  allow(stream);
  expect(await start).toBe(false);
  expect(camera.on).toBe(false);
  expect(stopTrack).toHaveBeenCalledOnce();
  // The user did allow it, so a later start works.
  expect(camera.allowed).toBe(true);
  page.getUserMedia.mockResolvedValue(stream);
  expect(await camera.start()).toBe(true);
});

test("a new start before the answer keeps the camera", async () => {
  let allow = (_: unknown) => {};
  page.getUserMedia.mockReturnValue(new Promise((done) => (allow = done)));
  const camera = cameraOf();
  void camera.start();
  camera.stop();
  const start = camera.start();
  allow(stream);
  expect(await start).toBe(true);
  expect(stopTrack).not.toHaveBeenCalled();
});

test("a refusal is not an error", async () => {
  page.getUserMedia.mockRejectedValue(new Error("denied"));
  const camera = cameraOf();
  expect(await camera.start()).toBe(false);
  expect(camera.allowed).toBe(false);
});
