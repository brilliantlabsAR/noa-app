# On-device AI and device keys

Short, current spec for the models Noa runs on the phone and how the app
authenticates to the on-device AI SDK. The long implementation reference is
[ON_DEVICE_MODELS.md](ON_DEVICE_MODELS.md). The Apple-hosted packs Noa uses are
listed in `lib/features/ai_models/models/ios_apple_assets.dart`.

## 1. What it does

- Runs voice models on the phone: voice activity detection (VAD), the
  "Hey Noa" wake word, end-of-turn detection, speaker check, Whisper
  speech-to-text and text-to-speech.
- Runs vision models on the phone for Halo photos: an LFM2.5-VL caption, a
  MobileCLIP scene gate and an EmbeddingGemma text embedding of the caption.
- Runs Nemotron diarization for memory notes (who spoke when).
- All models go through one Flutter plugin, `packages/qlip_sdk`
  (`QlipSdk` in `packages/qlip_sdk/lib/qlip_sdk.dart`).
- Store builds authenticate to the SDK with a per-install device key that
  our backend confirms. No SDK token ships in a release or profile build.

## 2. Models

Model ids are `ModelId` in `lib/features/ai_models/models/model_id.dart`.
Configs are `modelConfigs` in `model_configs.dart`. Repos are in
`ModelConstants` (`model_constants.dart`). Devices are in
`VasPlatformModelSettings` and `PipelineConfig`.

| Model (`ModelId`) | Job | iOS runtime | Android runtime | How it is delivered |
|---|---|---|---|---|
| Silero VAD (`vad`) | Detects speech in the mic stream | NPU (`PipelineConfig.vadDevice`) | CPU (`VasPlatformModelSettings.vadDevice`) | iOS: Hugging Face pin or Apple pack. Android: install-time Play pack |
| Wake word (`wakeWord`) | "Hey Noa" | NPU (`PipelineConfig.wwDevice`) | NPU, or CPU bundle when the SDK has no NPU bundle (`OnDeviceAiCapability.resolvedWakeWordDevice`) | iOS: HF pin or Apple pack. Android: install-time Play pack |
| Smart turn v3 (`smartTurn`) | Neural end-of-turn | CPU | CPU | iOS: HF pin or Apple pack. Android: install-time Play pack |
| ReDimNet2 speaker ID (`speakerId`) | Checks the wake-word speaker is the enrolled user | CPU | CPU | iOS: HF pin or Apple pack. Android: install-time Play pack |
| TheWhisper large-v3-turbo (`whisper`) | Speech-to-text | NPU encoder and decoder | NPU encoder and decoder | iOS: HF pin or Apple pack. Android: on-demand Play pack |
| Phonon 31M English, Pocket TTS 100M other languages (`tts`) | Text-to-speech, one voice in every language | NPU (`PipelineConfig.ttsDevice`) | NPU | Phonon: Apple pack (iOS) or on-demand Play pack (Android). Pocket TTS: Hugging Face on both, when the language is picked |
| Nemotron-3-Diarization (`nemotronDiarization`) | Speaker split for memory notes | NPU encoder, CPU frontend | NPU encoder, CPU frontend | iOS: HF pin or Apple pack. Android: on-demand Play pack |
| LFM2.5-VL-450M (`vlm`) | Photo caption | NPU (`PipelineConfig.vlmDevice`) | NPU | iOS: HF pin or Apple pack. Android: on-demand Play pack |
| MobileCLIP2-S0 image encoder (`imageEmbedding`) | Scene gate before the caption: scores each photo for a scene change | NPU | NPU (CPU bundle kept for other chips, see `android/ai_packs/README.md`) | iOS: HF pin or Apple pack. Android: on-demand Play pack |
| EmbeddingGemma 300m (`textEmbedding`) | 768-value caption embedding (`ModelConstants.gemmaEmbedDim`) | NPU | NPU | iOS: HF pin or Apple pack. Android: on-demand Play pack |

Notes:

- The TTS model follows the language picked in Settings
  (`TtsEngine.current` in `tts_engine.dart`). The voice id is `TtsEngine.voice`.
- On Android, NPU models run on the SDK's Hexagon runtime inside
  `TheStageCore.aar`. ONNX Runtime and LiteRT are app dependencies in
  `android/app/build.gradle.kts`.
- On iOS 27 and later, the VLM and EmbeddingGemma pins switch to commits
  with Core AI engines (`IosHfRevisions._coreAi`). The Whisper pin holds both
  engine kinds.
