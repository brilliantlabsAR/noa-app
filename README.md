# Noa for iOS and Android – the companion app for Halo

Noa is the Flutter companion app for the Brilliant Labs Halo glasses. It also works without glasses (Phone mode): you talk to Noa, it listens and speaks on the phone or on Halo, shows cards and pictures on Halo's display, and runs small "mini-apps".

<p style="text-align: center;"><a href="https://apps.apple.com/app/id6462873937"><img src="https://upload.wikimedia.org/wikipedia/commons/3/3c/Download_on_the_App_Store_Badge.svg" alt="Apple App Store badge" width="125"/></a>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;<a href="https://play.google.com/store/apps/details?id=xyz.brilliant.noa"><img src="https://upload.wikimedia.org/wikipedia/commons/7/78/Google_Play_Store_badge_EN.svg" alt="Google Play Store badge" width="125"/></a></p>

## What this repository is

This is the source code of the Noa app, published so you can read it, learn from it and build your own apps on it. It is not a kit for rebuilding Noa as it ships:

- **The Noa server is not included.** The app talks to a REST API, a realtime socket and a LiveKit voice agent that Brilliant Labs runs. Point the app at your own server; [`docs/API_CLIENT.md`](docs/API_CLIENT.md) lists what the app calls. Brilliant Labs' servers are for the official Noa app only; there is no public access to them.
- **On-device AI comes from TheStage AI.** Noa partners with TheStage AI to run models on the phone (voice activity, wake word, speech to text, voice, vision captions). The Dart wrapper is in [`packages/qlip_sdk/lib/`](packages/qlip_sdk/lib/); the native SDK and the models belong to TheStage AI and are not in this repository. See TheStage AI's public SDKs ([TheStageAI/AppleSDK](https://github.com/TheStageAI/AppleSDK), [TheStageAI/AndroidSDK](https://github.com/TheStageAI/AndroidSDK)) and [contact TheStage AI](https://app.thestage.ai/contact) for access and a key. You can also run your own models, or point the app at your own server or API instead. More: [`docs/THESTAGE_SDK.md`](docs/THESTAGE_SDK.md).
- **Firebase is yours to add.** Push notifications and crash reports use Firebase; the config files are not included, and the app does not use Brilliant Labs' Firebase projects.

Step-by-step setup with your own app identity, Firebase, sign-in and server: [`docs/SETUP.md`](docs/SETUP.md).

So the app does not run as-is from a fresh clone. Everything else (the Halo Bluetooth protocol, the voice pipeline, the map, mini-apps, billing, the UI) is here to read and reuse.

## How it works (short)

- **Listening** (voice activity, wake word) always runs on the phone. **Speech** (speech to text and voice) runs on the phone on iOS and on supported Android phones (recent Snapdragon and Pixel); other Android phones run hybrid, with speech through the cloud voice agent. See [`docs/VOICE_MODES.md`](docs/VOICE_MODES.md) and [`docs/ON_DEVICE_AI.md`](docs/ON_DEVICE_AI.md).
- **Halo** connects over Bluetooth LE: Lua scripts on the glasses, display cards, microphone and speaker audio (LC3), camera pictures and firmware updates. See [`docs/HALO_BLE_PROTOCOL.md`](docs/HALO_BLE_PROTOCOL.md).
- **Map, friends and posts** use MapLibre with open map data. See [`docs/MAP_SOCIAL_POSTS.md`](docs/MAP_SOCIAL_POSTS.md).

| Platform | Listening (VAD, wake word) | Speech (STT, TTS) | Runtime |
| --- | --- | --- | --- |
| iOS | On device | On device | Core ML (Core AI engines for some models on iOS 27+) |
| Android, supported Snapdragon or Pixel | On device | On device | TheStage NPU runtime + ONNX Runtime (CPU models) |
| Other Android | On device | Cloud agent (hybrid, LiveKit) | ONNX Runtime (CPU models) |

## Toolchain

