// The frame of all pages: the bar at the top, the menu of the topics, the head of a page, the links
// to the next topic, and the footer. Vite puts them into the HTML at the marks <!-- frame:… -->, so
// the pages need no script for them, and each part exists once.

import type { Plugin } from "vite";

type Page = { path: string; menu: string; title: string; lead: string; art: string };

// --- The small drawings ----------------------------------------------------------------------

// All drawings have the view box 240 × 160. The classes are in docs.css.
const stars = (points: [number, number, number][]) =>
  points.map(([x, y, r]) => '<circle class="a-star" cx="' + x + '" cy="' + y + '" r="' + r + '"/>');

const ART = {
  overview:
    '<path class="a-dim" d="M30 130A90 90 0 0 1 210 130M60 130A60 60 0 0 1 180 130M90 130A30 30 0 0 1 150 130"/>' +
    '<path class="a-line" d="M14 130H226"/><path class="a-sun" d="M38 130C62 28 146 18 202 130"/>' +
    '<circle class="a-glow" cx="137" cy="52" r="22"/><circle class="a-disc" cx="137" cy="52" r="11"/>',
  sun:
    '<ellipse class="a-dim" cx="120" cy="84" rx="98" ry="42"/>' +
    '<circle class="a-glow" cx="134" cy="84" r="32"/><circle class="a-disc" cx="134" cy="84" r="16"/>' +
    '<circle class="a-earth" cx="38" cy="106" r="15"/><path class="a-line" d="M28 129 48 83"/>' +
    '<path class="a-sky" d="M24 100Q36 116 52 112"/>',
  air:
    '<path class="a-air" d="M-70 280V150Q120 58 310 150V280Z"/><path class="a-air" d="M-70 280V162Q120 80 310 162V280Z"/>' +
    '<path class="a-land" d="M-70 280V170Q120 94 310 170V280Z"/>' +
    '<path class="a-dash" d="M84 130 214 34"/><path class="a-sun" d="M84 130C122 101 150 92 214 76"/>' +
    '<circle class="a-glow" cx="214" cy="34" r="18"/><circle class="a-disc" cx="214" cy="34" r="9"/>' +
    '<circle class="a-ghost" cx="214" cy="76" r="9"/><circle class="a-star" cx="84" cy="130" r="4"/>',
  sky:
    '<path class="a-moon" d="M76 34A42 42 0 1 0 112 94A36 36 0 0 1 76 34Z"/>' +
    '<path class="a-sky" d="M132 112 156 72 192 84 214 42M192 84 206 122"/>' +
    stars([
      [132, 112, 4],
      [156, 72, 5],
      [192, 84, 4],
      [214, 42, 6],
      [206, 122, 3.5],
      [26, 130, 2],
      [150, 28, 2],
    ]).join(""),
  horizon:
    '<circle class="a-glow" cx="148" cy="70" r="36"/><circle class="a-disc" cx="148" cy="70" r="17"/>' +
    '<path class="a-ridge" d="M-70 280V120L-34 92 0 112 42 74 68 98 104 52 134 88 160 66 198 104 240 84 276 108 310 92V280Z"/>' +
    '<path class="a-sky" d="M-70 120-34 92 0 112 42 74 68 98 104 52 134 88 160 66 198 104 240 84 276 108 310 92"/>' +
    '<path class="a-land" d="M-70 280V142Q120 112 310 144V280Z"/>',
  compass:
    '<circle class="a-dim" cx="120" cy="82" r="60"/><path class="a-dim" d="M120 22v10M120 132v10M60 82h10M170 82h10"/>' +
    '<path class="a-cone" d="M120 82 120 22A60 60 0 0 1 165 42Z"/>' +
    '<path class="a-needle" d="M120 82 143 31 130 87Z"/><path class="a-tail" d="M120 82 110 77 97 133 130 87Z"/>' +
    '<path class="a-sun" d="M120 82V22"/><circle class="a-star" cx="120" cy="82" r="4"/>',
  camera:
    '<path class="a-dash" d="M16 120C72 14 176 8 228 112"/><rect class="a-phone" x="78" y="16" width="84" height="132" rx="13"/>' +
    '<path class="a-sun" d="M79 45Q118 22 161 41"/><circle class="a-glow" cx="120" cy="33" r="15"/>' +
    '<circle class="a-disc" cx="120" cy="33" r="7"/><path class="a-dim" d="M120 74v16M112 82h16"/>' +
    '<path class="a-ridge" d="M80 136V118L100 102 118 114 138 94 160 116V136Q160 146 149 146H91Q80 146 80 136Z"/>',
  photo:
    '<circle class="a-halo" cx="168" cy="42" r="30"/><circle class="a-moon" cx="168" cy="42" r="18"/>' +
    '<path class="a-ridge" d="M90 136 138 88 168 48 190 84 248 136Z"/>' +
    '<path class="a-dash" d="M40 124 168 44"/><path class="a-line" d="M-70 136H310"/>' +
    '<circle class="a-star" cx="38" cy="112" r="5"/><path class="a-person" d="M32 136V126A6 6 0 0 1 44 126V136Z"/>',
  accuracy:
    '<circle class="a-dim" cx="120" cy="80" r="62"/><circle class="a-dim" cx="120" cy="80" r="40"/><circle class="a-dim" cx="120" cy="80" r="18"/>' +
    '<circle class="a-glow" cx="120" cy="80" r="14"/><circle class="a-disc" cx="120" cy="80" r="5"/>' +
    '<circle class="a-app" cx="156" cy="50" r="5"/><circle class="a-app" cx="84" cy="36" r="5"/><circle class="a-app" cx="168" cy="104" r="5"/>' +
    '<path class="a-dim" d="M120 8v20M120 132v20M48 80h20M172 80h20"/>',
  developers:
    '<rect class="a-phone" x="84" y="14" width="72" height="36" rx="10"/><circle class="a-disc" cx="120" cy="32" r="7"/>' +
    '<path class="a-dim" d="M120 50C120 84 28 70 28 104M120 50C120 84 74 70 74 104M120 50V104M120 50C120 84 166 70 166 104M120 50C120 84 212 70 212 104"/>' +
    [28, 74, 120, 166, 212]
      .map(
        (x) => '<rect class="a-node" x="' + (x - 17) + '" y="104" width="34" height="30" rx="8"/>',
      )
      .join("") +
    [28, 74, 120, 166, 212]
      .map(
        (x) =>
          '<path class="a-sky" d="M' +
          (x - 3) +
          " 113 " +
          (x - 9) +
          " 119 " +
          (x - 3) +
          " 125M" +
          (x + 3) +
          " 113 " +
          (x + 9) +
          " 119 " +
          (x + 3) +
          ' 125"/>',
      )
      .join(""),
  api:
    '<path class="a-sky" d="M74 22C50 22 62 80 38 80 62 80 50 138 74 138M166 22C190 22 178 80 202 80 178 80 190 138 166 138"/>' +
    '<path class="a-sun" d="M88 48H126"/><path class="a-line" d="M88 70H152"/><path class="a-line" d="M88 92H138"/><path class="a-dim" d="M88 114H118M128 114H146"/>',
};

