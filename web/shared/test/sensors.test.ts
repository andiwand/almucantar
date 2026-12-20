import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { CameraView, Sensors } from "../src/sensors";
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

/** The page with motion sensors. `turn` sends one event. */
function motion(answer: () => Promise<string>) {
  const requestPermission = vi.fn(answer);
  vi.stubGlobal("DeviceOrientationEvent", { requestPermission });
  Object.assign(window, { DeviceOrientationEvent: {} });
  const turn = () =>
    window.dispatchEvent(
      Object.assign(new Event("deviceorientation"), { alpha: 0, beta: 90, gamma: 0 }),
    );
  return { turn };
}

test("a stop ends the sensors, and the next start is a new source", async () => {
  const { turn } = motion(async () => "granted");
  const onSource = vi.fn();
  const sensors = new Sensors(onSource);
  await sensors.start();
  turn();
  turn();
  expect(onSource).toHaveBeenCalledOnce();
  expect(sensors.active).toBe(true);
  sensors.stop();
  turn();
  expect(sensors.active).toBe(false);
  expect(onSource).toHaveBeenCalledOnce();
  await sensors.start();
  turn();
  expect(sensors.active).toBe(true);
  expect(onSource).toHaveBeenCalledTimes(2);
});

test("a stop during the question of the browser does not start the sensors", async () => {
  let allow = (_: string) => {};
  const { turn } = motion(() => new Promise((done) => (allow = done)));
  const sensors = new Sensors(() => {});
  const start = sensors.start();
  sensors.stop();
  allow("granted");
  await start;
  turn();
  expect(sensors.active).toBe(false);
});
