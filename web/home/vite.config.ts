import { resolve } from "node:path";
import { defineConfig } from "vite";
import { frame, TOPICS } from "./frame";

export default defineConfig({
  // Relative paths, because GitHub Pages serves the page under /almucantar/.
  base: "./",
  plugins: [frame()],
  // The same settings for the WebAssembly core as in the websites of the apps: no pre-bundling, and
  // the dev server can read the build of the core outside of the project.
  optimizeDeps: { exclude: ["@almucantar/core"] },
  server: { fs: { allow: ["../.."] } },
  build: {
    target: "es2022",
    rollupOptions: {
      // The page of the family, the privacy policy of the apps (/privacy/), which the stores link
      // to, and the documentation: the methods (/methods/), the core (/developers/), and its API
      // reference (/developers/api/), which scripts/site/build_api.py writes.
      input: {
        main: resolve(__dirname, "index.html"),
        privacy: resolve(__dirname, "privacy/index.html"),
        ...Object.fromEntries(
          TOPICS.map(({ path }) => [
            path.replace(/\/$/, "").replace("/", "-"),
            resolve(__dirname, path, "index.html"),
          ]),
        ),
        developers: resolve(__dirname, "developers/index.html"),
        api: resolve(__dirname, "developers/api/index.html"),
      },
    },
  },
});
