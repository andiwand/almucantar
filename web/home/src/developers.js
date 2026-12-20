// The two pages for developers: the language switch, the filter of the reference, and the two
// figures with sliders. Without this script the pages show all languages and fixed figures.

const KEY = "almucantar-language";
const root = document.documentElement;
const all = (selector, from = document) => [...from.querySelectorAll(selector)];

// --- The language switch ---------------------------------------------------------------------

const buttons = all("button[data-set]");

function show(language) {
  root.dataset.show = language;
  for (const b of buttons) b.setAttribute("aria-pressed", String(b.dataset.set === language));
}

for (const button of buttons) {
  button.addEventListener("click", () => {
    // The entries above change their height, so keep the entry at the top of the window in place.
    const entry = all(".entry").find((e) => e.getBoundingClientRect().bottom > 120);
    const before = entry?.getBoundingClientRect().top;
    show(button.dataset.set);
    if (entry && before < 120) scrollBy(0, entry.getBoundingClientRect().top - before);
    try {
      localStorage.setItem(KEY, button.dataset.set);
    } catch {
      // Without a storage the choice is for this page only.
    }
  });
}

const known = buttons.some((b) => b.dataset.set === root.dataset.show);
show(known ? root.dataset.show : "Python");

// --- The colors of the examples --------------------------------------------------------------

const KEYWORDS =
  "import|from|as|for|in|if|else|print|const|let|val|fun|try|await|new|int|auto|double|char|return";

function color(code, comment) {
  const token = new RegExp(
    `(?<c>${comment}[^\\n]*)|(?<s>"[^"\\n]*"|<[a-z]+(?:/[a-z.]+)?>)|(?<k>\\b(?:${KEYWORDS})\\b|#include)|(?<n>\\b\\d[\\d.]*)`,
    "g",
  );
  const text = code.textContent;
  const parts = [];
  let end = 0;
  for (const match of text.matchAll(token)) {
    const span = document.createElement("span");
    span.className = Object.entries(match.groups).find(([, value]) => value)[0];
    span.textContent = match[0];
    parts.push(text.slice(end, match.index), span);
    end = match.index + match[0].length;
  }
  code.replaceChildren(...parts, text.slice(end));
}

for (const code of all("pre.example > code")) {
  const language = code.closest("[data-lang]")?.dataset.lang ?? "Python";
  color(code, language === "Python" ? "#" : "//");
}

// --- The reference: the filter and the contents ----------------------------------------------

const bar = document.querySelector(".bar");
if (bar) {
  bar.hidden = false;
  const input = bar.querySelector("input");
  const count = bar.querySelector(".count");
  const entries = all(".entry");
  const groups = [...all(".group"), ...all("section.header")];

  const filter = () => {
    const words = input.value.toLowerCase().replace(/[()]/g, "").split(/\s+/).filter(Boolean);
    let found = 0;
    for (const entry of entries) {
      entry.hidden = !words.every((word) => entry.dataset.names.includes(word));
      if (!entry.hidden) found++;
    }
    for (const group of groups) {
      group.hidden = words.length > 0 && !group.querySelector(".entry:not([hidden])");
    }
    count.textContent = words.length ? `${found} of ${entries.length}` : "";
  };
  input.addEventListener("input", filter);

  // A link to an entry shows it, also if the filter hides it, and opens its fields.
  const open = () => {
    const entry = document.getElementById(decodeURIComponent(location.hash.slice(1)));
    if (!entry) return;
    if (entry.closest("[hidden]") || entry.hidden) {
      input.value = "";
      filter();
    }
    const fields = entry.matches(".entry") && entry.querySelector("table")?.closest("details");
    if (fields) fields.open = true;
    entry.scrollIntoView();
  };
  addEventListener("hashchange", open);
  filter();
  open();

  document.querySelector("details.contents").open = matchMedia("(min-width: 961px)").matches;
}

// --- The figures -----------------------------------------------------------------------------

