import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';

/// Stable stamp for prefetch checkpoints — bump when HF revisions, presets,
/// or on-disk artifact layout changes (even if e.g. whisper revision stays the same).
String currentModelPrefetchRevisionStamp() {
  String rev(ModelId id) => modelConfigs[id]!.revision ?? 'main';

  return [
    VasPlatformModelSettings.platformStamp,
    modelConfigs[ModelId.vad]!.modelName,
    rev(ModelId.vad),
    modelConfigs[ModelId.wakeWord]!.modelName,
    rev(ModelId.wakeWord),
    modelConfigs[ModelId.smartTurn]!.modelName,
    rev(ModelId.smartTurn),
    modelConfigs[ModelId.whisper]!.modelName,
    rev(ModelId.whisper),
    modelConfigs[ModelId.speakerId]!.modelName,
    rev(ModelId.speakerId),
    modelConfigs[ModelId.nemotronDiarization]!.modelName,
    rev(ModelId.nemotronDiarization),
    // The voice model changes with the picked language (on iOS and
    // Android), so the stamp names the engine table
    // instead (a language switch must not mark every model as missing).
    if (VasPlatformModelSettings.isIos)
      TtsEngine.tableStamp
    else
      VasPlatformModelSettings.androidTtsTableStamp,
    PipelineConfig.ttsLanguage,
    modelConfigs[ModelId.vlm]!.modelName,
    modelConfigs[ModelId.vlm]!.modelType,
    modelConfigs[ModelId.imageEmbedding]!.modelName,
    modelConfigs[ModelId.imageEmbedding]!.modelType,
    rev(ModelId.imageEmbedding),
    modelConfigs[ModelId.textEmbedding]!.modelName,
    modelConfigs[ModelId.textEmbedding]!.modelType,
    rev(ModelId.textEmbedding),
    // Manual bump: clears prefetch checkpoints on app upgrade / Testers retest when
    // HF files change under the same branch. Fresh installs prefetch anyway.
    'vlm-lfm25-caption-2026-06',
    'vlm-scene-gates-2026-07',
    'vision-default-caption-clip-gemma-2026-07',
    'gemma-clip-android-2026-07',
    'vlm-android-lfm2-vl-gen2-2026-07',
    'ww-v3-2026-07',
    'speaker-id-redimnet2-2026-07',
    'tts-16khz-unified-2026-07',
    'aipack-sdk-0.2',
    'smart-turn-v3-hf-main-2026-08',
    'tts-android-rev-develop-2026-08',
    'whisper-engine-sparse-2026-09',
    // NeuTTS iOS `bril_lora` zip re-uploaded 2026-09-10 (new Bril LoRA).
    'tts-bril-lora-2026-09-10',
    // Legacy speaker-segmentation removed; Nemotron on Android (Play pack).
    'nemotron-android-2026-09-30',
    UserPrefs().vlmPipelineTier.name,
  ].join('|');
}
