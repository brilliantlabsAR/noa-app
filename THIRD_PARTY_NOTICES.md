# Third-party notices

This file lists what the Noa app bundles or builds that comes from someone else, and the terms for Brilliant Labs' own art. The app's source code is licensed under the Apache License 2.0 ([`LICENSE`](LICENSE), [`NOTICE`](NOTICE)).

Packages resolved at build time (Dart packages from `pubspec.lock`, Swift packages, Gradle and Maven dependencies) ship their own licence files with their sources and are not repeated here.

## Bundled third-party code and data

| Item | Where in this repo | Author | Licence |
| --- | --- | --- | --- |
| liblc3 (LC3 audio codec) | `native/liblc3/` (built into the Android and iOS apps) | Google LLC | Apache License 2.0 (<https://www.apache.org/licenses/LICENSE-2.0>); the notice is at the top of each source file |
| Dogica pixel font (regular, bold, pixel, pixel bold) | `assets/fonts/dogica/` | Roberto Mocci | SIL Open Font License 1.1 (<https://openfontlicense.org>); the licence text is embedded in each font file |
| Natural Earth 1:50m Admin 0 countries | `assets/map/noa_countries.bin` (built by `scripts/map/build_country_grid.py`) | Natural Earth | Public domain (<https://www.naturalearthdata.com/about/terms-of-use/>) |
| Natural Earth admin-1 states and provinces (simplified) | `assets/map/noa_regions.geojson` | Natural Earth | Public domain |

## Built in from TheStage AI's SDK, not in this repository

On-device AI comes from TheStage AI's SDK ([`docs/THESTAGE_SDK.md`](docs/THESTAGE_SDK.md)). A build that includes it also includes:

| Item | Where it comes from | Licence |
| --- | --- | --- |
| TheStage AI SDK (Android and Apple libraries, models) | TheStage AI's SDK repositories, linked by `scripts/link_qlip_sdk_platforms.sh` | Proprietary; use is under TheStage AI's terms |
| espeak-ng (phonemizer used by the SDK's speech) | Fetched by TheStage AI's SDK setup and compiled into the Android and iOS builds (`scripts/link_qlip_third_party.sh`) | GNU General Public License v3.0 or later, with some files under BSD-2-Clause, Apache-2.0 and the Unicode licence (<https://github.com/espeak-ng/espeak-ng>). Distributing a binary that includes it brings the GPL's obligations. |

## Data used at run time, not bundled

| Item | Used by | Credit shown in the app |
| --- | --- | --- |
| Map tiles: OpenStreetMap data in the OpenMapTiles schema | `assets/map/noa_open_style.json` (the style itself is Noa's own) | "© OpenStreetMap contributors © OpenMapTiles" on the map and on the Legal notices page in Settings |
| MaxMind GeoLite (server-side region routing) | LiveKit connection routing | The Legal notices page in Settings |

## Brilliant Labs art and trademarks

- **Art you may reuse with credit:** the characters, pictures and sounds made for Noa (for example `assets/images/embryo/`, `assets/images/pvc/`, `assets/images/shadow/`, `assets/images/VS.png`, `assets/images/bgRetroBlue.png`, `assets/gif/blast.webp`, `assets/sounds/`) may be reused with credit to Brilliant Labs.
- **Not licensed:** the Noa, Halo and Brilliant Labs names and logos (for example `assets/app_icon.png`, `assets/images/brilliant_logo.png`, `assets/images/noa-logo-blue*.png`, `assets/images/lab-logo.png`, the Android `brilliant_logo` and `ic_notification` drawables, and the iOS app icon). A modified build must use its own name and icon, so it cannot be mistaken for the official app.
- **Regulatory marks** (`assets/images/eu_reg_icons.png`, `fcc_icon.png`, `telec_icon.png`) belong to their certification bodies and describe the certified Halo hardware; a modified build must not use them for anything else.

## Device firmware

| Item | Where | Notes |
| --- | --- | --- |
| Halo firmware image | `assets/firmware/halo/*.bin` | Built by Brilliant Labs from the Halo firmware repository; contains components under their own licences (see that repository): the Halo application code is Apache-2.0, and the Alif Semiconductor SDK code it is built on is under the Alif Semiconductor Software License Agreement, which allows redistribution but limits use to Alif silicon. Sent to Halo during a firmware update. |
| Frame firmware package | `assets/firmware/frame/*.zip` | Built by Brilliant Labs from the Frame firmware repository, which states its own licence and the licences of the components it is built on. Sent to Frame during a firmware update. |
