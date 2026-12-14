# Noa Codebase Structure

This guide says where each file lives and why. Read it before you add a new file.
If you are not sure where a file belongs, use the decision table near the end.

Noa is the Flutter companion app for the Brilliant Labs Halo glasses.
The Dart package name is `noa`. The backend is a Django REST API with JWT auth.

Tooling in one line: Flutter 3.50.3 (pinned in `.fvmrc`, run through `fvm`),
Riverpod 3 with code generation, freezed, go_router, and the `material_ui` /
`cupertino_ui` packages in place of `package:flutter/material.dart`.

## Repository map

```
lib/            Dart app code (see below)
test/           Unit and widget tests, same layout as lib/
assets/         Bundled fonts, images, sounds, Lua, map data, firmware
packages/       Vendored Flutter plugin: qlip_sdk (on-device AI)
native/         Vendored C code: liblc3 (LC3 audio codec)
android/        Android host app (Gradle Kotlin script)
ios/            iOS host app and extensions (Swift Package Manager)
scripts/        Setup, rebuild and build-check scripts
docs/           Reference docs (this file included)
```

Local-only folders: `tool/`, `tools/`, `specs/` and `third_party/` are listed
in `.gitignore`. They may exist on a developer machine but are not part of
the repository. See "Supporting folders" below.

## `lib/` top level

```
lib/
├── main.dart       App entry point and startup wiring
├── controllers/    Device, display and LiveKit lifecycle
├── core/           App-wide infrastructure
├── features/       Product features, one folder each
├── models/         Shared data models and API DTOs
├── providers/      Truly global Riverpod providers
├── services/       Cross-feature runtime services
└── widgets/        Shared presentational widgets
```

`main.dart` sets up logging, Firebase, storage, the foreground service and
the provider scope, then runs the app. Do not add feature logic there.

## `controllers/`

Long-lived controllers that own a device or a real-time session. Many
features use them at the same time, so they stay outside `features/`.

| File | What it owns |
| ---- | ------------ |
| `device_controller.dart` | Halo / Frame BLE device: connect, data streams, scripts, firmware |
| `display_controller.dart` | What the Halo display shows and in what order |
| `livekit_controller.dart` | LiveKit room session: audio, tracks, state |
| `livekit_tools_controller.dart` | LiveKit tool calls from the agent |

Large controllers are split into subfolders. `controllers/device/` holds
`device_*_section.dart` parts. `controllers/display/` holds
`display_*_mixin.dart` parts and display helpers. `controllers/livekit/`
holds the room manager and handlers (audio, chat, photo, location,
transcription, glassless).

Put code here only when it manages hardware or a session lifecycle.
Feature UI and feature state do not belong here.

## `core/`

App-wide infrastructure that belongs to no single feature.

| Folder | What it holds |
| ------ | ------------- |
| `api/` | Dio REST client, endpoints, interceptors, mappers, shared repositories |
| `constants/` | Shared `const` values (BLE, audio, firmware, map, program nodes, legal URLs, env) |
| `providers/` | App-level providers: router, page controller, developer mode, glassless mode, standby, voice mode override |
| `router/` | go_router setup |
| `state/` | Top-level app state (`AppStateManager`, `AppState`, user scope) |
| `storage/` | MMKV and secure storage: auth session, tokens, cached user, storage keys |
| `theme/` | Colors, text styles, typography, theme data, animations |
| `utils/` | Stateless helpers (audio, logging, location, capability checks, toasts) |

### `core/api/`

The Dio client is in `api_client.dart`, `api_provider.dart` and
`plain_dio.dart`. REST paths are in `endpoints.dart`. `interceptors/` adds
auth, retry, error, connectivity and log sanitizing. `mappers/` turns JSON
into app models. `repositories/` holds repositories shared by several
features. A repository used by one feature lives in that feature's
`services/` folder (for example `features/posts/services/posts_repository.dart`).

### `core/router/`