const art = (name: keyof typeof ART) =>
  '<svg class="art" viewBox="0 0 240 160" aria-hidden="true">' + ART[name] + "</svg>";

// --- The pages ---------------------------------------------------------------------------------

/** The topics of "How it works", in the order of the menu. */
export const TOPICS: (Page & { art: keyof typeof ART })[] = [
  {
    path: "methods/",
    menu: "Overview",
    title: "How it works",
    lead: "Where the sun on your screen comes from, how the app knows where the phone points, and how far you can trust it.",
    art: "overview",
  },
  {
    path: "methods/sun/",
    menu: "Position of the sun",
    title: "The position of the sun",
    lead: "From the time and your place to a point in the sky, in five steps.",
    art: "sun",
  },
  {
    path: "methods/air/",
    menu: "The air bends light",
    title: "The air bends the light",
    lead: "The sun that you see at the horizon is not there. The air lifts it by more than its own width.",
    art: "air",
  },
  {
    path: "methods/sky/",
    menu: "Moon and stars",
    title: "The moon, the planets, and the stars",
    lead: "The same question as for the sun, with other models.",
    art: "sky",
  },
  {
    path: "methods/horizon/",
    menu: "The real horizon",
    title: "The real horizon",
    lead: "Behind a mountain, the sun rises later. The app knows the mountain.",
    art: "horizon",
  },
  {
    path: "methods/compass/",
    menu: "Compass and Line up",
    title: "Which way does the phone point?",
    lead: "The compass is the weakest part of the apps. The sky can correct it.",
    art: "compass",
  },
  {
    path: "methods/camera/",
    menu: "The camera",
    title: "From the sky to the screen",
    lead: "A direction in the sky becomes a pixel of the camera image.",
    art: "camera",
  },
  {
    path: "methods/photo/",
    menu: "The spot for a photo",
    title: "The spot for a photo",
    lead: "Alidade turns the question around: where must you stand?",
    art: "photo",
  },
  {
    path: "methods/accuracy/",
    menu: "Accuracy and sources",
    title: "Accuracy and sources",
    lead: "What each error costs, what you should not trust, and where the data comes from.",
    art: "accuracy",
  },
];

const DEVELOPERS: (Page & { art: keyof typeof ART })[] = [
  {
    path: "developers/",
    menu: "Developers",
    title: "Build with the core",
    lead: "One C++ core calculates the sky for all the apps. You can use it too, from C++, Python, JavaScript, Kotlin, or Swift.",
    art: "developers",
  },
  {
    path: "developers/api/",
    menu: "API reference",
    title: "API reference",
    lead: "All functions and types of the core, as they are on the branch main. The text uses the C++ names.",
    art: "api",
  },
];

const PAGES = [...TOPICS, ...DEVELOPERS];
const GITHUB = "https://github.com/andiwand/almucantar";