- Older builds shipped NeuTTS. On first SDK init the app removes it
  (`_removeRetiredNeuTts` in
  `lib/features/ai_models/providers/registry/model_registry_state_mixin.dart`).

### Pins

- iOS: every model is pinned to a full Hugging Face commit
  (`IosHfRevisions.forId`). TTS pins live in `TtsEngine.forLanguage`. Keep
  them equal to the AppleSDK `ModelRevisions.json` of the SDK in use.
- Before each first start in a run, `QlipSdk.startModel` removes an
  installed iOS copy whose commit differs from the pin, or that is
  incomplete (`QlipSdk._removeIfStaleRevision`, `QlipSdk.isStaleRevision`).
- Android: the app passes no revision (`VasPlatformModelSettings.hfRevision`
  returns empty). The AndroidSDK pins each model itself. Play pack bytes are
  tagged per model (`PlayAiPackSettings.releaseTagFor`).
- Android updates: a load never replaces a staged bundle. `ModelUpdateService`
  takes a reported update right before a cold start, on Wi-Fi only.

### Downloads

- iOS, Apple-hosted packs: `IosAppleAssets.locationFor` adds `apple_asset`
  to the start config only on iOS 26.x and only when the requested revision
  equals the revision the pack was built from. The SDK falls back to Hugging
  Face on its own. On iOS 27+ the app sets `QlipSdk.engineSource = 'hf'`
  (`_selectIosEngineSource`). Pocket TTS has no Apple pack.
- Android, Play AI packs: `PlayAiPackSettings.enginesPathFor` returns
  `aipack://<pack>`. Pack modules are listed in `android/settings.gradle.kts`
  (`playAiPackModules`) and `android/app/build.gradle.kts` (`assetPacks`).
  VAD, wake word, smart turn and speaker ID are install-time. The rest are
  on-demand. If Play does not deliver, the SDK fails over to
  `aipack_fallback_repo` after `PlayAiPackSettings.parkGraceMs`, and
  `ModelRegistry._startModelGuarded` retries Hugging Face once.
- Prefetch: `ModelPrefetchCoordinator` downloads to disk from splash, before
  login. Order comes from `VisionPipelineConfig.prefetchOrder` and
  `kVasVoicePrefetchModelOrder` (`lib/core/utils/vlm_pipeline_tier.dart`).
  Vision disk work waits for a quieter moment
  (`VisionDiskPrefetchScheduler`).

### Models stay resident

- After login, `VasSessionModelCoordinator` loads the session models and
  they stay loaded. The SDK is initialized once per app session
  (`ModelRegistry._ensureSdkInitialized`), because a second native
  initialize replaces the model manager and drops loaded models.
- On Android every model stays on the NPU for the whole session, with no
  racing group (`QlipLifecycleAdapter` doc comment).
- One case is not resident: a large model compiled for the first time is
  stopped before the next large compile, then started again at the end of
  the pass. TTS is always kept. See `shouldPostStepUnloadLargeModel` in
  `lib/features/ai_models/services/vas_model_load_sequence.dart`.

### Storage checks

- `StorageSpace.freeBytes` (`lib/core/utils/storage_space.dart`) reads free
  space through the native `StorageSpaceBridge` (`ios/Runner/StorageSpaceBridge.swift`,
  `android/app/src/main/kotlin/xyz/brilliant/noa/StorageSpaceBridge.kt`).
  Unknown free space never blocks a download.
- On iOS the free-space value must stay on the phone. It never goes in a
  request, crash report or release log (`StorageSpace.mayLogBytes`,
  `ModelStorageException.toString`).
- `ModelStoragePlanner` needs about twice the download size plus
  `marginBytes`. The small listening models skip the margin. Vision models
  are skipped quietly when they do not fit.
- `VoiceModelsStorageGate` runs before a voice session picks its mode. If
  Whisper and TTS are missing and do not fit, it asks the user: use cloud
  voice, or free space. It sets `VasCapability.voiceModelsNoRoom`.

## 3. Device support and fallback

There is no cloud-only voice pipeline. Every voice session is hybrid
(on-device listening, cloud speech) or full on-device (`VasCapability`
in `lib/core/utils/vas_capability.dart`).

| Check | iOS | Android |
|---|---|---|
| Listening tier: VAD, wake word, smart turn, speaker ID | Always | Always (`VasCapability.isOnDeviceListeningSupported`). VAD runs on CPU and wake word falls back to CPU |
| Speech tier: Whisper and TTS | Always | Only when the SDK probe reports an NPU bundle for Whisper and a runnable voice (`OnDeviceAiCapability._evaluateTiers`) |
| Vision tier: VLM, CLIP, Gemma | iOS 18 or later (`VlmCapability`) | Only when the probe reports an NPU bundle for LFM2.5-VL (`isVlmHardwareSupportedSync`) |