`route_constants.dart` holds every route path as a `RouteConstants` field.
`router_config.dart` is the go_router setup. `router_change_notifier.dart`
refreshes the router when app state changes. Route path strings live only
in `route_constants.dart`.

### `core/state/`

`AppStateManager` holds the app-wide auth and Bluetooth status. Features
watch it. Only it changes the top-level app phase.

### `core/theme/`

`app_colors.dart` (`AppColors`), `app_text_styles.dart`, `app_typography.dart`,
`app_theme.dart` (`AppTheme`), component themes (`chat_bubble_theme.dart`,
`input_theme.dart`) and `retro_animations.dart` (shared curves and durations).
Widgets use these tokens. Do not hardcode colors or text styles.

## `features/`

Each product feature owns its own providers, services, models, UI and widgets.

### Feature layout

```
features/<name>/
├── providers/    Riverpod notifiers and providers
├── services/     Business logic, feature repositories, local storage
├── models/       Data classes used only by this feature
├── ui/pages/     Routed screens
├── widgets/      Widgets used only by this feature
├── constants/    Feature-only constants
├── theme/        Feature-only theme values
└── utils/        Feature-only helpers
```

Create only the subfolders a feature needs. Some features add their own
folders, for example `chat/overlay/`, `onboarding/gates/`,
`programs/simple/`, `programs/guided/`, `avatar/embryo/` and `avatar/genesis/`.

### Feature list

| Feature | What it owns |
| ------- | ------------ |
| `advice/` | Advice summaries and pending advice approval |
| `ai_models/` | On-device model registry, downloads, prefetch and load order |
| `app_update/` | Store update and force-update overlay |
| `audio/` | `lc3/` codec (FFI), `loudness/` TTS and Halo volume, `output/` routing |
| `avatar/` | Avatar display, embryo stages, genesis flow, growth HUD, XP schedulers |
| `billing/` | Plans page, App Store billing, entitlements |
| `bluetooth/` | Halo status modal, pairing and firmware update UI |
| `chat/` | Chat overlay state, transcripts, chat bubbles |
| `circles/` | Circle invites |
| `cloud_ai_consent/` | Cloud AI consent page shown before login |
| `connections/` | Story connections and their messages |
| `daily_chapter/` | Daily world chapter |
| `display_pan/` | Halo display pan widget |
| `evolution/` | Avatar evolution state and server sync |
| `game/` | Encounters, PvE and PvP sessions, game push handling |
| `home/` | Home page, splash page, mic session flow |
| `library/` | Library page, developer tools page, display stress tests |
| `login/` | Sign-in page and flow |
| `messaging/` | Keeps the realtime and messaging session alive while signed in |
| `month_recap/` | Monthly recap and share card |
| `navigation/` | Swipe tabs shell page, page and nav bounds |
| `notifications/` | Push token, notification parsing and handling, foreground banners |
| `onboarding/` | Welcome, regulatory page, tutorial, coach marks, onboarding gates |
| `overlay/` | Overlay and modal layers, NPC talk, challenge wizard |
| `permissions/` | Permission consent sheet and state |
| `posts/` | Posts, direct messages, post bubbles on the map |
| `prefs/` | Agent preference catalog |
| `profile/` | Settings page, legal notices page |
| `programs/` | Mini-app (program) editor, node catalog and executor |
| `safety/` | Blocked users and reported content hidden on this device |
| `shadow/` | Shadow NPC |
| `speaker_id/` | Speaker enrollment and identification |
| `speaker_segmentation/` | Speaker turns and labels in a session |
| `tune/` | Settings overlay |
| `world/` | Map, markers, friends, map presence and region layers |

### Screens

Routed screens live in `features/<name>/ui/pages/`. Features with screens
today: `billing`, `cloud_ai_consent`, `home`, `library`, `navigation`,
`onboarding`, `profile`, `programs` and `world`. A large screen keeps its
`part` files in a folder next to it, as in `world/ui/pages/world_page/`.

## `models/`

