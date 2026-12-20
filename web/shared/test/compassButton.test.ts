import { afterEach, expect, test, vi } from "vitest";
import { setupCompassButton } from "../src/compassButton";
import type { Heading } from "../src/heading";
import { escapeHtml } from "../src/html";
import type { Sensors } from "../src/sensors";
import { fakePage } from "./fakeDom";

afterEach(() => vi.unstubAllGlobals());

test("the button says the error, or that there is no direction yet", () => {
  const page = fakePage();
  const heading = { source: "relative", sigmaDeg: 180 };
  const button = setupCompassButton({ active: true } as Sensors, heading as unknown as Heading, {
    lineUp() {},
    start() {},
  });
  const label = () => {
    button.update(null);
    return page
      .element("compass")
      .innerHTML.match(/<span>(.*)<\/span>/)?.[1]
      .replace(/<\/?i>/g, "");
  };
  expect(label()).toBe("Line up · no direction yet");
  heading.sigmaDeg = 15;
  expect(label()).toBe("Line up · ±15°");
  heading.sigmaDeg = 2;
  expect(label()).toBeUndefined();
  // It stays quiet until the error is above 5°.
  heading.sigmaDeg = 4;
  expect(label()).toBeUndefined();
});

test("a name is safe in HTML, also in an attribute", () => {
  expect(escapeHtml(`<img src=x onerror="a('b')">&`)).toBe(
    "&lt;img src=x onerror=&quot;a(&#39;b&#39;)&quot;&gt;&amp;",
  );
});
