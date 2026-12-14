/// Immutable configuration for a single on-device ML model.
///
/// All values are constants resolved at compile time; nothing is read from
/// environment or network here — that is the registry's responsibility.
class ModelConfig {
  const ModelConfig({
    required this.modelName,
    required this.modelType,
    required this.enginesPath,
    this.revision,
    this.config,
    this.device,
    this.devices,
  });

  /// Internal name passed to [QlipSdk] for inference calls (e.g. `'silero_vad'`).
  final String modelName;

  /// Model type string expected by [QlipSdk.startModel] (e.g. `'silero-vad'`).
  final String modelType;

  /// Path the SDK uses to locate / download the engine.
  ///
  /// On iOS/macOS this is typically a HuggingFace-style repo
  /// (e.g. `'TheStageAI/silero-vad'`). On Android it may be an
  /// `aipack://` URI resolved via Play AI packs ([PlayAiPackSettings]).
  final String enginesPath;

  /// HF revision: a full commit on iOS ([IosHfRevisions]); empty on Android,
  /// where the SDK pins each model and any revision overrides that pin.
  final String? revision;

  /// Model-specific config passed to [QlipSdk.startModel]
  /// (e.g. `{'voice_id': 'azelma'}` for TTS).
  final Map<String, dynamic>? config;

  /// Hardware placement for single-component models (e.g. `'npu'`).
  final String? device;

  /// Hardware placement for multi-component models (e.g. `{'encoder': 'npu', 'decoder': 'gpu'}`).
  final Map<String, String>? devices;
}
