# AGENTS.md

Orientation for agents: what this is, the layout, the build loop, and the
conventions. The design and the milestones are in [`PLAN.md`](PLAN.md). The
user documentation is in [`README.md`](README.md). A module with its own
`AGENTS.md` has the rules for that module. Read it before you change the module.

## What this is

almucantar is one C++ core that calculates the sky, and the apps that use it (PLAN.md 14). The
first app is Sonnseite (sunradar before): it shows the path of the sun on top of the camera
image, so you can see when the sun is at a given place in the sky. The second app is Sternstunde
(starradar before), the sky map. The third app is Alidade (shotradar before), the photo planner
(web and Android, no iOS app yet). PLAN.md 14.4 has the names and the state of the rename.

The repository is a monorepo. The apps are grouped by platform: each platform is one build, with
a shared part and one part for each app.

| Path | What | Has `AGENTS.md` |
|---|---|---|
| `core/` | The C++ library almucantar with all its bindings (Python, Android, WASM, and Apple). There is one core for all apps. | yes |
| `android/` | The Android apps: one Gradle project with the module `shared/` and one module per app (`sonnseite/`, `sternstunde/`, `alidade/`). It uses `core/android` as a composite build, and contains no C++. | yes |
| `ios/` | The iOS apps: one XcodeGen project with `Shared/` and one folder per app (`Sonnseite/`, `Sternstunde/`, `Alidade/`). It uses the Swift package of `core/apple`. | yes |
| `web/` | One npm workspace: `shared/` (`@almucantar/web-shared`), the page of the family (`home/`), and for each app its PWA and its website (`sonnseite/app/`, `sonnseite/site/`, `sternstunde/app/`, `sternstunde/site/`, `alidade/app/`, `alidade/site/`). It uses `core/wasm`. The workflow `web.yml` deploys them to GitHub Pages: `/`, `/sonnseite/`, `/sonnseite/app/`, `/sternstunde/`, `/sternstunde/app/`, `/alidade/`, and `/alidade/app/`. | yes |
| `assets/` | The logos (`sonnseite-logo.svg`, `sternstunde-logo.svg`, `alidade-logo.svg`), the offline base map (`assets/basemap/`), the star data (`assets/stars/`), the main cities of the time zones (`assets/tzdata/`), and the holds that test the alignment on each platform (`assets/aimhold/`, written by `scripts/aimhold.py`). | no |
| `design/` | The redesign: the proposal as one page, and the rules that are the same on all platforms (`2026-12-20-implementation.md`). Read the rules before you change the alignment, or a text or a control that all platforms have. | no |
| `Package.swift` | The Swift package of the core. It must be at the root, because SwiftPM needs that for a package from a Git URL. | no |
| `scripts/` | Repository tools: `format`, `release.py`, the base map, the star data, the horizon of a website chapter and the API reference (`site/`), the store screenshots, and the pinned versions of the dev tools. | no |
| `screenshots/` | The design of the store screenshots and the description of the pipeline (`README.md`). The scripts are in `scripts/screenshots/`, the framing is the package storeframe, the lanes in `android/fastlane/` and `ios/fastlane/`. | no |
| `.github/workflows/` | One workflow per platform and per package, with path filters. | no |

A new app gets a module or a folder on each platform next to `sonnseite`, and uses the shared part
of the platform. The shared part never depends on an app. Code moves to the shared part when a
second app needs it.

The model is the one of OpenDocument.core: one core with a small public API, one
binding per language, and one package per binding. The apps use the packages and
contain no C++. `PLAN.md` section 3 explains why.

## Setup

1. Install CMake 3.24 or later, Conan 2, and a C++20 compiler.
2. Make the venv with the pinned dev tools:

   ```sh
   python3 -m venv .venv && .venv/bin/pip install -r scripts/requirements-dev.txt
   ```

The build loop of the core is in [`core/AGENTS.md`](core/AGENTS.md). For Android, use the JDK
of Android Studio (`JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`)
and set `ANDROID_HOME`. Install and test on an emulator only (`ANDROID_SERIAL`), because a
phone can be connected. For Apple, install Xcode and XcodeGen (`brew install xcodegen`).

## Conventions for all projects

- Format before each commit: `scripts/format`. CI runs `scripts/format --check`.
- Commit messages follow Conventional Commits. The scope is the project or the
  binding: `feat(core): ...`, `fix(python): ...`, `feat(android): ...`, `ci: ...`, `docs: ...`.
  The release calculates the next version from the commit messages, so write them carefully.
- A change that a user of a project notices gets an entry under `## Unreleased` in
  the `CHANGELOG.md` of that project (`core/`, or the folder of the app, for example
  `android/sonnseite/`), in the same commit or pull request.
- Commit messages, code comments, and documentation use Simplified Technical
  English: one idea per sentence, the active voice, the present tense, one word for
  one meaning, and short common words. Identifiers and error strings stay as they are.
- End commit messages with the `Co-Authored-By` line of the agent. Put the
  `🤖 Generated with [Claude Code](https://claude.com/claude-code)` line at the top of
  a pull request body.

## Releasing

Each project has its own version and tag: `core-vX.Y.Z` (the core and all its packages), and one
project for each app on each platform: `sonnseite-android-vX.Y.Z`, `sonnseite-ios-vX.Y.Z`,
`sonnseite-pwa-vX.Y.Z`, the same three for Sternstunde, `alidade-android-vX.Y.Z`, and
`alidade-pwa-vX.Y.Z`. The tags `X.Y.Z` without a prefix belong to the Swift package of the core:
`publish-core.yml` makes them, and SwiftPM needs them. Do not delete them. The paths of a project in `scripts/release.py` are the paths of its app,
the shared part of its platform, and the assets that it uses. The flow is the one of
OpenDocument.core.

1. Write the changes under `## Unreleased` of the changelog of the project, in the commit that
   makes them. An empty `## Unreleased` stops the release.
2. Run the workflow `release` (Actions → release → Run workflow) with the project. Keep
   `dry_run` on first: the summary shows the version, the stamp, and the release notes.
3. Run it again without `dry_run`. Set `prerelease` for a version that is not ready for all
   users. The workflow commits `chore(release): <tag> [skip ci]` and creates a draft release.
4. Publish the draft on GitHub. The published release starts `publish-core.yml` (npm, PyPI,
   Maven Central, and the Swift package), `android-release.yml` (the APK of the app, and the
   app bundle to the track internal of Google Play), or `ios-release.yml` (the app to TestFlight).
   A PWA needs no publish step, because GitHub Pages deploys `main`.

`scripts/release.py` runs the same steps by hand (`version`, `check`, `stamp --dry-run`,
`notes`). git cliff (`.github/cliff.toml`) calculates the version from the Conventional
Commits: `feat` gives a minor step, `fix` and the rest a patch step, `!` a major step. Before
1.0.0, `!` gives a minor step, so a project leaves 0.x only with an explicit version.

A registry without credentials is skipped with a notice, and the files are still attached to
the release. The credentials are described at the top of each publish workflow.

