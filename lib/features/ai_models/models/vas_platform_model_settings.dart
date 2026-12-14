import 'dart:io';

import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/ios_hf_revisions.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';

/// Platform-specific Hugging Face branches and SDK identifiers (iOS vs Android).
///
/// Shared HF repo paths live in [ModelConstants]. This class holds only values
/// that differ by platform — e.g. HF branch and `startModel` type/name.
abstract final class VasPlatformModelSettings {
  VasPlatformModelSettings._();

  static bool get isIos => Platform.isIOS;

  static bool get isAndroid => Platform.isAndroid;

  /// Hugging Face revision for this OS. iOS: the commit table in
  /// [IosHfRevisions]. Android: empty — AndroidSDK 0.3+ pins every model to
  /// an exact commit (`ModelRevisions.json`), and passing any revision
  /// overrides that pin.
  static String hfRevision(ModelId id) {
    if (isIos) {
      return IosHfRevisions.forId(id);
    }
    return '';
  }

  /// Silero VAD HF revision (`TheStageAI/silero-vad`).
  /// Always pass this into [ModelConfig] (empty on Android = SDK pin).
  static String get vadRevision => hfRevision(ModelId.vad);

  /// Wake word HF branch (`TheStageAI/wake-word`).
  static String get wakeWordRevision => hfRevision(ModelId.wakeWord);

  /// Whisper HF branch (`TheStageAI/thewhisper-large-v3-turbo`).
  static String get whisperRevision => hfRevision(ModelId.whisper);

  /// Speaker ID HF branch (`TheStageAI/redimnet2`).
  static String get speakerIdRevision => hfRevision(ModelId.speakerId);

  /// Speaker ID runs on CPU on both platforms (ANE rejects depthwise convs).
  static const String speakerIdDevice = 'cpu';

  /// Nemotron-3-Diarization HF revision — iOS pinned commit, Android `main`.
  static String get nemotronDiarizationRevision =>
      hfRevision(ModelId.nemotronDiarization);

  /// Nemotron encoder on the NPU (iOS ANE / Android HTP ctx-bin); its
  /// frontend stays on the CPU.
  static const String nemotronDiarizationDevice = 'npu';

  /// GLiNEREL HF revision, pinned on both platforms: the loaded commit must be
  /// the `model_rev` sent to Narrative (Android has no installed-revision read).
  static String get glinerelRevision => isIos
      ? hfRevision(ModelId.glinerel)
      : ModelConstants.glinerelAndroidRevision;

  /// GLiNEREL on the NPU (iOS ANE / Android HTP).
  static const String glinerelDevice = 'npu';

  /// Voice model revision: on iOS the pin of the picked language's Phonon /
  /// Pocket TTS model ([TtsEngine]); empty on Android (the SDK's own pin).
  static String get ttsRevision => isIos ? TtsEngine.current.revision : '';

  /// MobileCLIP HF branch (`TheStageAI/MobileCLIP2-S0-image-encoder`).
  static String get clipRevision => hfRevision(ModelId.imageEmbedding);

  /// Embedding Gemma HF branch (`TheStageAI/embeddinggemma-300m`).
  static String get gemmaRevision => hfRevision(ModelId.textEmbedding);

  /// LFM2.5-VL HF branch (`TheStageAI/LFM2.5-VL-450M`).
  static String get vlmRevision => hfRevision(ModelId.vlm);

  /// Compatibility alias used by [model_configs.dart].
  static String get vlmEnginesRevision => vlmRevision;

  /// SDK [QlipSdk.startModel] type — iOS `lfm-vl`; Android `lfm2-vl`.
  static String get vlmModelType => isIos ? 'lfm-vl' : 'lfm2-vl';

  /// Silero VAD model type (SDK `startModel` type).
  static String get vadModelType => ModelConstants.vadModelType;

  /// Wake-word model type (SDK `startModel` type).
  static String get wakeWordModelType => ModelConstants.wakeWordModelType;

  /// Whisper model type (SDK `startModel` type).
  static String get whisperModelType => ModelConstants.whisperModelType;

  /// Speaker ID model type (SDK `startModel` type).
  static String get speakerIdModelType => ModelConstants.speakerIdModelType;

  /// MobileCLIP model type (SDK `startModel` type).
  static String get clipModelType => ModelConstants.clipModelType;

  /// Embedding Gemma model type (SDK `startModel` type).
  static String get gemmaEmbedModelType => ModelConstants.gemmaEmbedModelType;

  /// Silero VAD hardware target — CPU on Android (`main` branch), NPU on iOS.
  static String get vadDevice => isAndroid ? 'cpu' : PipelineConfig.vadDevice;

  /// Wake word device from probe — NPU on 8 Gen 2+, CPU on hybrid Android.
  static String get wwDevice => isIos
      ? PipelineConfig.wwDevice
      : OnDeviceAiCapability.resolvedWakeWordDevice;

  /// Part of the Android model prefetch stamp instead of the voice model's
  /// name, which changes with the language. Bump when the Android voice
  /// models change.
  static const String androidTtsTableStamp =
      'android-tts-phonon-pocket-2026-11-20';

  /// SDK [QlipSdk.startModel] type: `phonon` / `pocket-tts`.
  static String get ttsModelType => TtsEngine.current.modelType;

  /// Internal Qlip model slot name (one per language's voice model).
  static String get ttsModelName => TtsEngine.current.modelName;

  /// Hugging Face repo of the voice model.
  static String get ttsEnginesRepo => TtsEngine.current.repo;

  /// On-device `voice_id`: the one Noa voice ([TtsEngine.voice]).
  static String get ttsDefaultVoice => TtsEngine.current.voiceId;

  /// Display label for the on-device voice.
  static String get ttsVoiceDisplayLabel {
    final voiceId = ttsDefaultVoice;
    return voiceId.isEmpty
        ? 'Default'
        : voiceId[0].toUpperCase() + voiceId.substring(1);
  }

  /// Voice startModel config: one model per language, the voice is all it
  /// takes.
  static Map<String, dynamic> get ttsStartConfig => {
    'voice_id': ttsDefaultVoice,
  };

  /// Default Snapdragon NPU perf policy at model load (Android only).
  ///
  /// Live changes use [QlipSdk.setLlmPerfProfile] without reload.
  static const String ttsAndroidPerfProfile = 'balanced';

  /// Per-stream voice [QlipSdk.inferStream] payload.
  ///
  /// Both: `speed_factor` sets the Settings speech speed.
  /// Android: `realtime_gate` on infer.
  /// [output_sample_rate] stays 16 kHz for Halo AEC.
  static Map<String, dynamic> ttsInferInputJson({
    required String text,
    String? voiceId,
  }) {
    return {
      'text': text,
      if (voiceId != null && voiceId.isNotEmpty) 'voice_id': voiceId,
      'output_sample_rate': AecConstants.ttsNativeSampleRate,
      'speed_factor': UserPrefs().onDeviceTtsSpeed,
      if (isAndroid) 'realtime_gate': true,
    };
  }

  /// Smart-turn HF branch (`TheStageAI/smart-turn-v3`) — `main`.
  static String get smartTurnRevision => hfRevision(ModelId.smartTurn);

  /// Smart-turn Flutter `model_type` — `smart-turn` on both OS.
  static const String smartTurnModelType = 'smart-turn';

  /// Smart-turn compute device — CPU on both platforms (hybrid + full).
  static const String smartTurnDevice = 'cpu';

  /// Stamp for prefetch checkpoints when platform-specific HF layout changes.
  static String get platformStamp => isIos ? 'ios' : 'android';
}
