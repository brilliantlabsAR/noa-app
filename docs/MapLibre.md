# MapLibre in Noa

How the Home (World) map uses MapLibre today. For what the map shows (Local
and Global, the crowd, post bubbles) see `MAP_SYSTEM.md` and
`MAP_SOCIAL_POSTS.md`.

## Package

- `maplibre: ^0.4.1` in `pubspec.yaml` (`0.4.1` in `pubspec.lock`). The app
  adds only `maplibre`. `maplibre_native`, `maplibre_native_ffi`,
  `maplibre_platform_interface` and `maplibre_web` come in as transitive
  dependencies.
- On Android and iOS, `maplibre_native` draws the map through the MapLibre
  Native C API into a Flutter `Texture` (no platform view). Android renders
  with OpenGL ES 3.0, iOS with Metal.
- The native library is not in the package. The `maplibre_native_ffi` build
  hook downloads it from the `maplibre/maplibre-native-ffi` GitHub release the
  package pins, checks it against a SHA-256, and caches it under
  `.dart_tool/hooks_runner/maplibre_native_ffi`. The first build for each
  platform (and a build after `flutter clean`) needs network access to
  github.com.

## Minimum OS

- The package asks for Android API 24 and iOS 15.
- The app asks for more: Android `minSdk = 28`
  (`android/app/build.gradle.kts`) and iOS 17.0 for the Runner target
  (`ios/Runner.xcodeproj/project.pbxproj`). The app's numbers win.

## Style and tiles

- `lib/core/constants/map_style_constants.dart` (`MapStyleConstants`):
  - `openStyleAsset` / `styleUrl`: `assets/map/noa_open_style.json`, the one
    style the map loads (`MapStyle.asset` in `_stableMapOptions`,
    `lib/features/world/ui/pages/world_page/world_page_camera_mixin.dart`).
  - `openRegionsAsset`: `assets/map/noa_regions.geojson`, states and
    provinces drawn as a fill on the zoomed-out map (`WorldRegionLayer`,
    `lib/features/world/services/world_region_layer.dart`).
  - `labelFont`: the font for the map's own text.
  - `waterLayerId`: the style's `water` layer, used by the Global crowd.
- The style has one vector source (OpenMapTiles schema) and a `glyphs` URL.
  Both URLs are written in the style JSON itself. There is no map key and no
  `.env` entry for the map: nothing is filled in at run time.
- To use another tile server, change the source `url` and `glyphs` in
  `assets/map/noa_open_style.json`. The layers expect the OpenMapTiles
  schema.
- `assets/map/noa_countries.bin` is not drawn. It tells the Global crowd which
  country a point is in (`MapCountryGrid`,
  `lib/features/world/services/map_country_grid.dart`). It is built by
  `scripts/map/build_country_grid.py`.

## Attribution

- `MapStyleConstants.creditText` matches the style source's `attribution`.
- `MapCreditChip` (`lib/features/world/widgets/map_credit_chip.dart`) shows
  `creditShortText` on the map. It folds to an info icon after
  `MapCreditChip.showFor`, and tapping the words opens `creditUrl`.
- The full credit is also on the Legal notices page
  (`lib/features/profile/ui/pages/legal_notices_page.dart`).

## Tile cache

- `MapAmbientCacheService.applyCap`
  (`lib/features/world/services/map_ambient_cache_service.dart`) caps the
  ambient tile cache at `MapNativeLayerConstants.ambientCacheMaxBytes` through
  `OfflineManager`. It runs once, after the base images are added to the
  style (`WorldNativeMarkerController`).
- `clearAmbientCache` runs when a mini app has covered the map for a while
  (`_scheduleMiniAppAmbientClear` in `world_page.dart`).
- maplibre 0.4 keeps its cache in `maplibre_native.db` in the app support
  folder. The old cache files of maplibre 0.3 are deleted once
  (`_deleteOldSdkCache`).
- iOS: `excludeMapCacheFromBackup()` in `ios/Runner/AppDelegate.swift` marks
  `maplibre_native.db` as excluded from iCloud and computer backups. It runs
  at launch and each time the app goes to the background, and skips a missing
  file.

## Markers

- Every pin is a native symbol layer fed by GeoJSON. `MapLibreMap` gets no
  widget children.
- `WorldNativeMarkerController`
  (`lib/features/world/services/world_native_marker_controller.dart`) owns
  the sources and layers named in `MapNativeLayerConstants`
  (`lib/features/world/constants/map_native_layer_constants.dart`): solo
  pins, your own pin, their shadows, and the Global crowd.
- Avatar pictures are style images added with `addImages`, managed by
  `WorldMarkerIconCache`. Caps: `iconDecodeMaxPx`, `crowdFaceImagePx`,
  `maxStyleAvatarImages`, `maxPaintedSoloSymbols`,
  `maxPaintedClusterSymbols`.
- Post bubbles are their own symbol layers (`WorldPostBubbleLayer`,
  `lib/features/world/services/world_post_bubble_layer.dart`).

## Gestures

- The map sits inside `IgnorePointer` and has `MapMovements.none()`
  (`_stableMapOptions`). MapLibre's own gestures are off.
- `WorldMapGestureHandler`
  (`lib/features/world/services/world_map_gestures.dart`) reads every touch
  in Flutter: pinch moves between Local and Global, a one-finger drag pans on
  Global, a horizontal swipe changes shell tabs, and a tap selects a pin.
- MapLibre's `onClick` does not fire under `IgnorePointer`. A tap is passed
  in from Flutter (`world_page_taps_mixin.dart`): post bubbles first, then
  `WorldNativeMarkerController.hitTest`, which runs
  `queryRenderedFeatures` on `MapNativeLayerConstants.hitTestLayerIds` and
  falls back to on-screen pin boxes.
- Camera limits: `minZoom: 1`, `maxZoom: 20`,
  `maxPitch: MapViewportConstants.localMaxPitch`.

## Tests

- `test/core/constants/map_style_constants_test.dart`: the map loads the
  bundled style.
- `test/features/world/map_country_grid_test.dart`,
  `world_native_geojson_test.dart`, `world_marker_icon_cache_test.dart`.