- The Android probe is `QlipSdk.checkModelAvailability` per model, plus a
  check after init that the NPU runtime libraries are installed
  (`OnDeviceAiCapability.refreshAndroidHardwareProbe`). The app does not
  read the chip name itself. The code comments name Snapdragon 8 Gen 2 and
  newer (sm8550, sm8650, sm8750, sm8850) as the supported set. Pixel 10
  (Google Tensor G5) gets its bundles from the Play packs (`tensor_g5` group
  in `android/app/device_targeting_config.xml`); Pixel 11 (Tensor G6) fetches
  its bundles from Hugging Face.
- When the speech tier is off, Android runs hybrid: local VAD and wake word,
  cloud speech-to-text and voice through LiveKit
  (`VasCapability.usesCloudAgentSpeech`).
- When the probe is offline (`network_unreachable`), listening stays on and
  speech stays off until a decisive probe.
- Cloud speech is also used when the voice models do not fit
  (`voiceModelsNoRoom`) and when the session uses the user's own realtime
  agent key (`VasCapability.realtimeAgentSession`).
- Vision is off in Phone mode (`VlmCapability.setBlockedByPhoneMode`) and
  needs a Halo (`VasCapability.isSupported`). Frame has no voice path.
- The vision tier setting is `VlmPipelineTier`. The default is
  `captionClipGemma`. `rawOnly` sends the raw image and runs no vision model.
- Debug builds only: `VasCapability.modeOverride` can force hybrid. It is
  inert outside `kDebugMode`.

## 4. Main files

| Path | Role |
|---|---|
| `packages/qlip_sdk/lib/qlip_sdk.dart` | `QlipSdk` Dart API: `initialize`, `deviceRegistration`, `startModel`, `infer`, `checkModelAvailability`, Nemotron calls |
| `packages/qlip_sdk/README.md` | Which native folders are symlinks |
| `lib/features/ai_models/providers/model_registry_notifier.dart` | `ModelRegistry`: SDK init, device keys, model start and fallback |
| `lib/features/ai_models/providers/registry/` | Registry mixins (state, start, iOS engine source) |
| `lib/features/ai_models/services/thestage_device_key_auth.dart` | `TheStageDeviceKeyAuth`: register, confirm, backoff |
| `lib/features/ai_models/models/model_id.dart`, `model_configs.dart`, `model_constants.dart` | Model list, configs, repos |
| `lib/features/ai_models/models/ios_hf_revisions.dart` | iOS Hugging Face commit pins |
| `lib/features/ai_models/models/ios_apple_assets.dart` | iOS Apple-hosted pack locations |
| `lib/features/ai_models/models/play_ai_pack_settings.dart` | Android Play pack names and tags |
| `lib/features/ai_models/models/tts_engine.dart` | Voice model per language |
| `lib/features/ai_models/models/vas_platform_model_settings.dart` | Per-platform types, devices, revisions |
| `lib/features/ai_models/services/model_prefetch_coordinator.dart` | Disk prefetch and resident session load |
| `lib/features/ai_models/services/vas_model_load_sequence.dart` | Load order and first-compile rule |
| `lib/features/ai_models/services/model_update_service.dart` | Android model updates |
| `lib/features/ai_models/services/model_storage_planner.dart`, `voice_models_storage_gate.dart` | Storage checks |
| `lib/core/utils/on_device_ai_capability.dart` | Android hardware probe |
| `lib/core/utils/vas_capability.dart`, `vlm_capability.dart`, `vlm_pipeline_tier.dart`, `image_scene_gate_capability.dart` | Capability gates and vision tier |
| `lib/core/utils/storage_space.dart` | Free space |
| `lib/services/vision_language_service.dart` | VLM captions |
| `lib/services/image_scene_gate_service.dart` | MobileCLIP gate and Gemma embedding |
| `lib/services/vlm_caption_queue.dart`, `pending_caption_embed_queue.dart` | Caption queue, captions waiting for an embedding |
| `lib/services/image_caption_publish_payload.dart` | `user_image_caption` record sent over LiveKit |
| `lib/features/speaker_id/` | Speaker enrollment and verify (`SpeakerIdService`) |
| `lib/features/speaker_segmentation/` | Session-stable speaker labels |
| `lib/services/voice/notes/` | Nemotron memory-note pipeline |
| `lib/core/constants/noa_env_constants.dart` | `theStageClientId`, debug-only token getters |
| `ios/Runner/Runner.entitlements`, `RunnerRelease.entitlements` | App Attest environment |
| `scripts/scan_build_credentials.py` | Fails a build that contains credentials |

