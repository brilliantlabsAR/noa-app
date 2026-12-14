/// Unique identifier for every on-device ML model.
///
/// Add a new value here when introducing a new model, then add its
/// [ModelConfig] entry to [modelConfigs] in `model_configs.dart`.
enum ModelId {
  vad,
  wakeWord,

  /// Neural end-of-turn (`turn_detector` / smart-turn-v3). Optional soft-fail.
  smartTurn,
  tts,
  whisper,
  speakerId,

  /// Nemotron-3-Diarization — memory-note diarization (iOS + Android).
  /// Prefetched like every voice model; connect waits for it after the voice
  /// model (both resident), the Home session load brings it up in the
  /// background.
  /// Not in the Home voice gate lists, so wake-word listening never waits.
  nemotronDiarization,
  vlm,
  imageEmbedding,
  textEmbedding,

  /// GLiNEREL — entities and relations in English captured-speech lines
  /// (`glinerel-v1`, Dev Tools). Started resident in the background after the
  /// voice set, only when its switch is on and the app language is English;
  /// never in a gate list, so listening and connect never wait for it.
  glinerel,
}

/// Models that must be [ModelPhase.ready] before VAS Phase-2 UX may finish
/// (Bluetooth AI loading modal, tutorial `modelDownload` auto-advance).
///
/// Matches LiveKit [VAS_LOAD] in `livekit_room_manager` (VAD → wake word →
/// Whisper → SpeakerId → TTS). [ModelId.vlm] is omitted: it is
/// downloaded then invalidated and is not left in the `ready` phase.
/// VAD + wake word + smart-turn — required for hybrid and full VAS.
const List<ModelId> kVasListeningOnlyModelIds = [
  ModelId.vad,
  ModelId.wakeWord,
  ModelId.smartTurn,
];

/// Adds speaker ID for hybrid/full listening tier.
const List<ModelId> kVasListeningGateModelIds = [
  ...kVasListeningOnlyModelIds,
  ModelId.speakerId,
];

/// Whisper + the voice model — required only for full on-device speech.
const List<ModelId> kVasSpeechGateModelIds = [ModelId.whisper, ModelId.tts];

/// All voice models for full on-device VAS (excludes VLM / CLIP / Gemma).
const List<ModelId> kVasPhase2GateModelIds = [
  ModelId.vad,
  ModelId.wakeWord,
  ModelId.smartTurn,
  ModelId.whisper,
  ModelId.speakerId,
  ModelId.tts,
];

/// Lightweight models that stay resident during first-run compile.
const Set<ModelId> kVasFirstRunKeepResidentIds = {
  ModelId.vad,
  ModelId.wakeWord,
  ModelId.smartTurn,
  ModelId.speakerId,
};

/// Large models unloaded after each session/connect load step (cold and warm)
/// before the next large step (disk cache kept) to avoid OOM.
/// [ModelId.vlm] parks components only ([VlmComponentLifecycle]).
const Set<ModelId> kVasFirstRunUnloadAfterCompileIds = {
  ModelId.whisper,
  ModelId.tts,
  ModelId.vlm,
  ModelId.imageEmbedding,
  ModelId.textEmbedding,
};
