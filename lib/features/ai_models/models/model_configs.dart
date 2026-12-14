import 'dart:collection';

import 'package:noa/features/ai_models/ai_models.dart';

/// Central configuration table for every on-device ML model.
///
/// HF repo paths and model names: [ModelConstants].
/// TTS SDK slot identifiers: [VasPlatformModelSettings].
/// iOS configs pin an HF commit; Android leaves revision empty (SDK 0.3 pin).
/// Android Play AI packs: [PlayAiPackSettings] (`aipack://` + release tag).
///
/// ── How to add a new model ──────────────────────────────────────────────────
/// 1. Add a value to [ModelId].
/// 2. Add constants to [ModelConstants] in `model_constants.dart`.
/// 3. Add a [ModelConfig] entry in [_buildModelConfigs].
/// 4. If Android ships via Play AI packs, map it in [PlayAiPackSettings].
/// 5. Runtime tuning (thresholds, devices) comes from [PipelineConfig].
/// ────────────────────────────────────────────────────────────────────────────
final Map<ModelId, ModelConfig> modelConfigs = _LiveTtsModelConfigs(
  _buildModelConfigs(),
);

/// Every entry is fixed at startup except [ModelId.tts], built on each read:
/// on iOS the voice model follows the language picked in Settings
/// ([TtsEngine], one model per language).
class _LiveTtsModelConfigs extends MapBase<ModelId, ModelConfig> {
  _LiveTtsModelConfigs(this._fixed);

  final Map<ModelId, ModelConfig> _fixed;

  @override
  ModelConfig? operator [](Object? key) =>
      key == ModelId.tts ? _ttsModelConfig() : _fixed[key];

  @override
  Iterable<ModelId> get keys => _fixed.keys;

  @override
  void operator []=(ModelId key, ModelConfig value) =>
      throw UnsupportedError('modelConfigs is read-only');

  @override
  void clear() => throw UnsupportedError('modelConfigs is read-only');

  @override
  ModelConfig? remove(Object? key) =>
      throw UnsupportedError('modelConfigs is read-only');
}

ModelConfig _ttsModelConfig() => ModelConfig(
  modelName: VasPlatformModelSettings.ttsModelName,
  modelType: VasPlatformModelSettings.ttsModelType,
  enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.tts),
  revision: VasPlatformModelSettings.ttsRevision,
  device: PipelineConfig.ttsDevice,
  config: PlayAiPackSettings.mergeStartConfig(
    ModelId.tts,
    VasPlatformModelSettings.ttsStartConfig,
  ),
);

Map<ModelId, ModelConfig> _buildModelConfigs() {
  return {
    ModelId.vad: ModelConfig(
      modelName: ModelConstants.vadModelName,
      modelType: VasPlatformModelSettings.vadModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.vad),
      revision: VasPlatformModelSettings.vadRevision,
      device: VasPlatformModelSettings.vadDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.vad, null),
    ),

    ModelId.wakeWord: ModelConfig(
      modelName: ModelConstants.wakeWordModelName,
      modelType: VasPlatformModelSettings.wakeWordModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.wakeWord),
      revision: VasPlatformModelSettings.wakeWordRevision,
      device: VasPlatformModelSettings.wwDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.wakeWord, null),
    ),

    ModelId.smartTurn: ModelConfig(
      modelName: ModelConstants.smartTurnModelName,
      modelType: VasPlatformModelSettings.smartTurnModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.smartTurn),
      revision: VasPlatformModelSettings.smartTurnRevision,
      device: VasPlatformModelSettings.smartTurnDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.smartTurn, null),
    ),

    ModelId.tts: _ttsModelConfig(),

    ModelId.whisper: ModelConfig(
      modelName: ModelConstants.whisperModelName,
      modelType: VasPlatformModelSettings.whisperModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.whisper),
      revision: VasPlatformModelSettings.whisperRevision,
      devices: {
        'encoder': PipelineConfig.whisperEncoderDevice,
        'decoder': PipelineConfig.whisperDecoderDevice,
      },
      config: PlayAiPackSettings.mergeStartConfig(ModelId.whisper, null),
    ),

    ModelId.speakerId: ModelConfig(
      modelName: ModelConstants.speakerIdModelName,
      modelType: VasPlatformModelSettings.speakerIdModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.speakerId),
      revision: VasPlatformModelSettings.speakerIdRevision,
      device: VasPlatformModelSettings.speakerIdDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.speakerId, null),
    ),

    ModelId.nemotronDiarization: ModelConfig(
      modelName: ModelConstants.nemotronDiarizationModelName,
      modelType: ModelConstants.nemotronDiarizationModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(
        ModelId.nemotronDiarization,
      ),
      revision: VasPlatformModelSettings.nemotronDiarizationRevision,
      device: VasPlatformModelSettings.nemotronDiarizationDevice,
      config: PlayAiPackSettings.mergeStartConfig(
        ModelId.nemotronDiarization,
        null,
      ),
    ),

    ModelId.vlm: ModelConfig(
      modelName: ModelConstants.vlmModelName,
      modelType: VasPlatformModelSettings.vlmModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.vlm),
      revision: VasPlatformModelSettings.vlmEnginesRevision,
      device: PipelineConfig.vlmDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.vlm, null),
    ),

    ModelId.imageEmbedding: ModelConfig(
      modelName: ModelConstants.clipModelName,
      modelType: VasPlatformModelSettings.clipModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.imageEmbedding),
      revision: VasPlatformModelSettings.clipRevision,
      device: PipelineConfig.vlmDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.imageEmbedding, null),
    ),

    ModelId.textEmbedding: ModelConfig(
      modelName: ModelConstants.gemmaEmbedModelName,
      modelType: VasPlatformModelSettings.gemmaEmbedModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.textEmbedding),
      revision: VasPlatformModelSettings.gemmaRevision,
      device: PipelineConfig.vlmDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.textEmbedding, null),
    ),

    ModelId.glinerel: ModelConfig(
      modelName: ModelConstants.glinerelModelName,
      modelType: ModelConstants.glinerelModelType,
      enginesPath: PlayAiPackSettings.enginesPathFor(ModelId.glinerel),
      revision: VasPlatformModelSettings.glinerelRevision,
      device: VasPlatformModelSettings.glinerelDevice,
      config: PlayAiPackSettings.mergeStartConfig(ModelId.glinerel, null),
    ),
  };
}