## 5. Server / service contract

### Model download hosts

The app never names a model host directly in a request. Hosts by name:

- Hugging Face: repos `ModelConstants.*EnginesPath` under
  `ModelConstants.orgPrefix`, fetched by the SDK. The app calls the Hugging
  Face API only for size estimates (`VasModelSizeEstimator._hfApiBase`).
- Apple-hosted Background Assets: chosen by `QlipSdk.engineSource` and the
  `apple_asset` start config from `IosAppleAssets`.
- Google Play AI packs: `aipack://` paths from `PlayAiPackSettings`.

### Device-key flow

`ModelRegistry.usesDeviceKeys` is true on iOS and Android when not
`kDebugMode`, so release and profile builds use device keys.

1. `ModelRegistry._initializeSdk` calls
   `TheStageDeviceKeyAuth.initializeWithRegistration`.
2. It calls `QlipSdk.initialize(clientId: NoaEnvConstants.theStageClientId)`.
   The client id is public. It only names the app.
3. If the SDK throws `DeviceNotRegisteredException` (platform code
   `DEVICE_NOT_REGISTERED`), or iOS reports a lost App Attest key
   (`TheStageDeviceKeyAuth.isMissingDeviceKey`), the app registers a key.
4. `QlipSdk.deviceRegistration(clientId:, development:)` creates a hardware
   key and returns `DeviceRegistration` (`deviceId`, `keyId`, `platform`).
   - iOS: App Attest. The environment comes from the entitlement
     `com.apple.developer.devicecheck.appattest-environment`: `development`
     in `Runner.entitlements`, `production` in `RunnerRelease.entitlements`.
   - Android: `development` is false only when Google Play installed the app
     (`TheStageDeviceKeyAuth.usesDevelopmentKey`, installer
     `com.android.vending`, read in `_androidDevelopmentKey`). Play installs
     are signed with the Play app-signing certificate and get a production
     key. Other installs (`flutter run`, adb, a shared APK) get a
     development key. If the installer cannot be read, the SDK decides.
5. `TheStageDeviceKeyAuth.confirmWithBackend` sends `POST`
   `ApiEndpoints.theStageDeviceKeys` (`/api/thestage/device-keys/`) with
   `deviceId`, `keyId` and `platform`, through the app's API client, so JWT
   auth applies. A signed-in user is needed.
6. The backend confirms the key with TheStage using a server-only token
   (`QlipSdk.deviceRegistration` doc comment). Answers the app handles
   (`DeviceKeyConfirmResult.fromResponse`):
   - 200 `{confirmed: true}`: initialize again.
   - 400 (`invalid`, `platform_not_supported`): not retried this launch.
   - 401 / 403: retried with backoff.
   - 429 `device_limit`: retried after `retry_after`, or one hour.
   - 429 other (`rate_limited`): backoff, at least `retry_after`.
   - 502 `thestage_rejected`: not retried this launch.
   - 5xx (`thestage_unavailable`, `not_configured`) or no response: backoff.
7. The app calls `QlipSdk.initialize(clientId:)` again. If it is still
   refused, there is no second round this launch.
8. Backoff starts at 30 seconds, doubles, and stops at 10 minutes
   (`_baseBackoff`, `_maxBackoff`). The user sees a short message from
   `DeviceKeyAuthException.userMessage`.
9. A key revoked later shows up as `DeviceNotRegisteredException` on
   `startModel`. The app registers and confirms once
   (`_recoverRevokedDeviceKey`) without a new initialize, then retries the
   start.

What the SDK checks: `DeviceNotSupportedException` when the device cannot
create an attested hardware key (iOS Simulator, macOS).
`DeviceRegistrationRejectedException` when the client, app or SDK version is
not enabled, or the development key limit is reached.

### Debug-only token

- Debug builds call `QlipSdk.initialize(apiToken: ...)` instead.
- `NoaEnvConstants.theStageApiToken` reads `THESTAGE_API_TOKEN`.
  `NoaEnvConstants.theStageDevApiToken` reads `THESTAGE_DEV_API_TOKEN`, then
  falls back to `THESTAGE_API_TOKEN`. Both use `String.fromEnvironment`
  behind `kDebugMode`, so a release or profile build gets an empty string
  even if the define is passed.