Shared data models. A model goes here when it maps a REST payload or when
three or more features use it.

```
models/
├── api/       API request and response DTOs (freezed + json_serializable)
├── game/      Encounter and PvP models shared by game, home and others
└── records/   Agents, notifications, user avatar, program nodes
```

A few files sit at the top level, such as `api_key.dart` and
`device_history.dart`. A model used by one feature goes in
`features/<name>/models/`.

## `providers/`

Global Riverpod providers that belong to no feature: whether the agent is
speaking (`agent_speaking_provider.dart`), agent tool activity, usage quota
(`quota_provider.dart`) and which overlay owns the voice session
(`voice_overlay_session_owner.dart`). Keep this folder small. If a provider
belongs to one feature, put it in that feature's `providers/` folder.

## `services/`

Runtime services that more than one feature uses, or that run for the whole
app session.

Top-level files, by area:

| Area | Examples |
| ---- | -------- |
| BLE | `halo_device_bus.dart`, `bluetooth_scanning_service.dart`, `bluetooth_restoration_service.dart`, `dfu_service.dart`, `halo_firmware_updater.dart`, `script_manager.dart` |
| Audio and voice | `voice_activity_service.dart`, `stt_audio_service.dart`, `tts_audio_service.dart`, `mic_muting_service.dart`, `aec_bridge_service.dart` |
| Vision | `vision_language_service.dart`, `image_scene_gate_service.dart`, `vlm_caption_queue.dart` |
| Coordination | `conversation_coordinator.dart`, `overlay_coordinator.dart`, `standby_coordinator.dart`, `session_teardown_coordinator.dart` |
| Other | `user_service.dart`, `connectivity_monitoring_service.dart`, `permission_service.dart`, `live_activity_service.dart`, `noa_api.dart` (`NoaUser` and session types) |

Subfolders:

| Folder | What it holds |
| ------ | ------------- |
| `auth/` | Access token refresh, API environment reset, iOS background task |
| `friends/` | Local friend actions |
| `game/` | Game push payloads, session mappers, async game coordinator |
| `genesis/` | Genesis service and push payload |
| `messaging/` | App message parsing, routing and dedupe |
| `motion/` | Motion mode and speed classification |
| `profile/` | Profile preference sync |
| `realtime/` | Realtime WebSocket connection and map transport |
| `voice/` | Voice pipeline: session mode, turn taking, barge-in, STT, VAS, notes |

Logic used by one feature only goes in `features/<name>/services/`.

## `widgets/`

Shared widgets used by two or more features.

```
widgets/
├── candy/        Candy tile visuals
├── components/   Base button, input, context menu, report dialog
├── global/       App shell: header system, navigation shell, home dock, tiles
├── layout/       PageLayoutBuilder
├── theme/        Shared widget theme
└── toast/        NoaToast
```

Standalone files include `noa_avatar.dart`, `remote_network_image.dart`,
`connectivity_toast_wrapper.dart`, `global_page_header.dart`,
`quota_usage_gauge.dart` and `thinking_dots.dart`.

A widget that shows one feature's data belongs in that feature's `widgets/`.

## Rules

### Imports and ownership

1. Use `package:noa/...` imports across features. Do not use relative
   `lib/` imports across feature boundaries. Relative imports inside one
   feature folder are allowed.
2. A feature may import only from `core/`, `models/`, `services/`,
   `widgets/`, `controllers/`, and other features' `providers/`.
3. A feature must not import another feature's `ui/`, `widgets/` or
   `services/`. If two features need the same widget or service, move it to
   `widgets/` or `services/`.

### Routes and screens

- Screens go in `features/<name>/ui/pages/`.
- Route paths are defined only in `core/router/route_constants.dart`.

### BLE writes

- Every write to the glasses goes through `HaloDeviceBus.sendMessage`
  (`services/halo_device_bus.dart`).
- `HaloDeviceBus` serializes writes on its `BleSendQueue`, so two callers
  never race on the same GATT link. No other file calls the device
  `sendMessage` directly.

