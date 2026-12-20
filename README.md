# almucantar

[![core](https://github.com/andiwand/almucantar/actions/workflows/core.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/core.yml)
[![python](https://github.com/andiwand/almucantar/actions/workflows/python.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/python.yml)
[![android](https://github.com/andiwand/almucantar/actions/workflows/android.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/android.yml)
[![apple](https://github.com/andiwand/almucantar/actions/workflows/apple.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/apple.yml)
[![web](https://github.com/andiwand/almucantar/actions/workflows/web.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/web.yml)
[![format](https://github.com/andiwand/almucantar/actions/workflows/format.yml/badge.svg)](https://github.com/andiwand/almucantar/actions/workflows/format.yml)
[![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-brightgreen.svg)](LICENSE)

An almucantar is a circle of equal altitude in the sky. This repository has one C++ core that
calculates the sky (the sun, the moon, the planets, the Milky Way, the terrain horizon, and the
projection on a camera image), and the apps that use it.

| App | What | Status |
|---|---|---|
| **Sonnseite** | The path of the sun on the camera image: when is the sun at this place in the sky? | Google Play and the web; iOS in testing |
| **Sternstunde** | The stars, the constellations, the planets, and the Milky Way in the direction of the phone, over the real horizon. | Google Play and the web; iOS in testing |
| **Alidade** | The photo planner: from where and when is the moon, the Milky Way, or the sun behind a landmark? | Google Play and the web; iOS in testing |

**Documentation:** [how it works](https://andiwand.github.io/almucantar/methods/) (the methods and
their accuracy, with interactive figures), and
[the core for developers](https://andiwand.github.io/almucantar/developers/) (examples and the API).

## Sonnseite

<p align="center">
  <img src="assets/sonnseite-logo.svg" alt="Sonnseite" width="128" height="128">
</p>

**Website and web app: <https://andiwand.github.io/almucantar/sonnseite/>**

"Sonnseite" is the Austrian word for the sunny side of a valley. Sonnseite shows the path of the
sun on top of the camera image. You can see when the sun is at a given place in the sky, for
example when you visit a flat.

- The path of the sun with the hours, the horizon, the terrain, and the summer and winter paths,
  on the camera image or on a sky view.
- Put the mark on a window or a gap between roofs: the app shows the time when the sun gets there,
  and one tap shows the dates of the year.
- Any date, time, and place, also offline, with the sunrise and the sunset, also behind the
  terrain.
- A heading filter for indoor use, and "Line up" for a bad compass: put the sun in the ring and hold
  still. The moon, a planet, the line of the mountains, or a landmark work too.
- The sun to 0.02° or better, measured against NASA JPL Horizons.

## Sternstunde

<p align="center">
  <img src="assets/sternstunde-logo.svg" alt="Sternstunde" width="128" height="128">
</p>

**Website and web app: <https://andiwand.github.io/almucantar/sternstunde/>**

A "Sternstunde" (literally "star hour") is the German word for a great moment. Sternstunde is the
sky map: hold up the phone, and it shows the stars to magnitude 6, the 88 constellations, the
planets, the moon in its phase, and the Milky Way, over the real horizon of the terrain and
offline.

## Alidade

<p align="center">
  <img src="assets/alidade-logo.svg" alt="Alidade" width="128" height="128">
</p>

**Website and web app: <https://andiwand.github.io/almucantar/alidade/>**

An alidade is the sighting rule of an astrolabe: you aim it at a target. Alidade is the photo
planner. The plan is one sentence, for example "The moon behind Großglockner from where I am", and it
shows where to stand and when, with the real terrain between you and the subject.

## Download

| App | Android | Web | iOS |
|---|---|---|---|
| Sonnseite | [Google Play](https://play.google.com/store/apps/details?id=at.stefl.sonnseite) | <https://andiwand.github.io/almucantar/sonnseite/app/> | in testing |
| Sternstunde | [Google Play](https://play.google.com/store/apps/details?id=at.stefl.sternstunde) | <https://andiwand.github.io/almucantar/sternstunde/app/> | in testing |
| Alidade | [Google Play](https://play.google.com/store/apps/details?id=at.stefl.alidade) | <https://andiwand.github.io/almucantar/alidade/app/> | in testing |

The [releases](https://github.com/andiwand/almucantar/releases) also have the APKs. An APK has
another signature than the app of Google Play, so one cannot update the other.
The web apps also work offline after the first visit. The iOS apps are not in the App Store: see
[`ios/AGENTS.md`](ios/AGENTS.md).

## The core packages

The packages are not on PyPI, npm, or Maven Central yet. The release
[core-v0.3.0](https://github.com/andiwand/almucantar/releases/tag/core-v0.3.0) has the wheels of the
Python package `almucantar`, the npm package `@almucantar/core`, the Android AAR, and the xcframework.
The Swift package `Almucantar` works with the URL of this repository and the version 0.3.0. The
[page for developers](https://andiwand.github.io/almucantar/developers/) has the steps for each
language.

```sh
# Wheels for Linux x86_64 and macOS arm64, Python 3.10 to 3.14.
pip install almucantar --no-index --find-links https://github.com/andiwand/almucantar/releases/expanded_assets/core-v0.3.0
```

## Repository layout

This repository is a monorepo. The core is one library with one binding per language. The apps
are grouped by platform: each platform is one build with a shared part and one part per app.

| Path | Content |
|---|---|
| `core/` | the C++20 core and its bindings: `core/python/` (PyPI `almucantar`), `core/android/` (AAR), `core/wasm/` (npm `@almucantar/core`), `core/apple/` (Swift package `Almucantar`, `Package.swift` at the root) |
| `android/` | the Android apps (Kotlin, Jetpack Compose): `shared/`, `sonnseite/`, `sternstunde/`, and `alidade/` |
| `ios/` | the iOS apps (SwiftUI): `Shared/`, `Sonnseite/`, `Sternstunde/`, and `Alidade/` |
| `web/` | one npm workspace: `shared/`, `home/` (the page of the family), and for each app `app/` and `site/` (on GitHub Pages under `/sonnseite/`, `/sternstunde/`, and `/alidade/`) |
| `assets/` | the logos, the offline base map, and the star data |

## License

The code is under the [MPL-2.0](LICENSE). The data in `assets/` has its own licenses. One of them does
not allow commercial use: the distances of the stars in `assets/stars/stars.json` (Credit: ESA,
CC BY-NC 3.0 IGO). [`assets/stars/README.md`](assets/stars/README.md) has the details.

## Development

[`AGENTS.md`](AGENTS.md) has the setup, the layout, the conventions, and the release flow. Each
project has its own build and test steps, for example [`core/AGENTS.md`](core/AGENTS.md) for the
C++ core.