- The token is never read from `.env`, because `.env` is bundled into every
  build.

## 6. Build setup

1. Clone `TheStageAI.AppleSDK` (and `TheStageAI.AndroidSDK` for Android)
   beside this repo.
2. Run `./scripts/setup_dev.sh` from the repo root. It calls
   `scripts/link_qlip_sdk_platforms.sh`, which symlinks
   `packages/qlip_sdk/ios`, `macos` and `android` to the sibling repos, then
   runs `flutter pub get` and `ios/fix_package_swift.sh`.
   - `--all` or `--android-npu` also runs `scripts/setup_qlip_android.sh`
     (links `TheStageCore.aar`).
   - `--ios-only` links iOS and macOS only.
3. After any standalone `flutter pub get`, run
   `cd ios && ./fix_package_swift.sh`.
4. Android Play pack modules must exist under `android/ai_packs/` (or
   `play.assets.dir` in `local.properties`). Gradle fails otherwise. See
   `android/ai_packs/README.md`.
5. Debug token files, gitignored by `secrets*.json` in `.gitignore`:
   - Android debug: `--dart-define-from-file=secrets.android.json` with key
     `THESTAGE_API_TOKEN`.
   - iOS debug: `--dart-define-from-file=secrets.dev.json` with key
     `THESTAGE_DEV_API_TOKEN`.
   - Release and profile builds need neither file.
6. Before a store upload, run
   `python3 -I scripts/scan_build_credentials.py path/to/build` on the
   `.ipa`, `.aab` or `.apk`. Exit 0 means no credentials were found. It
   checks the local `secrets*.json` values, token and key patterns, and
   `.env` keys against `PUBLIC_ENV_KEYS`.

## 7. How to test

Unit tests (`flutter test <path>`):

- `test/features/ai_models/thestage_device_key_auth_test.dart`
- `test/features/ai_models/ios_hf_revisions_test.dart`
- `test/features/ai_models/ios_apple_assets_test.dart`
- `test/features/ai_models/play_ai_pack_settings_test.dart`
- `test/features/ai_models/tts_engine_test.dart`
- `test/features/ai_models/start_model_stale_revision_test.dart`
- `test/features/ai_models/model_storage_planner_test.dart`
- `test/features/ai_models/vas_post_step_unload_test.dart`
- `test/features/ai_models/vas_required_session_model_ids_test.dart`
- `test/features/ai_models/model_prefetch_checkpoint_revision_test.dart`
- `test/features/ai_models/on_device_model_issue_test.dart`
- `test/services/voice/voice_model_memory_policy_test.dart`
- `test/services/vlm_caption_queue_test.dart`
- `test/services/pending_caption_embed_queue_test.dart`
- `test/services/serial_model_slot_test.dart`
- `test/services/image_caption_publish_payload_test.dart`
- `test/services/voice/notes/nemotron_note_test.dart`
- `test/features/speaker_id/`, `test/features/speaker_segmentation/`
- `test/widgets/low_storage_voice_dialog_test.dart`

Manual checklist (physical phone, release or profile build):

- [ ] Fresh install, sign in. Logs show `Device key not registered`, then
      `Device key confirm: confirmed`. On Android also
      `Device key: development` or `production`.
- [ ] Download: models download with progress, then show ready.
- [ ] Load: connect Halo. Voice models reach ready. Say "Hey Noa" and get
      an on-device reply (full tier) or a cloud reply (hybrid tier).
- [ ] Caption: take a Halo photo. A caption is made on the phone and sent
      as one `user_image_caption` record.
- [ ] Offline restart: kill the app, go offline, start again. Downloaded
      models load from disk.
- [ ] Update in place: install the new build over the old one, no
      reinstall. On iOS a model with a changed pin downloads once
      (`[MODEL_UPDATE]` log). On Android the update is taken on Wi-Fi
      before the next cold start. Other models load as before.
- [ ] Low storage: fill the phone. The low-storage dialog offers cloud
      voice.

## 8. Related docs

- [ON_DEVICE_MODELS.md](ON_DEVICE_MODELS.md): full implementation reference
- [VOICE_MODES.md](VOICE_MODES.md): voice session flow, Phone mode, why Frame has no voice path
- [CODEBASE_STRUCTURE.md](CODEBASE_STRUCTURE.md): folder rules
- [`android/ai_packs/README.md`](../android/ai_packs/README.md): Play pack modules
- [`packages/qlip_sdk/README.md`](../packages/qlip_sdk/README.md): plugin symlinks
- [`scripts/README.md`](../scripts/README.md): setup scripts