### Logging

- Use `package:logging` with `Logger('ClassName')`.
- Do not use `print`. The only console output is the root log handler in
  `core/utils/app_log.dart`.

### Generated code

- Never hand-edit `*.g.dart` or `*.freezed.dart`.
- After changing `@riverpod`, `@freezed` or `@JsonSerializable` code, run:

```bash
fvm dart run build_runner build --delete-conflicting-outputs
```

### File size

Split a file, or a `build()` method, when it nears 300 lines. The code uses
`part` files with private mixins for this. Examples:
`features/chat/providers/chat_overlay_provider.dart` with its
`providers/overlay/chat_overlay_*_mixin.dart` parts, and
`controllers/device_controller.dart` with its `controllers/device/` sections.

### Style

Braces on every `if`, `else` and loop. `analysis_options.yaml` turns on
`curly_braces_in_flow_control_structures` and `avoid_print`. `lefthook.yml`
runs `dart format` on staged Dart files before each commit.

## Decision table

| You are adding | Put it in |
| -------------- | --------- |
| A screen for feature X | `features/X/ui/pages/` |
| A widget only feature X uses | `features/X/widgets/` |
| A widget used by 2+ features | `widgets/` |
| A provider for feature X | `features/X/providers/` |
| Logic or a repository only feature X uses | `features/X/services/` |
| Logic used by 2+ features | `services/` |
| A repository shared by several features | `core/api/repositories/` |
| A model for feature X only | `features/X/models/` |
| A model for a REST payload, or used by 3+ features | `models/` |
| A constant used by 2+ features | `core/constants/` |
| A constant used only by feature X | `features/X/constants/` |
| Colors, text styles, theme data | `core/theme/` |
| A stateless helper | `core/utils/` |
| A device or session controller | `controllers/` |
| A route path | `core/router/route_constants.dart` |
| A top-level app phase change | `core/state/app_state_manager.dart` |

## Naming

| Type | Convention | Example |
| ---- | ---------- | ------- |
| Riverpod notifier class | `<Name>Notifier` | `ChatOverlayNotifier` |
| Generated provider | from the class or function name | `chatOverlayNotifierProvider`, `agentSpeakingProvider` |
| Service | `<Name>Service` or a role name | `VoiceActivityService`, `ConversationCoordinator` |
| Screen | `<Name>Page` | `SettingsPage` |
| Freezed model | `<Name>` with `.freezed.dart` part | `UserAvatar` |
| Constants file | `<domain>_constants.dart` | `bluetooth_constants.dart` |
| Repository | `<domain>_repository.dart` | `posts_repository.dart` |

## `test/`

`test/` mirrors `lib/`: `controllers/`, `core/`, `features/`, `models/`,
`providers/`, `services/` and `widgets/`. Each test file ends in `_test.dart`
and sits at the same relative path as the code it tests. Run all tests with
`fvm flutter test`.

## `assets/`

Every asset folder used in Dart is declared in `pubspec.yaml` under
`flutter: assets:`.

```
assets/
├── app_icon.png   Launcher icon source
├── firmware/      Bundled OTA firmware: halo/ (.bin) and frame/ (.zip)
├── fonts/dogica/  Dogica pixel font, four weights
├── gif/           blast.webp, the avatar hatch animation
├── icons/         SVG and PNG icons, menu/ for nav icons
├── images/        Raster images with 2x/ and 3x/ variants, embryo/, pvc/, shadow/, tutorial/
├── lua/           Halo Lua scripts: src/ (edit) and min/ (shipped)
├── map/           Map style, regions and country grid data
└── sounds/        Short WAV cues (BLE connect, mic mute, win, lose, XP coin)
```

Asset rules:

1. Declare every new asset folder in `pubspec.yaml`.
2. Edit Lua in `assets/lua/src/`. The shipped copies in `assets/lua/min/`
   are generated from it; keep both in step and bump `app_version.lua` and
   `app_version.min.lua` when the Lua changes.