const rad = Math.PI / 180;
const at = (x, y) => `${x.toFixed(1)} ${y.toFixed(1)}`;
const WINDS = ["north", "north-east", "east", "south-east"];
WINDS.push("south", "south-west", "west", "north-west");

/** Sets the attributes of the elements of a figure, by their data-part. */
function draw(figure, parts) {
  for (const [name, attributes] of Object.entries(parts)) {
    const element = figure.querySelector(`[data-part="${name}"]`);
    for (const [key, value] of Object.entries(attributes)) {
      if (key === "text") element.textContent = value;
      else element.setAttribute(key, value);
    }
  }
}

/** The sky dome: the observer sees it from the south, from 24° above the horizon. */
function dome(azimuth, altitude) {
  const [x0, y0, r, tilt] = [230, 208, 165, 24 * rad];
  const point = (az, alt, scale = 1) => {
    const flat = Math.cos(alt * rad) * scale;
    const north = flat * Math.cos(az * rad);
    const up = Math.sin(alt * rad) * scale;
    const y = y0 - r * (up * Math.cos(tilt) + north * Math.sin(tilt));
    return at(x0 + r * flat * Math.sin(az * rad), y);
  };
  const steps = Array.from({ length: 13 }, (_, i) => point(azimuth, (altitude * i) / 12));
  const [x, y] = point(azimuth, altitude).split(" ");
  const ellipse = `${r} ${(r * Math.sin(tilt)).toFixed(1)}`;
  return {
    azimuth: {
      d: `M${point(0, 0)}A${ellipse} 0 ${azimuth > 180 ? 1 : 0} 1 ${point(azimuth, 0)}`,
    },
    foot: { d: `M${at(x0, y0)}L${point(azimuth, 0)}` },
    altitude: { d: `M${steps.join("L")}` },
    ray: { d: `M${at(x0, y0)}L${x} ${y}` },
    body: { cx: x, cy: y },
    "azimuth-value": { text: `azimuth ${azimuth}°` },
    "altitude-value": { text: `altitude ${altitude}°` },
    wind: { text: WINDS[Math.round(azimuth / 45) % 8] },
  };
}

/** The heading from above: true north is up. */
function heading(sensor, offset) {
  const [x0, y0] = [230, 165];
  const point = (azimuth, r) =>
    at(x0 + r * Math.sin(azimuth * rad), y0 - r * Math.cos(azimuth * rad));
  const arc = (from, to, r) => {
    const flags = `${Math.abs(to - from) > 180 ? 1 : 0} ${to > from ? 1 : 0}`;
    return { d: `M${point(from, r)}A${r} ${r} 0 ${flags} ${point(to, r)}` };
  };
  const azimuth = sensor + offset;
  const [x, y] = point(offset, 138).split(" ");
  return {
    offset: arc(0, offset, 52),
    sensor: arc(offset, azimuth, 78),
    true: arc(0, azimuth, 104),
    "sensor-north": { d: `M${at(x0, y0)}L${point(offset, 124)}` },
    "true-label": { x: offset < 0 ? 238 : 222, "text-anchor": offset < 0 ? "start" : "end" },
    "sensor-label": { x, y, "text-anchor": offset < 0 ? "end" : "start" },
    phone: { transform: `rotate(${azimuth} ${x0} ${y0})` },
    "true-value": { text: `true ${azimuth}°` },
    "sensor-value": { text: `sensor ${sensor}°` },
    "offset-value": { text: `offset ${offset < 0 ? "−" : ""}${Math.abs(offset)}°` },
  };
}

for (const [id, parts] of Object.entries({ dome, heading })) {
  const figure = document.getElementById(`figure-${id}`);
  if (!figure) continue;
  const inputs = all("input", figure);
  const update = () => draw(figure, parts(...inputs.map((input) => input.valueAsNumber)));
  for (const input of inputs) input.addEventListener("input", update);
  update();
}
