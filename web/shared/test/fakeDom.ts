// A small page without a browser for the startup tests of the apps: each id has an element.

import { vi } from "vitest";

export class FakeElement extends EventTarget {
  textContent = "";
  innerHTML = "";
  value = "";
  checked = false;
  tabIndex = -1;
  style = {};
  srcObject: MediaStream | null = null;
  attributes = new Map<string, string>();
  classes = new Set<string>();
  classList = {
    add: (name: string) => void this.classes.add(name),
    remove: (name: string) => void this.classes.delete(name),
    contains: (name: string) => this.classes.has(name),
    toggle: (name: string, force = !this.classes.has(name)) => {
      if (force) this.classes.add(name);
      else this.classes.delete(name);
      return force;
    },
  };
  play = vi.fn(async () => {});
  focus = vi.fn();
  append = vi.fn();
  replaceChildren = vi.fn();
  getContext = () => ({});
  querySelectorAll = () => [];
  setAttribute = (name: string, value: string) => void this.attributes.set(name, value);
  getAttribute = (name: string) => this.attributes.get(name) ?? null;
}

/** Puts the page, the sensors, and the storage into the global scope. */
export function fakePage(stored: Record<string, string> = {}) {
  const elements = new Map<string, FakeElement>();
  const element = (id: string) => {
    if (!elements.has(id)) elements.set(id, new FakeElement());
    return elements.get(id)!;
  };
  const getCurrentPosition = vi.fn();
  const getUserMedia = vi.fn();
  const storage = new Map(Object.entries(stored));
  vi.stubGlobal("document", {
    getElementById: element,
    createElement: () => new FakeElement(),
    querySelectorAll: () => [],
    addEventListener: vi.fn(),
    body: new FakeElement(),
    visibilityState: "visible",
  });
  vi.stubGlobal("window", new EventTarget());
  vi.stubGlobal("navigator", {
    geolocation: { getCurrentPosition },
    mediaDevices: { getUserMedia },
  });
  vi.stubGlobal("location", { protocol: "http:", hash: "" });
  vi.stubGlobal("requestAnimationFrame", vi.fn());
  vi.stubGlobal("localStorage", {
    getItem: (key: string) => storage.get(key) ?? null,
    setItem: (key: string, value: string) => void storage.set(key, value),
  });
  return { element, getCurrentPosition, getUserMedia, storage };
}

export const click = (element: FakeElement) => element.dispatchEvent(new Event("click"));

export const VIENNA = JSON.stringify({
  observer: { latitudeDeg: 48.2, longitudeDeg: 16.37, elevationM: 170 },
  name: "Vienna",
  timeZone: "Europe/Vienna",
  manual: true,
});
