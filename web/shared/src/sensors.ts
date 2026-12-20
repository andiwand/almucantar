// The motion sensors and the camera of a browser.

import type { Quaternion } from "@almucantar/core";
import type { HeadingSource } from "./heading";
import { fromDeviceOrientation, withCompass } from "./orientation";

type Permission = { requestPermission?: () => Promise<string> };
type CompassEvent = DeviceOrientationEvent & { webkitCompassHeading?: number };

/**
 * The orientation of the device. A browser needs a tap of the user for it on iOS
 * (`needsPermission`); the others start without one.
 */
export class Sensors {
  deviceToEnu: Quaternion | null = null;
  private source: HeadingSource | null = null;
  private listening = false;
  /** False after a stop, also while the browser still asks the user for the sensors. */
  private wanted = false;
  /** Removes the listener. */
  private remove: (() => void) | null = null;

  /** `onSource` runs at the first event, and when the zero direction can be a new one. */
  constructor(private readonly onSource: (source: HeadingSource) => void) {
    if (typeof document === "undefined") return;
    document.addEventListener?.("visibilitychange", () => {
      // Without a compass, the browser can choose a new zero direction after a pause.
      if (document.visibilityState === "hidden" && this.source === "relative") this.source = null;
    });
  }

  get active(): boolean {
    return this.deviceToEnu !== null;
  }

  static get available(): boolean {
    return "DeviceOrientationEvent" in window;
  }

  get needsPermission(): boolean {
    return (
      !this.listening &&
      Sensors.available &&
      !!(DeviceOrientationEvent as unknown as Permission).requestPermission
    );
  }

  /** Starts the sensors. Returns false if the user did not allow them. */
  async start(): Promise<boolean> {
    this.wanted = true;
    if (this.listening || !Sensors.available) return true;
    const request = (DeviceOrientationEvent as unknown as Permission).requestPermission;
    if (request && (await request.call(DeviceOrientationEvent).catch(() => "denied")) !== "granted")
      return false;
    if (this.listening || !this.wanted) return true;
    this.listening = true;
    // Not "in window": the DOM types have the property, so TypeScript would narrow window to never.
    const absolute = "ondeviceorientationabsolute" in (window as object);
    const type = absolute ? "deviceorientationabsolute" : "deviceorientation";
    const listener = ((e: CompassEvent) => this.onEvent(e)) as EventListener;
    window.addEventListener(type, listener);
    this.remove = () => window.removeEventListener(type, listener);
    return true;
  }

  /** Stops the sensors. The next start calls `onSource` again, so the heading is a new one. */
  stop(): void {
    this.wanted = false;
    this.listening = false;
    this.remove?.();
    this.remove = null;
    this.deviceToEnu = null;
    this.source = null;
  }

  private onEvent(event: CompassEvent) {
    if (event.alpha === null || event.beta === null || event.gamma === null) return;
    const compass = event.webkitCompassHeading;
    // iOS gives -1 while the compass is not calibrated.
    const hasCompass = compass !== undefined && Number.isFinite(compass) && compass >= 0;
    const q = fromDeviceOrientation(event.alpha, event.beta, event.gamma);
    this.deviceToEnu = hasCompass ? withCompass(q, compass) : q;
    const source = hasCompass || event.absolute ? "compass" : "relative";
    if (source === this.source) return;
    this.source = source;
    this.onSource(source);
  }
}

/** The camera behind the sky. The markup is <video id="camera">. */
export class CameraView {
  on = false;
  /** False after the user or the device refused the camera. */
  allowed = true;
  private starting: Promise<boolean> | null = null;
  /** False after a stop, also while the browser still asks the user for the camera. */
  private wanted = false;

  constructor(
    private readonly video: HTMLVideoElement,
    private readonly onChange: () => void,
  ) {}

  /** Turns the camera on. Returns false if it is not available. */
  start(): Promise<boolean> {
    this.wanted = true;
    if (this.on) return Promise.resolve(true);
    this.starting ??= this.open().finally(() => (this.starting = null));
    return this.starting;
  }

  private async open(): Promise<boolean> {
    try {
      this.video.srcObject = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: "environment" },
        audio: false,
      });
      this.allowed = true;
      if (this.wanted) await this.video.play();
      this.on = this.wanted;
      if (!this.wanted) this.release();
    } catch {
      // A stop can also interrupt the start of the video.
      if (this.wanted) this.allowed = false;
      this.release();
    }
    this.show();
    return this.on;
  }

  /** Turns the camera off. A start that still waits gives the camera back. */
  stop(): void {
    this.wanted = false;
    if (!this.on) return;
    this.release();
    this.show();
  }

  private release() {
    (this.video.srcObject as MediaStream | null)?.getTracks().forEach((t) => t.stop());
    this.video.srcObject = null;
    this.on = false;
  }

  private show() {
    this.video.style.display = this.on ? "block" : "none";
    this.onChange();
  }
}
