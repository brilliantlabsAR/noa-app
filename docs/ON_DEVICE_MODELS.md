# On-Device Models — Implementation Reference

> **Scope**: Architecture, data flows, NPU contention strategy, and implementation details for every on-device AI model on **iOS + Android (Snapdragon) + Halo** (VAS path). Covers VAD, Wake Word, Whisper STT, on-device TTS (Phonon for English, Pocket TTS for other languages, on iOS and Android), LFM2-VL Vision Encoder (Pipeline B), and the scene gate and caption embedding (MobileCLIP + Embedding Gemma, iOS and Android).

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Platform Gate: VAS vs Non-VAS](#2-platform-gate-vas-vs-non-vas)
3. [Model Registry](#3-model-registry)
4. [Pipeline Config & Model Constants](#4-pipeline-config--model-constants)
5. [Voice Activity Service — VAD & Wake Word](#5-voice-activity-service--vad--wake-word)
6. [Whisper STT](#6-whisper-stt)
7. [TTS Audio Service](#7-tts-audio-service)
8. [Native TTS Audio Bridge (iOS + Android)](#8-native-tts-audio-bridge-ios--android)
9. [Silent Audio Heartbeat](#9-silent-audio-heartbeat)
10. [Agent Speaking Guard & Mic Muting](#10-agent-speaking-guard--mic-muting)
11. [Real-Time Interruption](#11-real-time-interruption)
12. [Conversation Coordinator](#12-conversation-coordinator)
13. [Vision Language Service — Pipeline B](#13-vision-language-service--pipeline-b)
14. [Scene Gate and Caption Embedding Pipeline](#14-scene-gate-and-caption-embedding-pipeline)
15. [NPU Contention Management](#15-npu-contention-management)
16. [LiveKit Controller — On-Device Integration](#16-livekit-controller--on-device-integration)
17. [Developer Tools](#17-developer-tools)
18. [AppLog Routing](#18-applog-routing)
19. [File Index](#19-file-index)
20. [Splash-time model download (VAS)](#20-splash-time-model-download-vas)
21. [Developer Setup Guide](#21-developer-setup-guide)
22. [Manual Test Checklist (Android + iOS)](#22-manual-test-checklist-android--ios)
23. [Troubleshooting](#23-troubleshooting)

---

## 1. Architecture Overview

Noa runs two entirely separate pipelines depending on platform and connected hardware:

```
┌──────────────────────────────────────────────────────────────────┐
│                     iOS + Halo  (VAS Path)                       │
│                                                                  │
│  Mic → LC3 Decode → VAD ──► Wake Word ──► Whisper STT           │
│                                               │                  │
│                                        LiveKit lk.transcription  │
│                                               │                  │
│                                      Agent (cloud LLM)           │
│                                               │                  │
│              lk.chat (final) + on-device TTS speakStream         │
│                   (Phonon English / Pocket TTS other languages)  │
│                                                                  │
│  Camera ──► JPEG ──► Pipeline A: livekit imageTopic              │
│                  └──► Pipeline B: MobileCLIP scene gate          │
│                           └──► VisionLanguageService             │
│                                    └──► Embedding Gemma embed    │
│                                         └──► user_image_caption  │
└──────────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────────┐
│     Android + Halo, speech tier on  (Full on-device VAS)         │
│                                                                  │
│  Same Dart stack as iOS — qlip_sdk → TheStage Hexagon NPU        │
│  Mic → LC3 → VAD → WW → Whisper → LiveKit → Agent → TTS          │
│  TTS playback via Android `tts_audio_bridge` (AudioTrack)        │
│  Pipeline B when the probe finds the LFM2.5-VL NPU bundle        │
└──────────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────────┐
│     Android + Halo, speech tier off  (Hybrid VAS)                │
│                                                                  │
│  Mic → LC3 → VAD (CPU) → WW (NPU or CPU bundle)                  │
│        └──► conversing: LiveKit publish user_audio               │
│                           │                                      │
│                  Cloud STT → Agent → WebRTC audio                │
│                                                                  │
│  Camera ──► JPEG ──► Pipeline A only (imageTopic)                │
└──────────────────────────────────────────────────────────────────┘
```

**Key principle**: listening-tier paths (VAD + wake word) are gated by `VasCapability.isSupported()` / `isOnDeviceListeningSupported()`. Speech-tier paths (Whisper, on-device TTS, VLM warm-cache) additionally require `VasCapability.isOnDeviceSpeechSupported()`. Hybrid Android runs local wake-word gating with cloud LiveKit STT/TTS. VLM captioning requires `VlmCapability.isSupported()` (iOS 18+, or Android when the probe finds the LFM2.5-VL NPU bundle). Android phones without the speech tier run hybrid (`VasCapability.usesCloudAgentSpeech`); there is no cloud-only listening path.

**Agent reply (full on-device VAS):** the agent streams incremental text on `lk.transcription`; Noa feeds those chunks into `TtsAudioService.speakStream()` so on-device TTS starts on the first sentences instead of waiting for the full LLM. The complete reply still arrives on `lk.chat` for backward compatibility (UI finalize + session log). See `VasTranscriptionStreamAdapter` and `livekit_transcription_handler.dart`.

### Tier summary (Android + Halo)

| Mode | Listening (VAD + WW) | Speech (Whisper + on-device TTS) | Agent audio |
|------|----------------------|----------------------------------|-------------|
| **Full** | On-device | On-device | Phonon / Pocket TTS (`text` output mode) |
| **Hybrid** | On-device (CPU WW fallback OK) | Cloud LiveKit | WebRTC / Halo PCM |

Phone mode (glassless, no Halo): same tiers apply. Hybrid phone sessions keep local wake-word gating in `capturing`, publish `user_audio` during `conversing` for cloud STT, and play agent replies via WebRTC.

**Halo ↔ Phone soft switch:** User-initiated mode changes keep the LiveKit / NOA room up and only rebind mic path (Halo LC3/BLE ↔ phone mic), speaker route, and vision (on for Halo, skipped for Phone). Models stay resident. Mode never flips automatically on BLE drop — Halo mode stays Halo (mic pauses until reconnect); Phone mic starts only when the user picks Phone.

Connect UI distinguishes **Downloading** vs **Loading** per model (e.g. Whisper Prefetch). Progress stays below 100% until the voice pipeline is actually ready so BA extract stalls cannot freeze the STT panel at a fake complete state.

There is no cloud-only tier: every voice session is **hybrid** or **full on-device**. Android pins VAD to CPU and falls back to the CPU wake-word bundle, so the listening tier runs on every supported phone; a model that cannot load surfaces as a load error. Frame has no voice path — see [VOICE_MODES.md](VOICE_MODES.md).

---

### Model Lifecycle Overview

Each model has a distinct load strategy, inference pattern, and unload policy:

| Model | Loads when | Inference | Unloads when |
|---|---|---|---|
| VAD (`silero_vad`) | BT connect (Phase 2) | Continuous, every 30 ms audio frame | BT disconnect |
| Wake word (`hey_noa`) | BT connect (Phase 2) | Continuous, every 30 ms audio frame | BT disconnect |
| Whisper (`whisper`) | BT connect (Phase 2) | `inferStream` per clip during speech, plus a final pass at end of speech | BT disconnect |
| TTS: Phonon / Pocket TTS (`tts`) | BT connect (Phase 2) | Per agent response, `inferStream` streaming | BT disconnect |
| VLM (`lfm-vl`) | Per photo frame, on demand (iOS 18+); never preloaded | `inferStream` caption per frame | Right after inference |
| MobileCLIP (`clip`) | Halo connect, when the tier needs it (`prepareForConnect`) | Image embedding per frame (scene gate) | Teardown (logout, BLE gone, Phone mode) |
| Embedding Gemma | Halo connect, when the tier needs it (default tier) | Text embedding per caption (sent with the caption) | Teardown (iOS parks it between uses) |

---

### Model Lifecycle Timeline (VAS — iOS + Halo)

```
App launch
    │
    ▼
BLE pair → LiveKit room connects
    │
    ▼  ─────────────── Phase 2 Model Loading (smallest → largest) ──────────────
    │   suspendVadInference()
    │   ├─ [LOAD] VAD model          (fastest) ─── stays loaded ──►
    │   ├─ [LOAD] Wake Word model    (fast)    ─── stays loaded ──►
    │   ├─ [LOAD] Whisper model      (medium)  ─── stays loaded ──►
    │   ├─ [LOAD] TTS model          (large)   ─── stays loaded ──►
    │   └─ [CACHE] VLM encoder   startModel → infer → stopModel  (CoreML warm-up only)
    │   resumeVadInference()
    │  ──────────────────────────────────────────────────────────────────
    │
    ▼  ─────────────── Listening loop (repeating) ───────────────────────
    │
    │   VAD infer ──► WW infer ──► [wake word detected]
    │                                       │
    │                              Whisper accumulation starts
    │                              Whisper inferStream (live partials)
    │                                       │
    │                              [speech end detected]
    │                                       │
    │                              Whisper final infer → transcription
    │                                       │
    │                              LiveKit sendChatText → Agent
    │                                       │
    │   ─────────────── Agent responds ──────────────────────────────────
    │   suspendVadInference()                │
    │   (Whisper encoder + TTS resident)     │ TTS inferStream
    │   AVAudioEngine playing ◄──────────────┘
    │   resumeVadInference()
    │   ────────────────────────────────────────────────────────────────
    │
    │   ◄──────────── next turn ────────────────────────────────────────
    │
    ▼  ─────────────── Photo capture (parallel to above) ────────────────
    │
    │   [JPEG received]
    │   ├─► Pipeline A: send via 'user_image' (conversing only on VLM path)
    │   └─► Pipeline B: VisionLanguageService.enqueue()
    │           │
    │           └─► [if VlmCapability + enabled; bounded queue (max 4,
    │                oldest pending dropped)]
    │                   [LOAD] lfm-vl → inferStream caption → [UNLOAD]
    │                   → user_image_caption (caption + embedding, Narrative)
    │                   or log locally when upload off
    │                   (NO VAD/WW suspend — voice + vision run in parallel;
    │                    the NPU scheduler time-slices both)
    │
    ▼
BT disconnect
    │   [UNLOAD] VAD, Wake Word, Whisper, TTS (all)
    └─► VisionLanguageService queue: drained / dropped
```

---

### Inference suspension windows

`VoiceActivityService._inferSuspended` is the single flag gating all VAD/WW inference:

```
TtsAudioService
      │
      │  suspendInference()
      │  ─────────────────────
      │  TTS infer (resident)
      │  inferStream (TTS)
      │  ─────────────────────
      │  resumeInference()
```

> **VLM never suspends VAD/WW.** `VisionLanguageService` runs fully parallel
> to the voice pipeline — `LiveKitController.suspendVadInference()` exists for
> synchronous voice-model NPU loads only and has no VLM caller. Overlays and
> standby also set the flag via `suspendInference()` (see `VoiceSessionBehavior`).



## 2. Platform Gate: VAS vs Non-VAS

### `lib/core/utils/vas_capability.dart`

Single source of truth for all on-device capability checks.

| API | Meaning |
|-----|---------|
| `isOnDeviceListeningSupported()` | VAD + wake word can run (hybrid or full) |
| `isOnDeviceSpeechSupported()` | Whisper + on-device TTS can run on-device |
| `isSupported(device)` | Listening tier + Halo connected (+ user toggle) |
| `isFullOnDeviceVasSupported(device)` | Listening + speech tiers |
| `isHybridVasSupported(device)` | Listening on-device, speech via cloud |

On Android, `OnDeviceAiCapability.probeAndroidHardware()` runs at startup (through `startupProbe()`) and again after SDK init (`refreshAndroidHardwareProbe()`). The probe decides only the speech and vision tiers. `isOnDeviceListeningSupported()` returns `isPlatformSupported()`, so every Android phone runs the listening tier; a listening model that cannot load shows as a load error. A phone without the speech tier runs hybrid: local VAD and wake word, cloud speech (`VasCapability.usesCloudAgentSpeech`).

**Listening-tier** code (VAD, wake word, wake-word gating UI):

```dart
if (VasCapability.isSupported(device)) {
  // local listening pipeline
}
```

**Speech-tier** code (Whisper STT, on-device TTS, on-device VLM warm-cache):

```dart
if (VasCapability.isOnDeviceSpeechSupported()) {
  // on-device speech models
}
```

### `VoiceSessionMode` — session-resolved pipeline routing

`lib/services/voice/voice_session_mode.dart` collapses the capability tiers
into one enum, resolved **once per session** at LiveKit join / BLE re-bind and
stored on `LiveKitState.voiceSessionMode` (read via `voiceSessionModeProvider`):

| Mode | Listening (VAD+WW) | Speech (STT/TTS) | Required models |
|------|--------------------|------------------|-----------------|
| `hybridListening` | on-device | cloud agent | `kVasListeningGateModelIds` |
| `fullOnDevice` | on-device | Whisper + on-device TTS (Phonon / Pocket TTS) | `kVasPhase2GateModelIds` |

`VoiceModelMemoryPolicy.requiredSessionModelIds(mode)` maps each mode onto
`vasRequiredSessionModelIds` — behaviors never hand-roll model lists.
Overlay enter/exit is delegated per mode via `VoiceSessionBehavior`
(`lib/services/voice/session/`): both modes resume to **capturing** + wake
word on both platforms.

**First-time setup** (clone SDK repos, Android SDK setup, debug token file): see [§21 Developer Setup Guide](#21-developer-setup-guide).

### Free storage before model downloads

`lib/features/ai_models/services/model_storage_planner.dart` — every
on-device model download is checked first (`ModelDownloadRoom.ensure`),
from `ModelRegistry._loadModel` and from the scene gate's direct CLIP /
EmbeddingGemma starts. A model already on the phone is never checked.

- **Free space** — `lib/core/utils/storage_space.dart` over a native channel
  (`StorageSpaceBridge.kt` / `.swift`, no permission):
  - Android: `StorageManager.getAllocatableBytes` (counts cache the system
    can clear), falling back to `StatFs`.
  - iOS: `volumeAvailableCapacityForImportantUsage`; photo models use
    `…ForOpportunisticUsage` (optional downloads).
  - Unknown free space (`null`) **never blocks** a download.
- **Needed** = download size × 2 (Android unpacks the Play pack, iOS compiles
  the model) + 500 MB for the phone. Sizes are what one phone downloads:

  | Model | Android (MB) | iOS (MB) |
  |-------|--------------|----------|
  | VAD / wake word / speaker ID / Smart Turn | 1 / 5 / 5 / 8 | 1 / 4 / 4 / 9 |
  | Diarization | 64 | 54 |
  | Whisper | 565 | 282 |
  | TTS: Phonon (English) / other languages | 63 / 339 | 84 / 252 |
  | VLM / CLIP / EmbeddingGemma | 442 / 14 / 257 | 359 / 11 / 178 |

  Android: since SDK 0.6.0 most Play AI packs hold one NPU (`hexrt`) bundle
  for every supported Snapdragon. Wake word and MobileCLIP keep chip groups
  (`#group_sm8550` … `#group_sm8850` = NPU, `#group_other` = CPU), so a phone
  downloads only its own. An S26 Ultra held 1.43 GB with every model
  installed (measured before SDK 0.6.0). iOS: Apple-hosted pack zip sizes;
  the installed size after compile is not measured yet.
- **Needed** = download × 2 + 500 MB margin. The tiny listening models (VAD,
  wake word, Smart Turn, speaker ID) skip the margin: every voice mode needs
  them, cloud voice included. A model whose files are already on the phone
  (its own name + pin, `ModelPrefetchCheckpoint.isModelOnPhone`) is never
  checked, so a language or vision change never refuses Whisper.
- **Not enough room for Whisper + TTS** (`VoiceModelsStorageGate`, run before
  the session mode is resolved, on every pre-login download pass):
  `VasCapability.setVoiceModelsNoRoom(true)` and nothing tries to download
  them. A session starting with Noa on screen **asks first** and waits
  (`lib/features/ai_models/widgets/low_storage_voice_dialog.dart`, once per app run): **Use cloud
  voice** starts it in cloud voice (hybrid); Android **Free up space** opens
  the storage screen and checks again on return (room now → on-device,
  otherwise asks again). A session started in the background goes cloud
  quietly. The decision is fixed for the session (only a session start
  decides; audio routing reads it live), and a download already let through
  is not counted again while it fills the disk.
- **Any other refused download** throws `ModelStorageException`; the model
  shows a `storage` issue (`on_device_model_issue.dart`) in the Settings
  banner / checklist: "needs about X free, you have Y". Android adds **Free up
  space** (`ACTION_MANAGE_STORAGE` with the bytes needed); iOS says Settings →
  General → iPhone Storage (no public link). Running out partway (`ENOSPC`,
  iOS out-of-space, Play `INSUFFICIENT_STORAGE`) is the same issue kind.
- **Back in the app**: `ModelPrefetchCoordinator` runs one Reload when a
  model refused for space now fits (never per model, never switching voice
  under a running session).
- **Banner advice** (`onDeviceModelIssuesAdvice`): storage-only issues get no
  extra line (rows say how much and where); otherwise the line follows what
  failed (Wi‑Fi for downloads, Play for packs, keep Noa open for timeouts)
  and the mode (Phone: reopen Noa; Halo: reconnect Halo). Models the voice
  tier does not use (Whisper in cloud voice) are not issues.
- **Native reads** run off the main thread (Android `getAllocatableBytes` can
  take seconds).
- **Logs**: `[STORAGE] <model> need=… free=… → ok / refused`.
- **iOS rule (E174.1, disk space)**: the values may only be used on the
  phone. They are shown on screen, never in a request or crash report;
  `ModelStorageException.toString()` carries no numbers, and iOS release
  logs omit them (`StorageSpace.mayLogBytes`).

### Low Power Mode / Battery Saver

`lib/services/voice/low_power_voice_hint.dart` — power saving slows Whisper,
on-device TTS and model loading. Native `PowerSaveMonitor` (iOS
`isLowPowerModeEnabled` + power-state notification; Android
`isPowerSaveMode` + `ACTION_POWER_SAVE_MODE_CHANGED`, no permission) feeds
`lib/core/utils/power_save_state.dart`.

- Only full on-device voice (hybrid / realtime speak through the cloud).
- Asks as a dialog (`lib/widgets/low_power_voice_dialog.dart` on the shared
  `NoaPromptCard`): **Keep going** / **Turn off**. Android opens Battery Saver
  settings; iOS says where the switch is.
- **A voice session starting on screen waits for the answer**
  (`LowPowerVoiceHold`, Phone and Halo): Keep going (or a tap outside) starts
  it; Turn off starts it when Noa is back on screen or power saving went off,
  at most 1 minute later. Closed by navigation = no choice, nothing saved.
  Halo `initialize` skips a second call while waiting.
- Power saving turned on mid-session asks without pausing anything; waits
  for setup, the tour, other overlays, background and any conversation in
  progress. Once per stretch of power saving; Keep going stays quiet 12 h
  (`StorageKeys.lowPowerVoiceKeepGoingAtMs`).
- Every conversation start logs `[POWER] conversation start lowPower=… mode=…`.

### Android hardware probe

At app startup (`main.dart`), `OnDeviceAiCapability.probeAndroidHardware()` calls `QlipSdk.checkModelAvailability()` for each VAS gate model (no token, no download — HEAD-only HF probe). Results are cached and re-probed after `QlipSdk.initialize()` together with an NPU runtime check.

| Model | HF repo | Branch | Load device | Listening tier | Speech tier |
|-------|---------|--------|-------------|----------------|-------------|
| VAD | `TheStageAI/silero-vad` | `main` | `cpu` | `availability != none` | — |
| Wake word | `TheStageAI/wake-word` | `main` (Android) / `v2` (iOS) | `npu` or `cpu` (hybrid) | `npu`, `cpu`, or `local` | — |
| Smart turn | `TheStageAI/smart-turn-v3` | `main` | **`cpu`** (hybrid + full) | soft-fail; VAD silence fallback | — |
| Whisper | `TheStageAI/thewhisper-large-v3-turbo` | `android` | encoder `npu`, decoder `gpu` | — | `npu` (or `local`) |
| Phonon (voice) | `TheStageAI/phonon-31m-en` | none (SDK pin) | `npu` | — | runnable (`npu`, `cpu`, `local`); stands for every language, since Pocket TTS ships the same SoC set |
| LFM2.5-VL | `TheStageAI/LFM2.5-VL-450M` | none (SDK pin) | `npu` | — | vision tier only: `npu` or `local` |

| Additional check (post-init) | Required for VAS |
|------------------------------|------------------|
| `QlipSdk.getDiagnostics()['native_libs']` has `libhexrt.so` + `libqlip_hexrt.so` | Yes when NPU bundles are available (NPU runtime in `TheStageCore.aar`) |
| Halo connected + user toggle ON | Yes (`VasCapability.isSupported(device)`) |
| Network at probe time | Shows error toast ([`OnDeviceAiCapability.networkRequiredForProbeMessage`](../lib/core/utils/on_device_ai_capability.dart)); does **not** mark hardware unsupported — probe re-runs when connectivity returns |

**Reason codes** from `checkModelAvailability`: `npu_bundle`, `cpu_bundle`, `local_bundle`, `local_missing`, `not_published`, `network_unreachable`.

Probe runs at startup and again after `QlipSdk.initialize()` so the NPU runtime libs in the native lib directory are verified.

**AndroidManifest + Gradle (required for the NPU runtime):** `android:extractNativeLibs="true"` on `<application>`, optional `<uses-native-library android:name="libcdsprpc.so" />`, and `useLegacyPackaging = true` in `android/app/build.gradle.kts`. The NPU runtime must load from the extracted native library directory.

**Play 16 KB:** Gradle bumps `p_align` of any `*skel*.so` (Hexagon skels ship 4 KB aligned; header-only bump is safe).

Developer Tools → **AI / DEVICE CONFIG** shows per-model availability and an `NPU runtime: ready` / `missing` line on Android.

### Android NPU layout (TheStage SDK)

Every model stays loaded for the whole session: Whisper, the voice model (Phonon / Pocket TTS), Nemotron, VLM, CLIP and EmbeddingGemma, next to the listening models (`QlipLifecycleAdapter` doc comment, `VoiceModelMemoryPolicy`). There is no racing group and no Whisper / TTS swap: swapping them every turn cost about 0.8 to 1.3 s when the user spoke right after a reply. Android never unloads a model to make room for another.

- `QlipLifecycleAdapter.configureAfterInitialize()` only turns the SDK thermal throttle off (`ThermalPolicy.off`).
- Before STT, `QlipLifecycleAdapter.prepareWhisperForInference()` calls `QlipSdk.prepareModel('whisper')`, a no-op once Whisper is resident. If that fails because Whisper was stopped, the registry does a full `startModel` (`_restoreWhisperAfterFullStop` in `model_registry_whisper_mixin.dart`).
- iOS does not use `prepareModel`; it loads and unloads model components.

---

## 3. Model Registry

### `lib/features/ai_models/providers/model_registry_notifier.dart`

A `keepAlive` Riverpod notifier tracking load state for every QlipSDK model slot.

#### Why it exists

QlipSDK loads models into native CoreML slots. Calling `loadModel` on an already-loaded slot, or `unloadModelComponents` on an unloaded slot, causes a **fatal crash** in the native Swift layer. The registry acts as a software lock — guaranteeing each model is only loaded/unloaded once.

#### Key types

| Type | Purpose |
|------|---------|
| `ModelId` | `vad`, `wakeWord`, `smartTurn`, `tts`, `whisper`, `speakerId`, `nemotronDiarization`, `vlm`, `imageEmbedding`, `textEmbedding` |
| `ModelStatus` | `isLoading`, `isReady`, `progress` per model |
| `ModelConfig` | Static config: `modelName`, `modelType`, `enginesPath` |

#### Key functions

**`ensureReady(ModelId id)`**
Loads the model only if not already loaded. Idempotent — safe to call from concurrent providers. Emits progress 0.0–1.0 for the UI loading bar.

**`loadWhisperComponents()` / `ensureWhisperReadyForInference()`**
The Whisper encoder stays resident for the voice session. `unloadWhisperComponents()` is a no-op on Android (every model resident) and on iOS when vision is off; on iOS with vision on it unloads the encoder around a VLM caption, never while STT is active (`model_registry_whisper_mixin.dart`). The voice model (Phonon / Pocket TTS) has no separate codec component and stays resident.

> **`vlm` is NOT preloaded.** It is loaded on-demand per frame inside `VisionLanguageService` and unloaded immediately after captioning.

---

## 4. Pipeline Config & Model Constants

### `lib/features/ai_models/models/model_constants.dart`

Single source of truth for all model name strings and engine paths.

| Constant | Value |
|----------|-------|
| `vadModelName` | `'silero_vad'` |
| `wakeWordModelName` | `'wake_word'` |
| `whisperModelName` | `'whisper'` |
| `vlmModelName` | `'vlm'` |
| `vlmModelType` | `'lfm-vl'` |
| `vlmEnginesPath` | `'<org>/LFM2.5-VL-450M'` |

### `lib/features/ai_models/models/pipeline_config.dart`

| Constant | Purpose |
|----------|---------|
| `whisperLanguage` | Language hint for Whisper inference |
| `whisperMaxTokens` | Caps decoder iterations |
| `vlmDefaultCaptionPrompt` | Evidence-grounded caption prompt for `inferStream` |
| `wwProbThresholdMinHalo` / `MinPhone` | Dynamic WW floor: `0.5` (Halo BLE) / `0.7` (phone glassless) |
| `wwProbThresholdMax` | Dynamic WW ceiling: `0.8` (iOS HF `v2` bundle) |
| `vlmSceneGateEnabled` | MobileCLIP scene gate default (`true`). The live value is `UserPrefs.vlmSceneGateEnabled`, which follows `VlmPipelineTier` |
| `vlmSceneChangeThreshold` | Cosine similarity below this triggers VLM (`0.85`) |
| `vlmCaptionEmbeddingEnabled` | Embedding Gemma caption embed default (`true`). The live value follows `VlmPipelineTier` |
| `vlmEmbeddingUploadEnabled` | Embedding upload default (`false`), but `UserPrefs.vlmEmbeddingUploadEnabled` is `true` whenever the tier is `captionClipGemma` (the default tier) |

Interruption thresholds are defined as constants directly in `VoiceActivityService` (mirroring the SDK `Config` class):

| Constant | Value | SDK equivalent |
|----------|-------|----------------|
| `_interruptVadThreshold` | `0.7` | `Config.interruptionVadThreshold` |
| `_interruptOnsetFrames` | `15` (500 ms) | `Config.interruptionMinSpeechMs = 500` |
| `_interruptSilenceResetFrames` | `3` (96 ms) | `Config.interruptionMinSilenceMs = 96` |

---

## 5. Voice Activity Service — VAD & Wake Word

### `lib/services/voice_activity_service.dart`

State machine orchestrating the VAD → Wake Word → conversing → postResponse lifecycle on iOS.

#### State machine

```
inactive → loading → ready
ready → listening (wake_word mode)
    → conversing (speech detected)
        → postResponse (agent finished speaking)
            → listening (next turn)

Re-entry during agentSpeaking (real-time interruption):
    agentSpeaking → strict barge-in VAD → wake word (Hey Noa) → stop TTS → userSpeaking → STT
    (STT samples are NOT fed during agentSpeaking until barge-in WW confirms)

postResponse (after TTS completes):
    postResponse → VAD → STT directly (no wake word)
    silence timeout → listening (capturing idle)
```

#### Wake-word policy

| Situation | Wake word required? | Path |
|-----------|---------------------|------|
| **Idle / capturing** (`listening`) | Yes | VAD onset → WW → conversing → STT |
| **During TTS** (`agentSpeaking`) | Yes (barge-in) | Strict VAD → WW gate → interrupt TTS → STT |
| **After TTS** (`postResponse`) | **No** | VAD → STT directly; silence → `timedOut` → capturing |
| **Button / typed chat** | No | Explicit user action bypasses WW |

`_shouldFeedSttSamples()` returns `false` during `agentSpeaking` — only
`_confirmRealtimeInterruption()` after barge-in WW may arm STT. Post-response
STT is blocked while `_postResponseDeafFrames > 0`, `_inferSuspendedForTts`, or
`agentSpeakingProvider` is still true (Halo PCM drain). Halo BLE routes use
scaled post-TTS deaf windows (1.2–4.5 s) to suppress speaker-tail echo.

#### Key functions

**`preloadModels()`**
Calls `ModelRegistry.ensureAllReady([ModelId.vad, ModelId.wakeWord])`. Idempotent.

**`suspendInference()`**
Software gate — sets `_inferSuspended = true`. Called by `TtsAudioService` before TTS synthesis and by overlay enter (`VoiceSessionBehavior.onOverlayEnter`). **Never called for VLM captioning** — vision runs in parallel with voice.

**`resumeInference()`**
Clears `_vadBuffer`, `_wwBuffer`, `_recentAudio`, and `_speechFrameCount` before unsetting the flag. The buffer clear prevents stale audio from polluting inference after the suspend window.

**`_runVadAndTurnTracking()`**
Core inference loop. During `agentSpeaking`, uses a **higher VAD threshold (0.7)** and dedicated counter to detect real-time interruptions without interfering with wake-word frame counters.

**`_recentAudio` rolling buffer** (500 ms @ 16 kHz = 8000 samples)
Prevents the first syllable of a follow-up utterance from being lost. Injected into the Whisper accumulation window at speech onset. Also used as the interruption audio pre-fill source. Expanded from 200ms to 500ms to guarantee enough history for the 300ms WW post-fill and 150ms interruption pre-fill.

#### VAD Pipeline Tuning Constants

All live in `VoiceActivityService` as `static const` fields — change here, not in call sites.

| Constant | Value | Purpose |
|----------|-------|---------|
| `_vadChunkSamples` | `512` (~32ms) | VAD inference window per frame |
| `_wwChunkSamples` | `1280` (~80ms) | Wake-word inference window per frame |
| `_wwBlankSamples` | `800` (50ms) | Samples discarded after WW fires — trims 'Hey Noa' tail from Whisper input |
| `_wwPostFillSamples` | `4800` (300ms) | Samples pre-filled from `_recentAudio` into STT when WW fires — catches first words |
| `_vadIdleResetInterval` | `500` frames (~16s) | Silero hidden-state reset interval during idle — prevents RNN drift |
| `_vadNeedsReset` | `true` (init) | Sends `reset_state=true` on first QlipSdk.infer call — clean Silero RNN state |
| `_agentFinishDeafFrames` | `10` (320ms) | Ignore mic after agent stops (mic restart echo suppression) |
| `_recentAudioMax` | `8000` (500ms) | Ring buffer size — must be ≥ `_wwPostFillSamples` (4800) |
| `_interruptVadThreshold` | `0.7` | Interruption VAD threshold (higher than normal 0.5) |
| `_interruptOnsetFrames` | `15` (500ms) | Frames before interruption confirmed |
| `_interruptSilenceResetFrames` | `3` (96ms) | Consecutive silence frames before interrupt counter resets |

---

## 6. Whisper STT

### `lib/services/stt_audio_service.dart`

On-device STT using Whisper via QlipSDK. VAS-only.

#### Streaming transcription (iOS + Android)

Whisper transcribes the turn while it is spoken. `StreamingWhisperTranscriber` opens one `QlipSdk.inferStream` per clip and pushes only new audio with `appendInferStream`; the SDK segments on its own VAD, transcribes every closed segment once (`committed`) and the open tail on a cadence (`partial`). `finishInferStream` flushes the tail and the `final` chunk carries the whole turn, so end-of-turn cost does not grow with the clip.

- Same interface on AppleSDK (eaaa928) and AndroidSDK (059e078, `whisper_streaming.md`).
- The payload always carries `vad_model_name` (`ModelConstants.vadModelName`). Android borrows that running Silero model and **refuses the stream without it**; Apple ships the VAD inside the Whisper bundle and ignores the key.
- Fallback: if the SDK refuses or breaks a stream, the capture buffer still holds the clip and `finishTranscribeAndSend()` runs one whole-clip `QlipSdk.infer`. Log: `[STT] Whisper stream unavailable (...) — whole-clip pass on finish`.
- Hybrid has no local Whisper, so it never streams.

#### Key functions

**`startAccumulationWithPrefill()`** — opens the clip and the Whisper stream  
**`addSamples(List<double>)`** — appends frames during `conversing` state and feeds the stream  
**`snapshotForEot()`** — pushes the pause audio so the SDK closes the segment before COMMIT  
**`finishTranscribeAndSend()`** — stream final text (or whole-clip pass), calls `LiveKitController.sendChatText(text, isVoice: true)`  
**`_typedAudioPayload(audio)`** — converts `List<double>` (64-bit) to `Float32List` typed tensor

---

## 7. TTS Audio Service

Noa speaks on the phone with **Phonon** (English, `TheStageAI/phonon-31m-en`, model name `tts_phonon_en`) and **Pocket TTS 100M** (one model per language, `TheStageAI/pocket-tts-100m-<code>`, model name `tts_pocket_<code>`) for French, German, Italian, Spanish, Portuguese, Dutch, Japanese, Chinese, Korean, Hindi, Polish, Turkish, Greek and Russian, on iOS and Android. Urdu is not offered. Both are flow-matching models: no separate codec component, and voices are presets inside the model. Noa uses one voice, **`azelma`** (`TtsEngine.voice`), in every language. The model follows the language picked in Settings (`TtsEngine.current`). The table and iOS pins live in `lib/features/ai_models/models/tts_engine.dart` (`TtsEngine.forLanguage`); Android passes no revision and uses the AndroidSDK pin. Phonon ships in the Apple asset pack `phonon` on iOS (`ios_apple_assets.dart`) and in a Play AI pack on Android; Pocket TTS models download from Hugging Face when a language is picked.

Older builds shipped NeuTTS. On SDK init the app deletes it (`_removeRetiredNeuTts` in `lib/features/ai_models/providers/registry/model_registry_state_mixin.dart`; log `[MODEL_UPDATE] … removed retired NeuTTS`).

### `lib/services/tts_audio_service.dart`

Streams on-device TTS chunks to the **native audio bridge** (`tts_audio_bridge`). VAS-only. iOS uses `AVAudioEngine`; Android uses `AudioTrack` via `TtsAudioBridge.kt`.

**Sample rate:** TTS output is **16 kHz** end-to-end (`AecConstants.ttsNativeSampleRate`, `output_sample_rate` in `VasPlatformModelSettings.ttsInferInputJson`, native bridges, and AEC render path). This matches Halo mic/LC3 capture (16 kHz) and avoids app-layer resampling.

#### Why native bridge, not flutter_pcm_sound

TTS generation is bursty (measured with NeuTTS, the earlier voice): the first sentence arrives faster than real-time, then a 1–2 s gap while computing the next. `AVAudioPlayerNode.scheduleBuffer()` provides hardware-level gapless queueing — each buffer is seamlessly stitched in the audio DAC regardless of Dart timing. No Flutter plugin exposes this API.

#### NPU coordination

```
speak() called
   └─► ensureReady(ModelId.tts)         ← only if the voice model is not ready
   └─► suspendInference(isTts: true)    ← gate VAD/WW
   └─► QlipSdk.inferStream(...)         ← synthesis loop (voice model stays resident)
   └─► resumeInference(afterTts: true)  ← reopen VAD/WW when playback is done
```

**Cancellation**: the synthesis loop breaks on `isCancelled` or a `was_cancelled` chunk, and `TtsSpeechHandle` cancels the native stream with `QlipSdk.cancelInferStream(streamId:)`.

#### Key functions

**`speak(String text) → TtsSpeechHandle`** — top-level entry  
**`_runPlayback(text, handle)`** — synthesis loop: `startStream` → `inferStream` chunks → `appendChunk` → `stopStream`  
**`stopSpeaking()`** — cancels handle, sends `stopStream` to native, resets `AgentSpeaking`  
**`TtsSpeechHandle`** — single-use cancellation token with `QlipSdk.cancelInferStream(streamId:)`

#### Voices (platform defaults)

| Platform | Default `voice_id` | Notes |
|----------|-------------------|--------|
| **iOS** and **Android** | `azelma` | Phonon (English) / Pocket TTS (14 languages), same preset in every language — see `TtsEngine` |

Configured in `VasPlatformModelSettings.ttsDefaultVoice` / `ttsStartConfig` (`{'voice_id': …}`); the start config carries nothing else.

---

## 8. Native TTS Audio Bridge (iOS + Android)

Both platforms expose the same Flutter channel name: **`tts_audio_bridge`**.

### iOS — `ios/Runner/AppDelegate.swift` — `setupTTSBridge()`

`FlutterMethodChannel` giving Dart direct access to `AVAudioEngine`.

| Method | Dart call | Native action |
|--------|-----------|---------------|
| `startStream` | `invokeMethod('startStream', sampleRate)` | Creates `AVAudioEngine` + `AVAudioPlayerNode`, starts engine |
| `appendChunk` | `invokeMethod('appendChunk', audio)` | `Float64 → Float32`, `scheduleBuffer` |
| `stopStream` | `invokeMethod('stopStream')` | `player.stop()` + `reset()` — keeps engine warm |
| `waitForPlaybackComplete` | `invokeMethod('waitForPlaybackComplete')` | Blocks until scheduled buffers drain |
| `teardownAudio` | `invokeMethod('teardownAudio')` | Tear down engines after BLE disconnect |

### Android — `android/.../TtsAudioBridge.kt`

Same protocol; PCM is written to `AudioTrack` on a dedicated audio thread.

| Method | Notes |
|--------|--------|
| `startStream` | Opens streaming `AudioTrack` (voice-comm on speaker, `USAGE_MEDIA` on earphones) |
| `appendChunk` | Float64 samples → 16-bit PCM |
| `stopStream` | Pause, flush, release track |
| `waitForPlaybackComplete` | Polls `playbackHeadPosition` until drain |
| `teardownAudio` | Same as stop — used after BLE disconnect |

---

## 9. Silent Audio Heartbeat

### `ios/Runner/AppDelegate.swift` — `startSilentAudioHeartbeat()`

Plays a continuous loop of all-zero PCM samples to keep `AVAudioSession` alive. Prevents iOS from suspending the process (and tearing down LiveKit / BLE / model state) between conversations.

- Standalone `AVAudioEngine` + `AVAudioPlayerNode` (separate from TTS engine)
- 0.1 s `AVAudioPCMBuffer` of zeros at 44100 Hz mono
- Completion handler reschedules itself infinitely
- CPU cost: negligible (OS optimises silent buffers)

---

## 10. Agent Speaking Guard & Mic Muting

### `lib/providers/agent_speaking_provider.dart`

Tracks whether the agent is speaking — used by `MicMutingService` to decide if the mic should be gated.

| Method | Used by | Behaviour |
|--------|---------|-----------|
| `setLocalTtsState(bool)` | `TtsAudioService` | Exclusive lock — blocks all cloud-path `setState()` calls while `true` |
| `setState(bool)` | LiveKit cloud path (Android) | Blocked if `_isLocalTtsMode` is set |
| `onPcmReceived({Duration?})` | Android WebRTC path | Extends leaky bucket timer |
| `reset()` | Disconnect / cancellation | Clears all state including `_isLocalTtsMode` |

### `lib/services/mic_muting_service.dart`

Reacts to `agentSpeakingProvider` changes to open or close the mic gate.

**Key behaviours:**

- `_maybeGate()` is called on every `agentSpeaking` state change
- Gate is **skipped** (mic stays open) when `realtimeInterruptionEnabled && VasCapability.isSupported()`
- `realtimeInterruptionEnabled` is loaded from `UserPrefs` on `build()` — **persists across app restarts**
- Default value: **`true`** on first launch (VAS devices interrupt by default)
- Non-VAS devices: `VasCapability.isSupported()` = false → gate always closes regardless of toggle

```dart
void _maybeGate() {
  if (realtimeInterruptionEnabled && VasCapability.isSupported()) {
    return; // skip gate — VAD handles interruption
  }
  // gate mic → mute during agent speech
}
```

---

## 11. Real-Time Interruption

Allows the user to speak and cut off the agent mid-sentence. Mirrors the `InterruptionController` design from `TheStageAI.AppleSDK/examples/voice_assistant`.

### Activation conditions

Both must be true simultaneously:
1. `VasCapability.isSupported()` — iOS + VAS-capable device (Halo)
2. `MicMutingService.realtimeInterruptionEnabled` — persisted `UserPrefs` toggle (default: **ON**)

### Flow

```
agentSpeaking phase active
    │
    ▼  VAD infer — using higher threshold (0.7 vs 0.5 normal)
    │
    │  Frame 1 (prob ≥ 0.7):  speech onset
    │      → STT.startAccumulation()
    │      → STT.addSamples(last 150ms of _recentAudio)  ← pre-fill
    │
    │  Frames 2–14: accumulate speech into STT
    │      Each silence frame increments silence counter
    │      3 consecutive silence frames → FULL RESET
    │          → STT.cancel()  (false alarm, discard pre-fill)
    │
    │  Frame 15 (500ms sustained speech):
    │      → TTS.stopSpeaking()            (cancel stream + native engine)
    │      → STT.addSamples(_recentAudio)  (backfill full 500ms)
    │      → coordinator.notifyUserSpeechDetected()
    │          agentSpeaking → userSpeaking
    │
    ▼  Normal silence tracking resumes → finishTranscribeAndSend()
       LiveKit STT → agent gets new message
```

### Thresholds (matching SDK reference)

| Parameter | Value | Rationale |
|-----------|-------|----------|
| `_interruptVadThreshold` | **0.7** | Higher than normal (0.5) — rejects TTS bleed-through |
| `_interruptOnsetFrames` | **15** (500ms) | SDK `interruptionMinSpeechMs = 500` |
| `_interruptSilenceResetFrames` | **3** (96ms) | SDK `interruptionMinSilenceMs = 96` |
| STT pre-fill | **2400 samples** (150ms) | SDK `_interruptionPreFill = 2400` |

### `ConversationCoordinator` change

`notifyUserSpeechDetected()` now accepts **`agentSpeaking`** as a valid source state (previously only `postResponse` / `awaitingUserSpeech`). When fired from `agentSpeaking`, all timers are cancelled and state transitions to `userSpeaking`.

> **Safety**: The VAD phase gate is the primary guard — `agentSpeaking` is only passed through when `isInterruptMode` (both capability + toggle) is true. The coordinator guard is defence-in-depth only. No other code path calls `notifyUserSpeechDetected()` during `agentSpeaking`.

---

## 12. Conversation Coordinator

### `lib/services/conversation_coordinator.dart`

Owns all timers and exposes the authoritative `ConversationPhase` state machine:

```
idle
  → notifyConversationEntered()       → awaitingUserSpeech  [10 s guard]
awaitingUserSpeech
  → agent starts speaking              → agentSpeaking
  → notifyUserSpeechDetected()         → userSpeaking
  → 10 s timeout                       → timedOut
agentSpeaking
  → agent stops speaking               → postResponse       [15 s timer]
  → notifyUserSpeechDetected()         → userSpeaking       ← NEW (real-time interruption)
postResponse
  → notifyUserSpeechDetected()         → userSpeaking       [30 s fallback]
  → 15 s silence                       → timedOut
userSpeaking
  → agent starts speaking              → agentSpeaking
  → 30 s no-TTS fallback               → postResponse       [15 s timer]
timedOut
  → reset()                            → idle
```

Nothing outside `ConversationCoordinator` manages conversation timers.

---

## 13. Vision Language Service — Pipeline B

### `lib/services/vision_language_service.dart`

On-device LFM2.5-VL (`lfm-vl`) captioning. iOS 18+, or Android when the probe finds the LFM2.5-VL NPU bundle (`VlmCapability`). The default tier is `captionClipGemma` (`UserPrefs.vlmPipelineTier`).

#### Flow

**Tier `rawOnly`:** raw JPEG → `user_image` during conversing only.
No deferred buffer, no caption queue, no `user_image_caption` / embedding publish.

**Caption tiers (`captionClip`, `captionClipGemma`):**

```
Photo captured
        │
        ├─ VlmCapability? No → Pipeline A only: raw JPEG → user_image (conversing)
        │
        └─ VlmCapability? Yes + captionEnabled:
              CLIP on every shot (no Whisper teardown)
                    ├─ scene unchanged → skip (nothing queued)
                    └─ scene changed:
                          ├─ conversation open (incl. postResponse)
                          │     → raw JPEG → user_image (conversing)
                          │     → bufferFrame() (max 10 / 6 MB)
                          └─ capturing idle (Say Hey Noa) **or capturing +
                             device standby** (VAS paused, NPU free)
                                → enqueue() caption immediately

              Flush captions + Gemma only at capturing idle **or capturing
              standby** (queued JPEGs from interval / wake→capture→standby):
                    UserPrefs().vlmEncodingEnabled? No → drop
                    Queue depth ≥ vlmMaxQueueDepth (4)? drop oldest pending
                    Serial queue (voice pipeline keeps running — no suspend):
                          ensureVlmReadyForInference() via ModelRegistry
                          QlipSdk.inferStream(image + prompt)
                          captionClip → user_image_caption (caption only)
                          captionClipGemma → user_image_caption (caption + embedding)
```

### Post-step compile unload (OOM-safe)

On session/connect load (`VasModelLoadSequence`), each large model
(`kVasFirstRunUnloadAfterCompileIds`: Whisper, TTS, VLM, CLIP, Gemma) is
unloaded after **its own** load step before the next large step **only when
that model was not disk-cached at pass start** (`shouldPostStepUnloadLargeModel`).
A cold TTS must not unload a warm Whisper (matches Stage: keep STT resident).
TTS is never unloaded this way: after a cold compile it stays resident on
session and connect, so the voice gate does not re-pay `startModel`. Warm
opens for a model stay resident so kill/reopen does not pay `startModel`
twice for that model. VAD / wake word / smart turn / speaker-id stay resident
(`kVasFirstRunKeepResidentIds`). VLM / CLIP / Gemma still load-then-invalidate to free NPU for voice.
At the end of a pass, session-required large models are reloaded only if not
already ready. Logs: `Post-step unload … (OOM-safe cold compile; disk kept)`,
`Skip post-step unload … — warm disk cache`, or
`Keep TTS resident after cold compile (skip unload)`. When the voice model is
not yet on disk, it compiles serially with no overlap (`serializeLargeFirstRun`).

Apple Hosted Background Assets: large packs use **onDemand** (not Prefetch);
Essential (at install): VAD, wake word, speaker id, Smart Turn, Whisper and Phonon; the pack list is `lib/features/ai_models/models/ios_apple_assets.dart`.

Speaker enrollment: after LiveKit VAS load for `fullOnDevice`, enrollment is
mandatory before capture / connected. Start shows elapsed-time % immediately.

**Warm-cache + on-demand lifecycle:** After Halo connect (background, non-blocking),
`VasModelLoadSequence.kickOffVlmNpuWarmCache()` runs `ensureReady(vlm)` then
`stopAndResetModel(vlm)` — Stage `vlm_voice_assistant` boots VLM once then parks
components. We touch NPU **at most once per process** when VLM is already
disk-cached; later connects skip. Caption time:
`ModelRegistry.ensureVlmReadyForInference()` on dequeue,
`ModelLoadSessionGate.beginVlmCaption()` blocks invalidation during inference,
`parkVlmIfIdle()` when the queue drains (not session-resident during capture).

**Routing:** Assistant consumes raw `user_image` during conversing only. Captions never go to the assistant. Tier 2 publishes the caption on `user_image_caption`; tier 3 publishes caption + embedding in the same `user_image_caption` record (`ImageCaptionPublishPayload.captionRecord`). A rejected or wrong-size vector still sends the caption alone.

#### Narrative payload (`user_image_caption`)

```json
{
  "record_kind": "caption",
  "capture_timestamp_ms": 1712240000000,
  "upload_timestamp_ms": 1712240001450,
  "device": "halo",
  "prompt": "<vlmDefaultCaptionPrompt>",
  "caption": "Person at desk with laptop...",
  "embedding_b64": "<base64 of embedding_dim float32 LE bytes>",
  "embedding_dtype": "float32",
  "embedding_dim": 768,
  "model_id": "embedding-gemma",
  "timing": { "total_ms": 820, "infer_ms": 680 }
}
```

Vector is an opaque ~4 KB base64 block (768 × float32); not a human-readable decimal array.

#### User controls (Developer Tools)

| Control | Condition |
|---------|-----------|
| **VISION PIPELINE** → "Vision models" switch (`VisionModelsKillSwitch`) | VAS + `VlmCapability.isPlatformVlmCapable`; locked while a device is connected. On = `captionClipGemma`, off = `rawOnly`; asks for a relaunch after a change |
| Per-frame latency, last capture and caption (`VisionFrameLatencyPanel`) | `VlmCapability.isPlatformVlmCapable` |

---

## 14. Scene Gate and Caption Embedding Pipeline

### Platform gate

`ImageSceneGateCapability.isSupported` = `(Platform.isIOS || Platform.isAndroid) && VlmCapability.isPlatformVlmCapable`. The scene gate and caption embedding run on every phone that can run the VLM, iOS and Android.

### Defaults: on

What runs follows `VlmPipelineTier` (`lib/core/utils/vlm_pipeline_tier.dart`). The default tier is `captionClipGemma`: VLM caption, MobileCLIP scene gate and Gemma embedding, all on. `captionClip` drops Gemma; `rawOnly` runs no vision model. `UserPrefs.vlmSceneGateEnabled`, `vlmCaptionEmbeddingEnabled` and `vlmEmbeddingUploadEnabled` all follow the tier. The only switch is Developer Tools → VISION PIPELINE (`VisionModelsKillSwitch`: `captionClipGemma` or `rawOnly`). VLM work runs in a serial queue alongside voice and may be deferred when the NPU is busy with chat.

### `lib/services/image_scene_gate_service.dart`

Three-step pipeline (mirrors cloud Narrative architecture):

| Step | Model | `ModelId` | Purpose |
|------|-------|-----------|---------|
| **1 — Scene gate** | MobileCLIP | `imageEmbedding` | Compare new frame vs previous; skip VLM if scene unchanged |
| **2 — Caption** | LFM2-VL | `vlm` | On-device caption (existing `VisionLanguageService`) |
| **3 — Embed** | Embedding Gemma | `textEmbedding` | Embed caption text; sent with the caption to Narrative, last 50 kept on-device (`_maxStoredEmbeddings`) |

```
JPEG frame
    → CLIP gate (compare to previous image; tiers captionClip / captionClipGemma)
         ├─ sim ≥ threshold → skip VLM
         └─ sim < threshold / first frame → VLM caption
              → Gemma embed (tier captionClipGemma)
              → user_image_caption record (caption, plus embedding when Gemma produced a usable vector)
```

**LiveKit routing:**

| Topic | Consumer | Content |
|-------|----------|---------|
| `user_image` | Assistant | Raw JPEG during conversing only |
| `user_image_caption` | Narrative | One record per frame: caption + timing, plus embedding fields in tier `captionClipGemma` |

**Embedding upload JSON shape:**

Apple SDK `EmbeddingGemma.infer` returns `embedding_b64` (768 × float32 LE, ~4 KB base64), `embedding_dtype: "float32"`, `embedding_dim: 768`, plus legacy `embedding: [Double]` for backward compatibility. NOA parses `embedding_b64` first in `_parseEmbedding`, then falls back to the decimal array. Narrative upload always sends the opaque `embedding_b64` block (not a decimal list).

```json
{
  "record_kind": "caption",
  "capture_timestamp_ms": 1712240000000,
  "upload_timestamp_ms": 1712240001450,
  "device": "halo",
  "caption": "A person sitting at a desk…",
  "embedding_b64": "<base64 of 768 float32 LE bytes>",
  "embedding_dtype": "float32",
  "embedding_dim": 768,
  "model_id": "embedding-gemma"
}
```

**Voice invariant:** embedding code never calls `VoiceActivityService.suspendInference()`. While CLIP is still embedding the previous frame, the gate fails open (triggers VLM, reason `embed_busy_fail_open`); a CLIP load failure also triggers VLM. Gemma runs after VLM: it is the last pipeline step and loads in the idle embed drain (`drainPendingEmbeds`).

**Lifecycle:** `ImageSceneGateService.prepareForConnect()` runs at connect, before voice is ready, and loads what the tier needs: it starts CLIP, then starts Gemma. iOS parks Gemma right away (tokenizer kept, a later embed only unparks it); Android keeps Gemma resident. The gate and embed paths also load the models on first use. `unloadModels(keepWarm: true)` keeps CLIP loaded and parks Gemma when capture should resume soon; teardown (logout, BLE gone, Phone mode) passes `keepWarm: false`.

**Embedding upload:** `UserPrefs.vlmEmbeddingUploadEnabled` is `true` whenever the tier is `captionClipGemma`. The caption is held until Gemma has embedded it, then caption + embedding go out once in one `user_image_caption` record (`CaptionPublishLedger`, exactly once per capture). Assistant never receives captions.

**Dev Tools:** `VisionFrameLatencyPanel` shows per-frame latency, the last capture and its caption.

### Captured-speech entities: GLiNEREL (`glinerel-v1`, every build)

With full on-device speech, GLiNEREL tags people, places and the links between them in what the user says (memory notes and conversation turns) on the phone, for English. The tags go to the server next to the text; other languages, and any line without tags, take the server's own extraction path. Tagging never runs on the realtime voice path.

| | |
|---|---|
| Builds | Every build on iOS and Android (`GlinerelVoiceModel.inBuild`; Android SDK 0.7.2 or later). Runs when the app language is English and the device supports full on-device speech (`CapturedSpeechNlp.isWanted`) |
| Model | `ModelId.glinerel`: `TheStageAI/GLiNEREL-72m` on the NPU, about 50 MB from Hugging Face, revision pinned on both platforms (`ModelConstants.glinerelIosRevision` / `glinerelAndroidRevision`); the loaded revision is sent as `model_rev` |
| Loading | Last voice model (`kVasVoicePrefetchModelOrder`), row **Memory Tags** after Speaker Split, loaded and kept resident like Nemotron. A failed start never blocks voice. After the start, one short warm-up call loads the relation engine. A lost slot restarts it in the background (`retryGlinerelInBackground`) |
| Modes | Dev Tools **On-device GLiNEREL (memory notes)**: **Off / Immediate / Later** (`UserPrefs.capturedSpeechNlpModeToken`). Default **Later**: tag only while the phone is idle (`GlinerelIdle`). **Immediate**: tag as soon as no conversation or Halo audio is on |
| Per run | Two `QlipSdk.infer` calls on the text as sent (5 entity labels with relations 1–8, then with relations 9–15), threshold 0.2, results merged. Up to 15 s per line; at most 64 items / 16 KB per block. Spans that would fail the server's checks are dropped on the phone |
| Notes | Each note line is sent at once with a `client_message_id` and `nlp_expected: true`. Its tag work is saved to disk (`glinerel_later_note_lines.json`) and the tags follow in a one-item `user_nlp` batch naming that ID, or `nlp: null` when none can come (mode off, not English, queue full, untagged after 24 h). Logout clears the queue |
| Conversations | In a full on-device session your turns carry a `client_message_id` on `lk.chat`, and the agent sends Noa's reply IDs on `noa.reply_id`. Tagged turns go back as `user_nlp` batches `{"items":[{message_id, text, nlp}]}`. The participant attribute `nlp_batch: "true"` tells the agent to mark Noa's replies |
| Dev Tools | **GLiNEREL Latency** panel: start, warm-up and per-run times, and what each run found |

Android: with every voice and vision model resident on the NPU, one more model can push the cDSP past its mapping limit, after which no NPU model opens until the app restarts. If that happens on a device, return `false` from `GlinerelVoiceModel.inBuild`.

Changing labels, their order, the call split, the threshold or the decode options is a new `labels_version`; your server must accept it first. A new model revision only changes `model_rev`.

---

## 15. NPU Contention Management

All on-device models share the Apple Neural Engine (ANE). Concurrent usage causes CoreML scheduling errors (`kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`).

### Strategy

```
Normal: VAD + WW inference running continuously
        │
TTS speaks ──► TtsAudioService:
        suspendInference() → synthesise (voice model resident) → resumeInference()

Photo captured (VAS, iOS 18+) ──► VisionLanguageService:
        startModel(lfm-vl) → inferStream → stopModel
        (VAD/WW keep running — the NPU scheduler time-slices both pipelines)
```

### Contention matrix

| Scenario | VAD / WW | TTS | VLM (lfm-vl) | Safe? |
|----------|----------|-------------|-------------|-------|
| Idle / listening | running | idle | idle | Yes |
| Agent speaking | suspended | running | idle | Yes |
| Photo caption | running | idle | running | Yes (parallel) |
| TTS speaking + photo arrives | suspended (TTS) | running | running, or waiting in the serial queue | Yes |

Only TTS (and overlay enter / standby) touch `VoiceActivityService._inferSuspended`.
`LiveKitController.suspendVadInference()` exists solely for synchronous voice-model
NPU loads — **VLM has no suspend path**; voice and vision run in parallel by design.

No double-resume risk: each caller manages its own suspend/resume lifecycle. The flag is a simple boolean — the last `resume` call wins, which is always the correct caller since operations are serial.

---

## 16. LiveKit Controller — On-Device Integration

### `lib/controllers/livekit_controller.dart`

#### Phase 2 model loading (VAS only, post room connect)

Loaded **smallest to largest** for fastest perceived startup:

```
1. suspendVadInference()
2. registry.ensureReady(ModelId.vad)       —  10% progress
   Halo display: "Loading Listener..."
3. registry.ensureReady(ModelId.wakeWord)  —  10%
   Halo display: "Loading Hey Noa..."
4. registry.ensureReady(ModelId.whisper)   —  25% (with retry)
   Halo display: "Loading STT..."
5. registry.ensureReady(ModelId.tts)       —  35%
   Halo display: "Loading AI Voice..."
6. VLM encoder: startModel → infer (pre-cache CoreML) → stopModel
   Halo display: "Loading Vision..."
7. resumeVadInference()
   Halo display: "Say Hey Noa"
   → Local notification: "Noa is ready" (`LocalNotificationService.readyNotificationId`)
```

`vlm` is pre-cached in step 5 to warm CoreML compilation caches (iOS 18+ only), then **immediately evicted from NPU memory**.

#### New public methods (added for VLM integration)

```dart
void suspendVadInference()   // → VoiceActivityService.suspendInference()
void resumeVadInference()    // → VoiceActivityService.resumeInference()

Future<void> sendRawBytes({
  required String topic,
  required Uint8List bytes,
  String? mimeType,
})
```

#### Photo capture wire

```dart
// livekit_photo_handler.dart
await _uploadRawJpeg(jpegBytes);                          // Pipeline A — always
ref.read(visionEncoderServiceProvider.notifier)
   .enqueue(jpegBytes, DateTime.now());                   // Pipeline B — VAS + enabled only
```

---

## 17. Developer Tools

### `lib/features/library/ui/pages/developer_tools_page.dart`

The **AI / DEVICE CONFIG** section is shown when `VasCapability.isPlatformSupported()` (iOS always; Android when VAS is implemented). On Android, an **NPU runtime: ready / missing** line reflects the post-init runtime check. Full VAS only runs when `VasCapability.isSupported(device)` is true (Halo + toggle + supported Snapdragon + NPU runtime).

All toggles/pickers are **disabled while a device is connected** to prevent runtime conflicts with the active pipeline.

Three sub-sections:

**ON-DEVICE MODELS** — master toggle for all VAS inference. Disabling unloads VAD/WW/Whisper/TTS.

**REAL-TIME INTERRUPTION** — persisted toggle (default: **ON** for VAS devices). When enabled:
- `MicMutingService` skips the mic gate during agent speech
- `VoiceActivityService` runs VAD at threshold 0.7 during `agentSpeaking`
- First speech onset captured immediately into STT buffer (150ms pre-fill)
- 500ms of sustained speech confirms the interruption → TTS cancelled
- Toggle is disabled while device is connected

**VISION PIPELINE** — shown when VAS and `VlmCapability.isPlatformVlmCapable` (iOS 18+ or a VLM-capable Android phone):
- "Vision models" switch (`VisionModelsKillSwitch`): on = `captionClipGemma` (caption + CLIP + Gemma, the default), off = `rawOnly` (raw JPEG only). Locked while a device is connected; asks for a relaunch after a change.
- `VisionFrameLatencyPanel` (higher up the page): per-frame latency, last capture and its caption.

### `lib/features/profile/ui/pages/settings_page.dart`

**AUDIO OUTPUT section — "Speaking..." status chip** is kept in sync with the live interruption state:
- Reads `micMutingServiceProvider.notifier.realtimeInterruptionEnabled && VasCapability.isSupported()`
- Shows **`Speaking... (interruptible)`** when interruption is active on a VAS device
- Shows **`Speaking... (non-interruptible)`** when toggle is off or on Android
- Previously showed `(non-interrupt mode)` based on audio output route alone — now always accurate

---

## 18. AppLog Routing

All on-device model services use `Logger('<ServiceName>')`. The `AppLog` class routes by logger name:

- **`onDeviceModelsLog` buffer** — displayed in Developer Tools, copyable:
  - `VoiceActivityService`, `WhisperSTT`, `TtsAudioService`, `ModelRegistry`, `VisionLanguageService`, `ImageSceneGateService`
- **Bluetooth log buffer**: `Bluetooth`
- **General app log** (everything else): `ConversationCoordinator`, `MicMutingService`, `SttAudioService`, etc.

```dart
// app_log.dart
} else if (log.loggerName == "VoiceActivityService" ||
    log.loggerName == "WhisperSTT" ||
    log.loggerName == "TtsAudioService" ||
    log.loggerName == "ModelRegistry" ||
    log.loggerName == "VisionLanguageService" ||
    log.loggerName == "ImageSceneGateService") {
  onDeviceModelsLog += "${log.level.name} - ${log.loggerName}: ${log.message}\n";
```

This log is displayed in Developer Tools and is copyable for debugging.

---

## 19. File Index

| File | Role |
|------|------|
| `lib/core/utils/vas_capability.dart` | **Platform gate** — ALL on-device model code must check this |
| `lib/core/utils/vlm_capability.dart` | **VLM gate** — iOS 18+ or Android with the LFM2.5-VL NPU bundle, for on-device captioning |
| `lib/core/utils/vlm_pipeline_tier.dart` | `VlmPipelineTier` (default `captionClipGemma`) and `VisionPipelineConfig` |
| `lib/core/utils/image_scene_gate_capability.dart` | **Embedding gate** — CLIP + Gemma on iOS and Android phones that can run the VLM |
| `lib/core/utils/image_scene_similarity.dart` | Cosine similarity helper for gate comparisons |
| `lib/core/utils/user_prefs.dart` | Persists `vlmEncodingEnabled`, gate toggles/thresholds, TTS voice, audio route |
| `lib/core/utils/app_log.dart` | Log routing — on-device models → `onDeviceModelsLog`; BT → bt log; rest → app log |
| `lib/features/ai_models/providers/model_registry_notifier.dart` | Central model load/unload state machine |
| `lib/features/ai_models/models/model_id.dart` | Enum: `vad`, `wakeWord`, `smartTurn`, `tts`, `whisper`, `speakerId`, `nemotronDiarization`, `vlm`, `imageEmbedding`, `textEmbedding`; gate lists such as `kVasPhase2GateModelIds` |
| `lib/features/ai_models/models/model_constants.dart` | **Single source of truth** for all model name/type/path strings |
| `lib/features/ai_models/models/model_configs.dart` | Per-model static config consumed by registry |
| `lib/features/ai_models/models/pipeline_config.dart` | Runtime tuning knobs (Whisper tokens, VLM preset, WW timeout, feature flags) |
| `lib/services/voice_activity_service.dart` | VAD + WW state machine, all tuning constants, interruption detection, `suspendInference` / `resumeInference` |
| `lib/services/conversation_coordinator.dart` | Conversation phase state machine + all timers; `agentSpeaking → userSpeaking` interruption path |
| `lib/services/mic_muting_service.dart` | Mic gate — skipped for real-time interruption; `realtimeInterruptionEnabled` persisted via `UserPrefs` |
| `lib/services/voice/stt/streaming_whisper_transcriber.dart` | `StreamingWhisperTranscriber`: one Whisper `inferStream` per clip |
| `lib/services/stt_audio_service.dart` | STT accumulation buffer, speculative timer; `cancel()` used for false-alarm interruption cleanup |
| `lib/services/tts_audio_service.dart` | On-device TTS (Phonon / Pocket TTS) streaming + native bridge; `stopSpeaking()` called by interruption to halt audio immediately |
| `lib/services/vision_language_service.dart` | **Pipeline B** — LFM2.5-VL serial caption queue |
| `lib/services/image_scene_gate_service.dart` | MobileCLIP scene gate + Gemma embed; loads what the tier needs (`prepareForConnect`) |
| `lib/services/image_caption_publish_payload.dart` | `user_image_caption` record (caption, plus embedding fields) |
| `lib/services/voice/notes/glinerel_v1.dart` | `glinerel-v1` contract: labels, call split, merge, span checks, `nlp` block |
| `lib/services/voice/notes/captured_speech_nlp.dart` | GLiNEREL run (two calls, limits, skip reasons, mode / wanted) |
| `lib/core/utils/glinerel_voice_model.dart` | `GlinerelVoiceModel.inBuild`: whether GLiNEREL is in the voice set (every build by default) |
| `lib/services/voice/notes/captured_speech_nlp_coordinator.dart` | Note lines: Immediate block or Later hold, latency records, lost-slot handling |
| `lib/services/voice/notes/note_nlp_later_queue.dart` / `note_nlp_later_sender.dart` | Later mode: on-disk held lines + idle drain |
| `lib/services/voice/notes/glinerel_conversing_probe.dart` | Conversation turns tagged and sent as `user_nlp` batches |
| `lib/services/voice/notes/glinerel_conversation_wire.dart` | Conversation IDs, `lk.chat` attributes, `noa.reply_id` parse, `user_nlp` body |
| `lib/services/voice/notes/glinerel_latency_tracker.dart` / `lib/features/library/widgets/glinerel_latency_panel.dart` | GLiNEREL latency records + Dev Tools panel |
| `lib/features/library/widgets/captured_speech_nlp_switch.dart` | Dev Tools Off / Immediate / Later selector + status |
| `lib/providers/agent_speaking_provider.dart` | Agent speaking state — cloud timer & local TTS exclusive lock |
| `lib/controllers/livekit_controller.dart` | Room, Phase 2 loading (VAD→WW→Whisper→TTS→VLM cache), `suspendVadInference`, `sendRawBytes` |
| `lib/controllers/livekit/livekit_config.dart` | Topic constants: `imageTopic`, `imageCaptionTopic`, etc. |
| `lib/controllers/livekit/livekit_photo_handler.dart` | Pipeline A + B wire — CLIP gate, state-aware raw send + caption enqueue |
| `lib/features/library/ui/pages/developer_tools_page.dart` | AI/Device Config, VLM caption + scene gate controls |
| `lib/features/library/widgets/vision_models_kill_switch.dart` | Dev Tools vision on/off (`captionClipGemma` / `rawOnly`) |
| `lib/features/library/widgets/vision_frame_latency_panel.dart` | Per-frame vision latency, last capture and caption |
| `lib/features/profile/ui/pages/settings_page.dart` | Audio Output section — Speaking chip reflects live `realtimeInterruptionEnabled` state |
| `lib/features/ai_models/models/tts_engine.dart` | `TtsEngine`: voice model per language (Phonon / Pocket TTS), `azelma` voice, iOS pins |
| `lib/features/ai_models/models/vas_platform_model_settings.dart` | `ttsDefaultVoice`, `ttsStartConfig`, `ttsInferInputJson` |
| `lib/features/ai_models/providers/registry/model_registry_state_mixin.dart` | `_removeRetiredNeuTts`: deletes the NeuTTS voice older builds installed |
| `ios/Runner/AppDelegate.swift` | iOS `tts_audio_bridge` method channel (AVAudioEngine) |
| `android/.../TtsAudioBridge.kt` | Android `tts_audio_bridge` (AudioTrack streaming playback) |
| `lib/core/utils/on_device_ai_capability.dart` | Snapdragon hardware probe + NPU runtime check (Android) |
| `lib/features/ai_models/services/qlip_lifecycle_adapter.dart` | Thermal policy after SDK init (Android, no racing group); Whisper `prepareModel` |
| `scripts/setup_dev.sh` | **Main dev setup:** symlinks, pub get, `fix_package_swift.sh`, optional `--android-npu` |
| `scripts/README.md` | Script decision tree and prerequisites |
| `scripts/link_qlip_sdk_platforms.sh` | Symlink `packages/qlip_sdk/{ios,macos,android}` to sibling SDK repos |
| `scripts/setup_qlip_android.sh` | Links `TheStageCore.aar` + espeak-ng (delegates to TheStageAI.AndroidSDK) |
| `scripts/clean_rebuild.sh` | Full clean: build_runner, Flutter, Pods, qlip symlinks, optional `--android-npu` |
| `packages/qlip_sdk/` | Vendored unified Flutter plugin (Dart in-repo; native via symlinks) |
| `lib/features/ai_models/services/vas_model_size_estimator.dart` | HF repo size estimates + MMKV cache for disclosure UI |
| `lib/features/ai_models/services/model_prefetch_coordinator.dart` | Splash auto-prefetch (any network) + post-login session load |

---

## 20. Splash-time model download (VAS)

Model downloads start automatically at splash — no pre-login offer screens:

- **Splash gate:** `AppStateManager.restoreSession()` awaits `OnDeviceAiCapability.startupProbe()` (8 s cap) so the tier is decided before login/home renders, then calls `ModelPrefetchCoordinator.startPrefetchIfNeeded()` — logged in or not.
- **Any network:** downloads start on Wi‑Fi or cellular with no app-side prompt. Apple Background Assets and Play packs are OS-managed downloads under the OS's own cellular rules; the HF fallback (dev builds, iOS < 26, missing pack) also downloads on any network. The one-time cellular alert and its Wi‑Fi deferral were removed.
- **Play AI packs (Android):** large pack fetches on cellular/metered networks park with `waiting_for_confirmation` / `waiting_for_wifi` on `QlipSdk.onProgress`. Noa calls Play’s system dialog via `MethodChannel('app/aipack')` → `AiPackManager.showConfirmationDialog` ([`AiPackConfirmationBridge`](../lib/features/ai_models/services/ai_pack_confirmation_bridge.dart)). This is separate from the HF/policy cellular alert above.
- **Apple Background Assets (iOS 26+):** a Wi-Fi ↔ cellular switch can wedge the OS download. The SDK retries after 30s of no progress (`retrying`) or waits while offline (`waiting_for_network`), then resumes `downloading`. Noa shows those phases in connect/settings and does not stall-timeout while waiting for network. HF fallback after a second BA failure is native — not the Android Play-pack retry.
- **Progress UI:** the existing `ModelDownloadHeaderIndicator` pill in the home header (post-login only). Tap shows a plain-text status, e.g. `Downloading Whisper 45% — 120 MB left`. Pill auto-hides when complete.
- Prefetch pipeline unchanged: `VasModelLoadSequence` prefetch mode only; post-login hands off to `VasSessionModelCoordinator` as before.

---

## 21. Developer Setup Guide

Step-by-step instructions to build Noa with on-device VAS on **iOS + Halo** or **Android Snapdragon + Halo**.

> These steps use Noa's own build of TheStage AI's SDK (the `TheStageAI.AppleSDK` / `TheStageAI.AndroidSDK` checkouts), which is not public. To run on-device models in your own build, use TheStage AI's public SDKs and see [THESTAGE_SDK.md](THESTAGE_SDK.md) ("Moving this code to the public SDKs") for what has to change: dependencies, the `QlipSdk` wrapper, keys, supported devices and models.

### 21.1 What you need

| Item | iOS | Android |
|------|-----|---------|
| Physical device | iPhone (iOS 17+) | Snapdragon phone (arm64) for full on-device; other arm64 phones run hybrid |
| Halo | Yes | Yes |
| Sibling SDK repos | AppleSDK | AppleSDK + AndroidSDK |
| TheStage auth | Debug: `THESTAGE_DEV_API_TOKEN` (`secrets.dev.json`); release: device key | Debug: `THESTAGE_API_TOKEN` (`secrets.android.json`); release: device key |

### 21.2 Repository layout

Clone **three** repos as siblings under the same parent folder:

```text
Github/
├── <this repository>/             ← this app
│   ├── packages/qlip_sdk/          ← vendored plugin (Dart committed; native symlinked)
│   ├── scripts/
│   │   ├── link_qlip_sdk_platforms.sh
│   │   ├── setup_qlip_android.sh
│   │   └── clean_rebuild.sh
│   └── secrets.android.json        ← THESTAGE_API_TOKEN (debug builds, gitignored)
├── TheStageAI.AppleSDK/            ← iOS / macOS CoreML binaries
└── TheStageAI.AndroidSDK/          ← Android TheStageCore.aar + plugin native code
```

The Flutter dependency in `pubspec.yaml`:

```yaml
qlip_sdk:
  path: packages/qlip_sdk
```

Native folders inside `packages/qlip_sdk/` are **symlinks** to the sibling SDK repos — they are not duplicated in git.

### 21.3 TheStage authentication (token and device keys)

| Build | iOS | Android |
|-------|-----|---------|
| Debug | API token: `THESTAGE_DEV_API_TOKEN` in `secrets.dev.json` | API token: `THESTAGE_API_TOKEN` in `secrets.android.json` |
| Release / profile | Device key (App Attest) | Device key (Android Keystore attestation) |

Tokens are passed with `--dart-define-from-file=<file>` (gitignored), never `.env` (bundled into every build) and never `--dart-define=QLIP_API_TOKEN` (TheStage example apps only).

**Device keys** (`ModelRegistry.usesDeviceKeys`): the app ships only the public client id (`NoaEnvConstants.theStageClientId`). On each launch `QlipSdk.initialize(clientId:)` runs; on `DeviceNotRegisteredException` the app registers a hardware key (`QlipSdk.deviceRegistration`), our backend confirms it (`POST` `ApiEndpoints.theStageDeviceKeys` with `deviceId`, `keyId`, `platform`), and the app initializes again (`TheStageDeviceKeyAuth`). Registration needs a signed-in user, so models start after login. A reinstall or cleared app data registers a new key; a revoked key is registered again on the next model start.

**Android production vs development key:** Google Play installs (`installerStore == com.android.vending`) register a **production** key: Play's app-signing certificate, billed. Every other install (`flutter run`, adb, an APK shared by hand) is signed with our upload or debug key and registers a **development** key. TheStage allows 10 development devices per client in total; old ones can be revoked one by one or all at once. The choice is logged as `Device key: development/production (installer=...)`.

Device keys need a physical device: the iOS Simulator, Android emulators and rooted or unlocked Android phones cannot register (use a debug build with a token there).

### 21.4 One-time setup (all developers)

From the repository root:

```bash
# Recommended — includes fix_package_swift.sh after pub get
./scripts/setup_dev.sh

# Android Snapdragon on-device VAS:
./scripts/setup_dev.sh --all
```

See **`scripts/README.md`** for the full script map.

Manual steps (equivalent):

```bash
# 1. Symlink ios/ + android/ into packages/qlip_sdk
./scripts/link_qlip_sdk_platforms.sh

# 2. Flutter dependencies
flutter pub get

# 3. iOS SPM minimum (required after every pub get)
cd ios && ./fix_package_swift.sh && cd ..
```

Verify symlinks:

```bash
ls -la packages/qlip_sdk/
# ios -> ../../../TheStageAI.AppleSDK/plugin/qlip_sdk/ios
# android -> ../../../TheStageAI.AndroidSDK/plugin/qlip_sdk/android
```

### 21.5 iOS one-time setup

After every `flutter pub get` (or use `clean_rebuild.sh` which runs this automatically):

```bash
cd ios && ./fix_package_swift.sh && cd ..
```

This bumps the Flutter-generated SPM package minimum from iOS 13 → **17** (required by `qlip_sdk`).

Build on a physical iPhone:

```bash
flutter run --release
```

### 21.6 Android one-time setup (Snapdragon VAS)

#### NPU runtime

NPU models run on TheStage's own Hexagon runtime inside `TheStageCore.aar` (`libhexrt.so`, `libqlip_hexrt.so`, skels `libhexrt_skel_v73/75/79/81.so`). No vendor SDK install, env var, or copied `.so` files are needed. ONNX Runtime for CPU models comes from Maven (see Gradle below).

Supported phones: Snapdragon 8 Gen 2, 8 Gen 3, 8 Elite, 8 Elite Gen 5 (sm8550 / sm8650 / sm8750 / sm8850). Other phones run hybrid: on-device VAD and wake word, cloud speech through LiveKit.

#### Run Android native bootstrap

From the repository root:

```bash
./scripts/setup_qlip_android.sh
```

This script runs `TheStageAI.AndroidSDK/scripts/setup.sh`, which:

- Links `TheStageCore.aar` into the Android SDK plugin `libs/`
- Bootstraps espeak-ng, which the plugin's CMake build needs (Noa links it via `link_qlip_third_party.sh`)

Ignore the script’s generic `TOKEN` / `QLIP_API_TOKEN` hints at the end — those are for Android SDK **example apps**, not Noa.

Verify:

```bash
ls packages/qlip_sdk/android/libs/TheStageCore.aar
```

#### Upgrading from SDK 0.5.x

Run once in `TheStageAI.AndroidSDK`:

```bash
rm -f plugin/qlip_sdk/android/libs/onnxruntime*.aar && rm -rf plugin/qlip_sdk/android/src/main/jniLibs && ./scripts/setup.sh
```

Until then the Noa Android build fails (missing ONNX AARs), and old native libs from `jniLibs` would be packed into the app.

On first start after the update, some models download once more (EmbeddingGemma 300m, Nemotron diarization, wake word, MobileCLIP2). One NPU bundle now serves every supported Snapdragon instead of one per chip; the SDK deletes the old copy itself.

#### Gradle (already wired in Noa)

| Setting | Value |
|---------|--------|
| `compileSdk` | `flutter.compileSdkVersion` (36 on Flutter 3.35+) |
| `minSdk` | 28 (hardcoded; `flutter.minSdkVersion` is 24) |
| AARs | `TheStageAI.AndroidSDK/plugin/qlip_sdk/android/libs/*.aar` |
| AAR | `TheStageCore.aar` (NPU runtime) |
| Maven | `com.microsoft.onnxruntime:onnxruntime-android:1.27.0` (CPU models) |
| Packaging | `useLegacyPackaging = true`; `*skel*.so` `p_align` bumped for Play 16 KB |

**Play AI packs:** Gradle includes modules from `android/ai_packs/` (local
symlinks into `Noa-Android/versions/<v>/play_assets`): VAD, Smart Turn and
speaker ID from `v2`; Whisper, Phonon and LFM-VL from `v3`; wake word,
Nemotron diarization, MobileCLIP and EmbeddingGemma 300m from `v4` (rebuilt
for SDK 0.6.0). Release tags are per pack in
`PlayAiPackSettings.releaseTagFor`: `sdk-0.3` for VAD, Smart Turn and speaker
ID, each other pack its own (e.g. `wake-word-f5e45a9a`). See
[`android/ai_packs/README.md`](../android/ai_packs/README.md).
If `startModel` stalls, parks on confirmation/Wi-Fi (~12s), or errors, Noa
retries Hugging Face once.

Build on a **physical Snapdragon** device:

```bash
flutter run --release
```

### 21.7 Clean rebuild (codegen + Pods + symlinks)

When providers/freezed are stale, or after major dependency changes:

```bash
./scripts/clean_rebuild.sh
```

To **also** re-run the Android SDK setup (after updating or re-cloning AndroidSDK):

```bash
./scripts/clean_rebuild.sh --android-npu
```

Manual equivalent:

```bash
dart run build_runner build --delete-conflicting-outputs && \
flutter clean && \
rm -rf ios/Pods ios/Podfile.lock ios/.symlinks \
  ios/Flutter/Flutter.framework ios/Flutter/Flutter.podspec && \
./scripts/link_qlip_sdk_platforms.sh && \
flutter pub get && \
cd ios && ./fix_package_swift.sh && cd ..
```

`flutter clean` does **not** touch `TheStageCore.aar` in the Android SDK plugin — you only need `--android-npu` when it is missing or the SDK was updated.

### 21.8 Plugin architecture (cross-platform)

| Layer | Location |
|-------|----------|
| Dart API | `packages/qlip_sdk/lib/qlip_sdk.dart` |
| iOS native | Symlink → `TheStageAI.AppleSDK/...` → CoreML / ANE |
| Android native | Symlink → `TheStageAI.AndroidSDK/...` → TheStage NPU runtime (Hexagon) + ONNX Runtime (CPU models) |
| Lifecycle adapter | `lib/features/ai_models/services/qlip_lifecycle_adapter.dart` |
| Hardware probe | `lib/core/utils/on_device_ai_capability.dart` |

Android maps `loadModelComponents` → `prepareModel` inside the unified Dart API. There is no racing group: every model stays resident. `QlipLifecycleAdapter.configureAfterInitialize()` sets the thermal policy (`ThermalPolicy.off`).

### 21.9 Capability tiers

| Device | `isPlatformSupported()` | `isSupported(Halo)` | Inference path |
|--------|-------------------------|---------------------|----------------|
| iOS + Halo | Yes | Yes (if toggle ON) | CoreML NPU |
| Snapdragon 8 Gen 2 / 8 Gen 3 / 8 Elite / 8 Elite Gen 5 + Halo | Yes | Yes (if toggle ON) | TheStage Hexagon NPU runtime |
| Unsupported Snapdragon / non-NPU variant / other Android | Yes | Yes | Hybrid: on-device VAD + wake word, cloud speech |
| Android emulator | Yes | Yes | Hybrid; a listening model that cannot load shows as a load error |
| NPU runtime missing (`libhexrt.so` / `libqlip_hexrt.so`) | Yes | Yes | Hybrid: speech tier off until the runtime is present |

---

## 22. Manual Test Checklist (Android + iOS)

1. **Setup**: `./scripts/link_qlip_sdk_platforms.sh`, debug token in `secrets.android.json` / `secrets.dev.json`, Android: `./scripts/setup_qlip_android.sh`.
   **Device keys** (release / profile build): log shows `Device key not registered … registering`, then `Device key confirm: confirmed`, and models start. On Android also check `Device key: development/production (installer=...)`.
2. **Startup**: Android — Developer Tools shows `NPU runtime: ready` (or hybrid voice if not).
3. **Login prefetch**: Models download over Wi‑Fi (`VasModelLoadSequence`).
4. **BLE connect**: Phase 2 load VAD → WW → Whisper → TTS.
5. **Wake word**: "Hey Noa" → STT → agent reply → on-device TTS audible on phone/Halo speaker.
6. **Interruption**: Barge-in during TTS stops playback and resumes VAD.
7. **VLM**: One photo frame encodes via Pipeline B (VAS only).
8. **Disconnect**: Models unload; reconnect reloads.
9. **Regression (iOS)**: Repeat 4–8 on iPhone + Halo.
10. **Unsupported Android (non-allowlist SoC / missing NPU runtime)**: Confirm the session runs hybrid (`VasCapability.usesCloudAgentSpeech()` is `true`): "Hey Noa" works on the phone and the reply comes as cloud audio.

---

## 23. Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `env: bash\r: No such file or directory` | CRLF line endings in shell scripts | Re-pull repo or `perl -pi -e 's/\r\n/\n/g' scripts/*.sh` |
| `TheStageAI.AndroidSDK not found` | Missing sibling clone | Clone beside this repository |
| Android build fails: missing ONNX AARs | Android SDK checkout still on 0.5.x layout | In `TheStageAI.AndroidSDK`: `rm -f plugin/qlip_sdk/android/libs/onnxruntime*.aar && rm -rf plugin/qlip_sdk/android/src/main/jniLibs && ./scripts/setup.sh` |
| Developer Tools shows `NPU runtime: missing` | `TheStageCore.aar` not linked | `./scripts/setup_qlip_android.sh` |
| iOS SPM / iOS 13 errors after `pub get` | SPM minimum too low | `cd ios && ./fix_package_swift.sh` |
| Broken `packages/qlip_sdk/ios` symlink | Clean clone / moved repos | `./scripts/link_qlip_sdk_platforms.sh` |
| CMake `Cannot find source file .../third_party/espeak-ng-spm/.../case.c` | espeak cloned in AndroidSDK but CMake looks under Noa root | `./scripts/link_qlip_third_party.sh` or re-run `./scripts/setup_qlip_android.sh` |
| `compileReleaseKotlin` / Kotlin metadata 2.3.0 vs 2.1.0 | `TheStageCore.aar` newer than project Kotlin | `android/settings.gradle.kts` must use Kotlin **2.3.0+** (now 2.4.20 with AGP 9) |
| `compileSdk 35` vs `androidx.core` requires 36 | Hardcoded SDK below Flutter deps | `compileSdk = 37` in `android/app/build.gradle.kts` (above Flutter's default 36) |
| R8 `Missing class com.google.ai.edge.litertlm.*` | `TheStageCore` references LiteRT LM; dep missing at release | Add `litertlm-android:0.9.0` in `android/app/build.gradle.kts` (see Android SDK `tts_app` example) |
| `QlipSdk initialization failed` / token errors | Debug build: bad or missing token | Set the token in `secrets.android.json` / `secrets.dev.json`, rebuild with `--dart-define-from-file` |
| `DeviceKeyAuthException` / `Device key confirm: invalid` or `theStageRejected` (release / profile) | Backend or TheStage refused the key: wrong client id, signing certificate not registered with TheStage, development key limit reached | Check the confirm log line; for development builds, revoke old development keys (TheStage `revoke-all-dev-keys`, with the server token) |
| Android always talks with cloud voice (hybrid), Whisper / TTS never load | Unsupported SoC or missing NPU runtime: speech tier off | Expected on an unsupported SoC (wake word still runs on the phone); otherwise check the NPU line in Developer Tools |
| Capable phone talks with cloud voice; Whisper / TTS never download | Not enough free storage for them (`[STORAGE] voice models do not fit → cloud voice`) | Free up space; the next session switches to on-device |
| A model shows "Not enough space for …" | Download refused before starting (`[STORAGE] … refused`) | Free up space (Android: Free up space button), then Reload — or come back to the app, it retries itself |
| Duplicate ONNX native lib merge error | Gradle packaging conflict | Already handled via `pickFirsts` in `android/app/build.gradle.kts` |

For SDK example-app docs (Whisper-only demos, `QLIP_API_TOKEN`), see `TheStageAI.AndroidSDK/README.md` — not used by Noa.