| Tool | Version | Where it is set |
| --- | --- | --- |
| Flutter / Dart | 3.50.3 / 3.14 (pinned with [fvm](https://fvm.app)) | `.fvmrc`, `pubspec.yaml` |
| iOS | Swift Package Manager only (no CocoaPods), deployment target 17.0 | `pubspec.yaml`, `ios/Runner.xcodeproj` |
| Android Gradle Plugin / Gradle | AGP 9.3.3 / Gradle 9.5.0, built-in Kotlin | `android/settings.gradle.kts`, `android/gradle.properties` |
| Android SDK | compileSdk 37, minSdk 28 | `android/app/build.gradle.kts` |
| JDK for Gradle | 21 (Android Studio's bundled JBR works) | Android Studio, or `flutter config --jdk-dir` |

## Getting started

1. Install Xcode and/or Android Studio, and [fvm](https://fvm.app). Use `fvm flutter ...` and `fvm dart ...` for every command.
2. Clone this repository. With TheStage SDK access, clone their SDK repositories beside it; `packages/qlip_sdk/ios` and `packages/qlip_sdk/android` are symlinks into them:

   ```text
   your-folder/
   ├── <this repository>/
   ├── TheStageAI.AppleSDK/
   └── TheStageAI.AndroidSDK/
   ```

3. Run `./scripts/setup_dev.sh`. It pins Flutter with fvm, creates `.env` from `.env.template` when it is missing, warns about missing Firebase files, links the SDK, runs `pub get` and the iOS package fix. Details: [`scripts/README.md`](scripts/README.md).
4. Fill in your server and Google sign-in client IDs (`.env`) and add your Firebase files, then `fvm flutter run`. The full walkthrough is [`docs/SETUP.md`](docs/SETUP.md).

Some native parts are downloaded on the first build (the `brilliant_ble` / `brilliant_msg` git packages, the MapLibre Native library, LiveKit's Rust core), so the first build needs network access to github.com.

Lint, tests and code generation:

```sh
fvm flutter analyze
fvm flutter test
fvm dart run build_runner build --delete-conflicting-outputs
```

Halo Lua scripts live in `assets/lua/src/`; after an edit, `fvm dart run tool/strip_lua.dart` rewrites the shipped copies in `assets/lua/min/`.

### Your own build

Every file a build under your own accounts changes (how to set each one up: [`docs/SETUP.md`](docs/SETUP.md)):

| What | Where |
| --- | --- |
| Server URLs | `.env` (`API_BASE_URL`, `MINIAPP_SHARE_BASE_URL`) |
| Google sign-in client IDs | `.env` (`GOOGLE_SERVER_CLIENT_ID`, `GOOGLE_IOS_CLIENT_ID`); the reversed iOS client ID is a URL scheme in `ios/Runner/Info.plist` |
| Firebase (push, crash reports), one project per flavour | add `android/app/src/{dev,prod}/google-services.json`, `ios/config/{dev,prod}/GoogleService-Info.plist` and `firebase.json` (`flutterfire configure` creates them). The Android Gradle plugin and an iOS build phase need these files, and the app initialises Firebase at start |
| Bundle ID / applicationId (`xyz.brilliant.noa`) | `android/app/build.gradle.kts` (`applicationId`), `ios/Runner.xcodeproj` (`PRODUCT_BUNDLE_IDENTIFIER` for Runner, `NoaSessionActivity`, `AssetDownloader`, `RunnerTests`) |
| Apple team | `ios/Runner.xcodeproj` (`DEVELOPMENT_TEAM`) |
| App group (`group.xyz.brilliant.noa`) | the four `.entitlements` files under `ios/`, `ios/Runner/Info.plist`, `ios/AssetDownloader/Info.plist`, `ios/NoaSessionActivity/NoaSessionActivityLiveActivity.swift`, `lib/services/live_activity_service.dart` |
| Mini-app share link hosts | `android/app/src/main/AndroidManifest.xml` (intent filters), `ios/Runner/Runner.entitlements` and `RunnerRelease.entitlements` (`applinks:`) |
| Map tiles and glyphs | `assets/map/noa_open_style.json` (`sources`, `glyphs`); it uses the public [OpenFreeMap](https://openfreemap.org) server, and any OpenMapTiles server works |
| On-device AI | TheStage SDK access (above), or your own models |

Do not regenerate `ios/` or `android/` with `flutter create`: both folders carry the app's own native code and build setup.

## Privacy and services

This code is the Noa app; Noa's servers are not part of it. The app sends data only to the server you configure, plus the services you set up: Firebase (push and crash reports, in your own Firebase project), the LiveKit server your backend hands out for voice sessions, and the map tile server in `assets/map/`. On supported phones, listening, wake word, speech to text and voice run on the device through TheStage AI's SDK. The app has no ads or analytics SDK and does not read contacts. Location is used only while the app is open. Accounts can be deleted from Settings. What your server stores, and for how long, is up to your server.

## Documentation

Start at the docs index, [`docs/README.md`](docs/README.md). Main area specs:

- Codebase structure and import rules: [`docs/CODEBASE_STRUCTURE.md`](docs/CODEBASE_STRUCTURE.md)
- Halo Bluetooth LE protocol: [`docs/HALO_BLE_PROTOCOL.md`](docs/HALO_BLE_PROTOCOL.md)
- Voice modes (Phone and Halo): [`docs/VOICE_MODES.md`](docs/VOICE_MODES.md)
- On-device AI and device keys: [`docs/ON_DEVICE_AI.md`](docs/ON_DEVICE_AI.md)
- Mini-apps: [`docs/MINI_APPS.md`](docs/MINI_APPS.md)
- Map, social and posts: [`docs/MAP_SOCIAL_POSTS.md`](docs/MAP_SOCIAL_POSTS.md)
- Billing: [`docs/BILLING.md`](docs/BILLING.md)
- Push notifications and realtime: [`docs/PUSH_REALTIME.md`](docs/PUSH_REALTIME.md)
- Build flavours: [`docs/FLAVOURS.md`](docs/FLAVOURS.md)
- Changes: [`CHANGELOG.md`](CHANGELOG.md)

## Related projects

| Project | What it is | How Noa uses it |
| --- | --- | --- |
| [brilliantlabsAR/halo-firmware](https://github.com/brilliantlabsAR/halo-firmware) | Firmware for Halo (Zephyr RTOS, Lua runtime for on-device apps) | The firmware image the app installs on Halo (`assets/firmware/halo/`); it runs the Lua scripts the app sends (`assets/lua/`) |
| [brilliantlabsAR/brilliant_sdk](https://github.com/brilliantlabsAR/brilliant_sdk) | SDK for apps that talk to Halo and Frame (Bluetooth transport, message framing, data types) | The `brilliant_ble` and `brilliant_msg` Flutter packages, pinned in `pubspec.yaml` |
| [brilliantlabsAR/frame-codebase](https://github.com/brilliantlabsAR/frame-codebase) | Firmware and hardware (RTL) code for Frame, Brilliant Labs' earlier glasses | The Frame firmware package in `assets/firmware/frame/` |
| [TheStageAI/AppleSDK](https://github.com/TheStageAI/AppleSDK), [TheStageAI/AndroidSDK](https://github.com/TheStageAI/AndroidSDK) | TheStage AI's public on-device AI SDKs | See [`docs/THESTAGE_SDK.md`](docs/THESTAGE_SDK.md) |
| [docs.brilliant.xyz](https://docs.brilliant.xyz) | Brilliant Labs developer documentation | Guides for building on Brilliant Labs glasses |

## Contributing and security

See [`CONTRIBUTING.md`](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md). To report a security problem, follow [`SECURITY.md`](SECURITY.md) instead of opening a public issue.

## Licence

The app's source code is licensed under the [Apache License 2.0](LICENSE) (see also [`NOTICE`](NOTICE)). The Noa, Halo and Brilliant Labs names and logos are not covered by it; Noa's art (characters, pictures, sounds) may be reused with credit to Brilliant Labs. Third-party code, data, fonts and firmware: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