3. When you add Halo firmware, update `haloFirmwareVersion` in
   `core/constants/firmware_versions.dart`.
4. When an image has `2x/` and `3x/` variants, update all of them.

Server URLs and the other public build config come from `.env`;
`.env.template` shows the keys. Never put a token or password in it: it ships
inside the app.

## `packages/qlip_sdk/`

A vendored Flutter plugin for the on-device AI models (voice and vision).
`pubspec.yaml` pulls it in with a `path:` dependency. Only its Dart code,
`README.md` and `pubspec.yaml` are real files here; its `ios/`, `macos/` and
`android/` folders are symlinks to sibling SDK checkouts, created by
`scripts/setup_dev.sh`. Read `packages/qlip_sdk/README.md` first.

## `native/liblc3/`

The open-source LC3 audio codec in C, vendored as is. The Dart FFI bindings
in `lib/features/audio/lc3/lc3_bindings.dart` call into it.

- Android builds it through `android/app/src/main/cpp/CMakeLists.txt`
  and loads `liblc3.so`.
- iOS links it into the app through the Xcode project.

Do not change the C source except to apply an upstream patch.

## `android/`

- Gradle Kotlin script files: `settings.gradle.kts`, `build.gradle.kts`,
  `app/build.gradle.kts`.
- Android Gradle Plugin 9 (`com.android.application` in `settings.gradle.kts`).
- `gradle.properties` turns on `android.builtInKotlin=true` (AGP compiles
  Kotlin; no module applies `org.jetbrains.kotlin.android`) and
  `android.newDsl=true`.
- Two product flavours, `dev` (default) and `prod`, share one application ID.
- `ai_packs/` holds Play asset pack modules for on-device models.
- Native code: `app/src/main/kotlin/` and `app/src/main/cpp/`.

## `ios/`

- Swift Package Manager only. `pubspec.yaml` sets
  `enable-swift-package-manager: true`, and there is no `Podfile`.
- `Runner/` is the app (Swift sources, `Info.plist`, `PrivacyInfo.xcprivacy`).
- `NoaSessionActivity/` is the Live Activity extension.
- `AssetDownloader/` handles background asset downloads.
- `Flutter/` holds per-flavour xcconfig files (`Debug-dev`, `Release-prod`, and so on).
- `config/dev/` and `config/prod/` hold per-flavour Firebase config.
- `fix_package_swift.sh` must run after `flutter pub get`; see `scripts/README.md`.

## Supporting folders

| Folder | What it holds |
| ------ | ------------- |
| `scripts/` | `setup_dev.sh` (first-time setup), `clean_rebuild.sh`, qlip SDK linking, `scan_build_credentials.py`, `map/build_country_grid.py`. Start with `scripts/README.md`. |
| `tool/` | `strip_lua.dart`, which regenerates `assets/lua/min/` from `assets/lua/src/` (`fvm dart run tool/strip_lua.dart`). Other files in `tool/` stay local (git-ignored). |
| `tools/` | Local only (git-ignored). An API health check page and proxy. |
| `third_party/` | Local only (git-ignored). Symlinked by `scripts/link_qlip_third_party.sh` for the Android native build. |
| `docs/` | Reference docs. Index in `docs/README.md`. |

## Where to read next

- `HALO_BLE_PROTOCOL.md`: how the app talks to Halo over BLE.
- `VOICE_MODES.md`: voice session modes, wake word, STT and TTS.
- `ON_DEVICE_AI.md`: on-device models and how they load.
- `MINI_APPS.md`: programs (mini-apps), the editor and the executor.
- `MAP_SOCIAL_POSTS.md`: the map, friends and posts.
- `BILLING.md`: plans and in-app purchases.
- `PUSH_REALTIME.md`: push notifications and the realtime connection.
- `FLAVOURS.md`: the `dev` and `prod` flavours.
- `Auth.md`: sign-in and tokens.
- `GoRouter.md`: routing.
