class ModelConstants {
  ModelConstants._();

  // ── HuggingFace org prefix ────────────────────────────────────
  static const String orgPrefix = 'TheStageAI';

  // ── VAD (Voice Activity Detection) ────────────────────────────
  // Android pack id. iOS start type: [VasPlatformModelSettings.vadModelType].
  static const String vadModelName = 'silero_vad';
  static const String vadModelType = 'silero-vad';
  static const String vadEnginesPath = '$orgPrefix/silero-vad';

  // ── Wake Word ("Hey Noa") ─────────────────────────────────────
  // Android pack id. iOS: [VasPlatformModelSettings.wakeWordModelType].
  static const String wakeWordModelName = 'wake_word';
  static const String wakeWordModelType = 'wake-word';
  static const String wakeWordEnginesPath = '$orgPrefix/wake-word';

  // ── Whisper (Speech-to-Text) ──────────────────────────────────
  // Android pack id. iOS: [VasPlatformModelSettings.whisperModelType] (`whisper`).
  static const String whisperModelName = 'whisper';
  static const String whisperModelType = 'whisper';
  static const String whisperEnginesPath =
      '$orgPrefix/thewhisper-large-v3-turbo';

  // ── Speaker ID (ReDimNet2) ────────────────────────────────────
  // Android pack id. iOS: [VasPlatformModelSettings.speakerIdModelType].
  static const String speakerIdModelName = 'speaker_id';
  static const String speakerIdModelType = 'speaker-id';
  static const String speakerIdEnginesPath = '$orgPrefix/redimnet2';

  // ── Nemotron-3-Diarization (memory-note diarization) ──────────
  // Apple pack id = model type; Android Play pack in [PlayAiPackSettings].
  // Driven by the `nemotron-multispeaker` pipeline.
  static const String nemotronDiarizationModelName = 'nemotron_diarization';
  static const String nemotronDiarizationModelType = 'nemotron-diarization';
  static const String nemotronDiarizationEnginesPath =
      '$orgPrefix/Nemotron-3-Diarization';

  // ── GLiNEREL (captured-speech entities + relations) ───────────
  // Hugging Face only on both platforms (no Play / Apple pack).
  static const String glinerelModelName = 'glinerel';
  static const String glinerelModelType = 'glinerel';
  static const String glinerelEnginesPath = '$orgPrefix/GLiNEREL-72m';

  // Pinned on BOTH platforms (Android too, unlike the other models): the
  // short commit is sent as `model_rev`, which Narrative stores as sent.
  // Android 97796e04 (AndroidSDK 0.7.2) adds the Pixel 10 google_tensor_g5
  // bundle; its Snapdragon hexrt bundle is the same bytes as 4a87f6cc.
  static const String glinerelIosRevision =
      'a9e63d69c66f739cc0f2fbc0827407e9b26a0280';
  static const String glinerelAndroidRevision =
      '97796e046e5ef081e8c4955fc66e2a130b500124';

  // ── LFM2.5-VL (on-device captioning) ──────────────────────────
  // Platform start type: [VasPlatformModelSettings.vlmModelType]
  // (`lfm-vl` iOS, `lfm2-vl` Android). Slot name stays `vlm` on both.
  static const String vlmModelName = 'vlm';
  static const String vlmModelType = 'lfm-vl';
  static const String vlmEnginesPath = '$orgPrefix/LFM2.5-VL-450M';

  // ── MobileCLIP2 (image scene gate) ────────────────────────────
  // Android pack id. iOS: [VasPlatformModelSettings.clipModelType].
  static const String clipModelName = 'clip';
  static const String clipModelType = 'mobile-clip-image';
  static const String clipEnginesPath =
      '$orgPrefix/MobileCLIP2-S0-image-encoder';

  // ── Embedding Gemma (caption text gate) ───────────────────────
  // Android pack id. iOS: [VasPlatformModelSettings.gemmaEmbedModelType].
  static const String gemmaEmbedModelName = 'gemma_embed';
  static const String gemmaEmbedModelType = 'embedding-gemma';
  static const String gemmaEmbedEnginesPath = '$orgPrefix/embeddinggemma-300m';

  /// Vector length Narrative accepts for a client-provided embedding; any
  /// other length is sent caption-only (server embeds).
  static const int gemmaEmbedDim = 768;

  // ── Smart-turn (neural end-of-turn) ───────────────────────────
  // SDK start type differs by platform — see [VasPlatformModelSettings].
  static const String smartTurnModelName = 'turn_detector';
  static const String smartTurnEnginesPath = '$orgPrefix/smart-turn-v3';
}