// --- The parts ---------------------------------------------------------------------------------

/** The sign of the project: the horizon, two almucantars, and the sun. */
const LOGO =
  '<svg viewBox="0 0 32 32" width="30" height="30" aria-hidden="true"><path class="l-arc" d="M3 25A13 13 0 0 1 29 25M9 25A7 7 0 0 1 23 25"/><path class="l-ground" d="M1.5 25H30.5"/><circle class="l-sun" cx="22.5" cy="13.7" r="4"/></svg>';

const OCTOCAT =
  '<svg viewBox="0 0 16 16" width="20" height="20" aria-hidden="true"><path fill="currentColor" d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82A7.6 7.6 0 0 1 8 4.8c.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8"/></svg>';

const link = (href: string, text: string, current: boolean, type = "page") =>
  '<a href="' + href + '"' + (current ? ' aria-current="' + type + '"' : "") + ">" + text + "</a>";

function top(root: string, path: string): string {
  return (
    '<header class="top"><div class="inner">' +
    '<a class="brand" href="' +
    (root || "./") +
    '">' +
    LOGO +
    "<span>almucantar</span></a>" +
    '<nav aria-label="Pages">' +
    link(root + "methods/", "How it works", path.startsWith("methods/"), "true") +
    link(root + "developers/", "Developers", path === "developers/", "true") +
    link(root + "developers/api/", "API", path === "developers/api/", "true") +
    '</nav><a class="github" href="' +
    GITHUB +
    '" aria-label="GitHub">' +
    OCTOCAT +
    "</a></div></header>"
  );
}

function side(root: string, path: string): string {
  const items = path.startsWith("methods/")
    ? TOPICS.map((t) => link(root + t.path, t.menu, t.path === path))
    : [
        link("#start", "Start", false),
        link("#conventions", "Conventions", false),
        link("#recipes", "Recipes", false),
        link("#more", "More", false),
        link("api/", "API reference", false),
      ];
  const name = path.startsWith("methods/") ? "How it works" : "Developers";
  return '<nav class="side" aria-label="Topics"><p>' + name + "</p>" + items.join("") + "</nav>";
}

function hero(path: string): string {
  const page = PAGES.find((p) => p.path === path);
  if (!page) throw new Error("No page for " + path + " in frame.ts");
  const topic = TOPICS.indexOf(page);
  const kicker =
    topic > 0
      ? '<p class="kicker">How it works · ' + topic + " of " + (TOPICS.length - 1) + "</p>"
      : "";
  return (
    '<header class="hero"><div>' +
    kicker +
    "<h1>" +
    page.title +
    '</h1><p class="lead">' +
    page.lead +
    "</p></div>" +
    art(page.art) +
    "</header>"
  );
}

/** The topics as cards, for the overview. */
const cards = (root: string) =>
  '<div class="topics">' +
  TOPICS.slice(1)
    .map(
      (t) =>
        '<a class="topic" href="' +
        root +
        t.path +
        '">' +
        art(t.art) +
        "<div><h3>" +
        t.menu +
        "</h3><p>" +
        t.lead +
        "</p></div></a>",
    )
    .join("") +
  "</div>";

function next(root: string, path: string): string {
  const i = TOPICS.findIndex((t) => t.path === path);
  const to = (t: Page | undefined, word: string) =>
    t
      ? '<a class="' +
        word.toLowerCase() +
        '" href="' +
        root +
        t.path +
        '"><span>' +
        word +
        "</span>" +
        t.menu +
        "</a>"
      : "<span></span>";
  return (
    '<nav class="pager" aria-label="Next topic">' +
    to(TOPICS[i - 1], "Back") +
    to(TOPICS[i + 1], "Next") +
    "</nav>"
  );
}

const footer = (root: string) =>
  '<footer class="bottom"><div class="inner"><p>Open source, <a href="' +
  GITHUB +
  '/blob/main/LICENSE">MPL-2.0</a></p><p>' +
  link(root + "sonnseite/", "Sonnseite", false) +
  link(root + "sternstunde/", "Sternstunde", false) +
  link(root + "alidade/", "Alidade", false) +
  link(root + "privacy/", "Privacy", false) +
  "</p></div></footer>";

export function frame(): Plugin {
  return {
    name: "almucantar-frame",
    transformIndexHtml: {
      order: "pre",
      handler(html, { path: file }) {
        const path = file.replace(/^\//, "").replace(/index\.html$/, "");
        const root = "../".repeat(path.split("/").length - 1);
        const parts: Record<string, () => string> = {
          top: () => top(root, path),
          side: () => side(root, path),
          hero: () => hero(path),
          cards: () => cards(root),
          next: () => next(root, path),
          footer: () => footer(root),
        };
        return html.replace(/<!-- frame:(\w+) -->/g, (_, name: string) => {
          if (!parts[name]) throw new Error("No part " + name + " in frame.ts");
          return parts[name]();
        });
      },
    },
  };
}
