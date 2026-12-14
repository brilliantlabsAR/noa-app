# On-device models with TheStage AI

Noa partners with [TheStage AI](https://app.thestage.ai) to run models on the phone: voice activity, wake word, speech to text, voice, speaker check and vision captions.

## What is in this repository

- The Dart side of Noa's integration: the wrapper in [`packages/qlip_sdk/lib/qlip_sdk.dart`](../packages/qlip_sdk/lib/qlip_sdk.dart) and the app code that uses it (model loading, the voice pipeline, vision). How Noa uses the models is described in [`ON_DEVICE_AI.md`](ON_DEVICE_AI.md).
- Not included: the native SDK build and the model packs Noa ships with. They belong to TheStage AI. The `packages/qlip_sdk/ios` and `android` folders are links to that private build, so they are empty in a fresh clone.

## Running models on device in your own app

Use TheStage AI's public SDKs:

- iOS and macOS: [TheStageAI/AppleSDK](https://github.com/TheStageAI/AppleSDK) (Flutter plugin `plugin/thestage_apple_sdk`)
- Android: [TheStageAI/AndroidSDK](https://github.com/TheStageAI/AndroidSDK) (Flutter plugin `plugin/thestage_android_sdk`)

To run models on device, [contact TheStage AI](https://app.thestage.ai/contact) for access and a key. Their READMEs explain setup, keys and the Flutter examples.

## Moving this code to the public SDKs

A key from TheStage AI is not enough on its own: this code is written against Noa's own build of the SDK, and the public SDKs differ from it. Expect to change these parts. Check each against TheStage AI's READMEs, which are the source of truth.

1. **Dependencies.** Noa uses one plugin, `qlip_sdk`, as a local package linked to the private build. The public SDKs are two plugins, `thestage_apple_sdk` (iOS) and `thestage_android_sdk` (Android), added as git dependencies as their READMEs show. Remove the `qlip_sdk` package and the scripts that link it (`scripts/link_qlip_sdk_platforms.sh`, `link_qlip_third_party.sh`, `setup_qlip_android.sh`, and their calls in `setup_dev.sh` and `clean_rebuild.sh`). On iOS, the Runner also uses a few private-build calls (background model downloads in `AppDelegate`) that the public SDK does not have.
2. **The wrapper.** The app calls the SDK only through `QlipSdk` in [`packages/qlip_sdk/lib/qlip_sdk.dart`](../packages/qlip_sdk/lib/qlip_sdk.dart) (about 80 calls in 24 files). The easiest path is to keep that API and rewrite its inside on top of the two public plugins. Both plugins export the same class names, so import them with prefixes and choose by platform. Most calls map to a similar public call (often only renamed to snake_case); starting a model takes different arguments (device names, how a model revision is pinned). Some things Noa uses have no public equivalent (Apple-hosted model packs, diagnostics, thermal settings, some speaker and diarization helpers); switch those features off or replace them.
3. **Keys.** The public SDKs take an API token from TheStage AI (`initialize(api_token: ...)`) and check it online. Noa's device-key flow (a client id, App Attest or a Play key, confirmed through Noa's server at `/api/thestage/device-keys/`) does not exist in the public SDKs, so remove it (`TheStageDeviceKeyAuth`, `theStageClientId`). Never put the token in `.env`: it is bundled into the app and anyone can read it. For development, TheStage's examples pass it with `--dart-define-from-file`; for releases, follow their licensing docs.
4. **Devices.** The public Apple plugin needs iOS 18 (this app targets iOS 17). The public Android plugin runs on Qualcomm Snapdragon (8 Gen 2 and newer), arm64 only, and the app adds `TheStageCore.aar` and its runtime libraries as its README describes. Noa's Pixel support comes from its own build.
5. **Models.** The public SDKs download models from Hugging Face. Noa's Android Play asset packs (`android/ai_packs`, `assetPacks` in Gradle) are optional; without the pack folders the Gradle build stops, so remove those modules or add your own packs. Check every model name and revision the app asks for against the public SDK's supported list; not every model Noa uses is available there yet.

After the switch, run `fvm flutter analyze` and `fvm flutter test`, then test on a supported phone.

## Other options

You do not have to use TheStage AI. You can run your own on-device models, point the app at your own server, or use a speech or language API. The app's model code goes through the one wrapper above, so that is the place to swap in another engine.
