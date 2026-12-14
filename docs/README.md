# Documentation index

Start with the area specs. Each one says what the area does, its main files, the contract with the server (or with Halo), and how to test it. If something is stale, update it in the same change as the code.

## Area specs

| Area | Doc |
| --- | --- |
| Codebase structure, folder ownership, import rules, tests | [CODEBASE_STRUCTURE.md](CODEBASE_STRUCTURE.md) |
| Halo Bluetooth LE protocol (connect, Lua, display, mic, speaker, camera, OTA) | [HALO_BLE_PROTOCOL.md](HALO_BLE_PROTOCOL.md) |
| Voice modes (Phone and Halo, hybrid and on-device, LiveKit agent) | [VOICE_MODES.md](VOICE_MODES.md) |
| On-device AI models and device keys | [ON_DEVICE_AI.md](ON_DEVICE_AI.md) |
| Setting up your own build (app identity, Firebase, sign-in, server) | [SETUP.md](SETUP.md) |
| Running models on device in your own app (TheStage AI's public SDKs) | [THESTAGE_SDK.md](THESTAGE_SDK.md) |
| Mini-apps (programs, editor, runner, catalog, sharing) | [MINI_APPS.md](MINI_APPS.md) |
| Map, friends, posts and messages | [MAP_SOCIAL_POSTS.md](MAP_SOCIAL_POSTS.md) |
| Plans, purchases and quota | [BILLING.md](BILLING.md) |
| Push notifications, realtime socket, Live Activity, foreground service | [PUSH_REALTIME.md](PUSH_REALTIME.md) |
| Build flavours (`dev`, `prod`) and store build checks | [FLAVOURS.md](FLAVOURS.md) |
| Authentication (email OTP, Google, Apple, JWT) | [Auth.md](Auth.md) |

Build setup (fvm, Swift Package Manager, AGP 9, the TheStage SDK checkouts) is in the [README](../README.md). Changes per release are in the [CHANGELOG](../CHANGELOG.md).

## Reference by topic

- REST client layer (Dio, interceptors, tokens, repositories): [API_CLIENT.md](API_CLIENT.md)
- Routing (go_router, swipe tabs): [GoRouter.md](GoRouter.md)
- How Noa uses MapLibre: [MapLibre.md](MapLibre.md)
- Map crowd layout, pins and the country grid: [MAP_SYSTEM.md](MAP_SYSTEM.md)
- flutter_blue_plus in Noa (version, layers, upgrade checklist): [FLUTTER_BLUE_PLUS.md](FLUTTER_BLUE_PLUS.md)
- Full on-device model reference (iOS and Android): [ON_DEVICE_MODELS.md](ON_DEVICE_MODELS.md)
- Play AI pack modules: [android/ai_packs/README.md](../android/ai_packs/README.md)
- Setup scripts: [scripts/README.md](../scripts/README.md)

## Server host

Set `API_BASE_URL` (and `MINIAPP_SHARE_BASE_URL`) in `.env`; see [SETUP.md](SETUP.md). Never commit real hosts in Dart source.
