import 'dart:io';

import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';

/// Google Play AI pack paths and startModel config for Android.
///
/// iOS keeps Hugging Face / Apple Background Assets — this helper is a no-op
/// there. [releaseTagFor] must match the staged zips under
/// `Models/Noa-Android/versions/v<N>/play_assets` (v2–v5), which are built from
/// AndroidSDK `ModelRevisions.json` (same bytes as the HF fallback's pin).
/// Bump a model's tag only when its bytes change on a build that already
/// shipped. From SDK 0.3 a load keeps serving the old staged copy and
/// reports a `tag` update; [ModelUpdateService] takes it.
abstract final class PlayAiPackSettings {
  PlayAiPackSettings._();

  /// Packs rebuilt 2026-10-24 from AndroidSDK 0.3.0 `ModelRevisions.json`
  /// and unchanged since (VAD, Smart Turn, speaker ID).
  static const String releaseTag = 'sdk-0.3';

  /// AndroidSDK 0.6.0 moved these from one build per SoC to TheStage's
  /// `hexrt` runtime: new bytes, so each pack gets its own tag (staged in v4).
  /// Wake word and CLIP keep a `cpu` bundle for `#group_other`.
  static const String wakeWordReleaseTag = 'wake-word-f5e45a9a';
  static const String nemotronReleaseTag = 'nemotron-3a954c89';

  /// MobileCLIP2: the AndroidSDK 0.7.2 pin 3095ca1d (staged in v6). Its
  /// `#group_tensor_g5` folder is the Pixel 10 NPU bundle (was `cpu`); the
  /// hexrt and cpu bytes are the same as a976c173.
  static const String clipReleaseTag = 'mobile-clip-3095ca1d';

  /// EmbeddingGemma 300m (not EmbeddingGemma 2): same model, one `hexrt`
  /// bundle at the 0.6.0 pin 4c6f7f76.
  static const String textEmbeddingReleaseTag = 'embedding-gemma-4c6f7f76';

  /// Phonon pack (English voice on Android): the AndroidSDK 0.5.1 pin
  /// da8ec7f5 of `TheStageAI/phonon-31m-en`, one `hexrt` bundle for every
  /// supported Snapdragon.
  static const String phononReleaseTag = 'phonon-31m-en-da8ec7f5';

  /// Whisper pack: the AndroidSDK 0.7.0 pin 1d59d418 of
  /// `TheStageAI/thewhisper-large-v3-turbo` (TheWhisper v3), one `hexrt`
  /// bundle (staged in v5; was ca7aeea2).
  static const String whisperReleaseTag = 'whisper-1d59d418';

  /// LFM-VL pack: the AndroidSDK 0.5.1 pin a75b7379 of
  /// `TheStageAI/LFM2.5-VL-450M`, one `hexrt` bundle (was ec68133b per SoC).
  static const String vlmReleaseTag = 'lfm-vl-a75b7379';

  /// `aipack_release_tag` for [id].
  static String releaseTagFor(ModelId id) {
    return switch (id) {
      ModelId.tts => phononReleaseTag,
      ModelId.whisper => whisperReleaseTag,
      ModelId.vlm => vlmReleaseTag,
      ModelId.wakeWord => wakeWordReleaseTag,
      ModelId.nemotronDiarization => nemotronReleaseTag,
      ModelId.imageEmbedding => clipReleaseTag,
      ModelId.textEmbedding => textEmbeddingReleaseTag,
      _ => releaseTag,
    };
  }

  /// How long a parked Play fetch (Wi-Fi / cellular confirm) may sit before
  /// the SDK fails over to [aipack_fallback_repo]. Matches the Android SDK
  /// default so native failover wins over Noa's stall watchdog.
  static const int parkGraceMs = 45000;

  static bool get isEnabled => Platform.isAndroid;

  /// Play pack module name (without `aipack://`), or null if unused.
  static String? packNameFor(ModelId id) {
    return switch (id) {
      ModelId.vad => 'thestageai_models_vad',
      ModelId.wakeWord => 'thestageai_models_wake_word',
      ModelId.smartTurn => 'thestageai_models_smart_turn',
      ModelId.speakerId => 'thestageai_models_speaker_id',
      ModelId.whisper => 'thestageai_models_whisper',
      // Phonon (English) ships as a pack; Pocket TTS (the other languages)
      // comes from Hugging Face when the language is picked.
      ModelId.tts =>
        TtsEngine.current.family == TtsFamily.phonon
            ? 'thestageai_models_phonon'
            : null,
      ModelId.nemotronDiarization => 'thestageai_models_nemotron_diarization',
      ModelId.vlm => 'thestageai_models_lfm_vl',
      ModelId.imageEmbedding => 'thestageai_models_mobile_clip',
      ModelId.textEmbedding => 'thestageai_models_embedding_gemma',
      // No Play pack yet: Hugging Face only.
      ModelId.glinerel => null,
    };
  }

  /// Hugging Face repo id (`org/name`) used for size estimates and fallback.
  static String hfRepoFor(ModelId id) {
    return switch (id) {
      ModelId.vad => ModelConstants.vadEnginesPath,
      ModelId.wakeWord => ModelConstants.wakeWordEnginesPath,
      ModelId.smartTurn => ModelConstants.smartTurnEnginesPath,
      ModelId.speakerId => ModelConstants.speakerIdEnginesPath,
      ModelId.whisper => ModelConstants.whisperEnginesPath,
      // The picked language's voice model (Phonon or Pocket TTS).
      ModelId.tts => VasPlatformModelSettings.ttsEnginesRepo,
      ModelId.nemotronDiarization =>
        ModelConstants.nemotronDiarizationEnginesPath,
      ModelId.vlm => ModelConstants.vlmEnginesPath,
      ModelId.imageEmbedding => ModelConstants.clipEnginesPath,
      ModelId.textEmbedding => ModelConstants.gemmaEmbedEnginesPath,
      ModelId.glinerel => ModelConstants.glinerelEnginesPath,
    };
  }

  /// `enginesPath` passed to [QlipSdk.startModel].
  static String enginesPathFor(ModelId id) {
    if (!isEnabled) {
      return hfRepoFor(id);
    }
    final pack = packNameFor(id);
    if (pack == null) {
      return hfRepoFor(id);
    }
    return 'aipack://$pack';
  }

  /// Extra startModel config keys for AI packs (empty on iOS).
  static Map<String, dynamic> startConfigExtras(ModelId id) {
    if (!isEnabled) {
      return const {};
    }
    final pack = packNameFor(id);
    if (pack == null) {
      return const {};
    }
    return {
      'aipack_release_tag': releaseTagFor(id),
      // The fallback resolves the SDK's pin for this repo (no revision: one
      // would override it), so both routes serve identical bytes.
      'aipack_fallback_repo': hfRepoFor(id),
      'aipack_park_grace_ms': parkGraceMs,
      // on-demand recommended default; install-time packs ignore keep/fallback
      'aipack_keep_pack': false,
    };
  }

  /// Merge model-specific config with AI-pack extras (pack keys win on clash).
  static Map<String, dynamic>? mergeStartConfig(
    ModelId id,
    Map<String, dynamic>? base,
  ) {
    final extras = startConfigExtras(id);
    if (extras.isEmpty) {
      return base;
    }
    return {...?base, ...extras};
  }
}
