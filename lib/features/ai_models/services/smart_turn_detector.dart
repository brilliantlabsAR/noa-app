import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/utils/unknown_native_model_error.dart';
import 'package:noa/features/ai_models/services/android_smart_turn_audio_input.dart';
import 'package:noa/features/ai_models/services/ios_smart_turn_audio_input.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// One smart-turn checkpoint (Stage VoiceAgent-shaped).
class SmartTurnVerdict {
  const SmartTurnVerdict({
    required this.aboveThreshold,
    this.probability,
    this.vadFallback = false,
  });

  /// `probability >=` [PipelineConfig.smartTurnEotThreshold].
  final bool aboveThreshold;

  /// Raw model score when available.
  final double? probability;

  /// DNN unavailable / failed — caller should commit like VAD silence.
  final bool vadFallback;

  /// Treat as a "done" candidate (threshold met or VAD fallback).
  bool get isDoneCandidate => aboveThreshold || vadFallback;
}

/// Neural end-of-turn inference (pipecat smart-turn-v3) with VAD-silence fallback.
///
/// **Lifecycle** (`startModel` / `stopModel`) belongs in [ModelRegistry] via
/// [ModelId.smartTurn] — this class is **infer-only**.
///
/// Packing is platform-specific (no encoding retry):
/// Android [AndroidSmartTurnAudioInput], iOS [IosSmartTurnAudioInput].
abstract final class SmartTurnDetector {
  SmartTurnDetector._();

  static final _log = Logger('SmartTurnDetector');

  /// True when registry reports ready.
  static bool isDnnAvailable({required bool modelReady}) => modelReady;

  /// Build flag.
  static bool get isEnabled => PipelineConfig.smartTurnEnabled;

  /// Opt into `configure_turns(manual)` / `commit_turn` only when DNN is
  /// ready; otherwise hybrid stays on server automatic endpointing.
  static bool isReadyForManualEndpointing({required bool modelReady}) =>
      isEnabled && isDnnAvailable(modelReady: modelReady);

  /// Returns true when the user turn should commit (transcribe / re-arm).
  static Future<bool> shouldCommitEndOfTurn(
    List<double> pcm16k, {
    required bool modelReady,
  }) async {
    final verdict = await evaluateEndOfTurn(pcm16k, modelReady: modelReady);
    return verdict.isDoneCandidate;
  }

  /// Stage-shaped checkpoint: threshold hit + raw probability (or VAD fallback).
  static Future<SmartTurnVerdict> evaluateEndOfTurn(
    List<double> pcm16k, {
    required bool modelReady,
  }) async {
    if (!isEnabled || !isDnnAvailable(modelReady: modelReady)) {
      return const SmartTurnVerdict(aboveThreshold: true, vadFallback: true);
    }
    if (pcm16k.isEmpty) {
      return const SmartTurnVerdict(aboveThreshold: true, vadFallback: true);
    }
    try {
      final window = _tailWindow(pcm16k, PipelineConfig.smartTurnWindowSamples);
      final packerId = Platform.isAndroid
          ? AndroidSmartTurnAudioInput.packerId
          : IosSmartTurnAudioInput.packerId;
      final audio = Platform.isAndroid
          ? AndroidSmartTurnAudioInput.pack(window)
          : IosSmartTurnAudioInput.pack(window);
      final out = await QlipSdk.infer(
        modelName: ModelConstants.smartTurnModelName,
        inputJson: {'audio': audio},
      );
      final prob = _readProbability(out);
      if (prob == null) {
        _log.warning(
          'smart-turn missing probability packer=$packerId '
          'keys=${out.isEmpty ? '[]' : out.first.keys.toList()} '
          '— HOLD until reeval / max silence',
        );
        return const SmartTurnVerdict(aboveThreshold: false);
      }
      final above = prob >= PipelineConfig.smartTurnEotThreshold;
      _log.info(
        'smart-turn p=${prob.toStringAsFixed(3)} '
        'threshold=${PipelineConfig.smartTurnEotThreshold} '
        'above=$above pcm=${window.length} packer=$packerId',
      );
      return SmartTurnVerdict(aboveThreshold: above, probability: prob);
    } catch (e, st) {
      _log.warning(
        'smart-turn infer failed — HOLD until reeval / max silence: $e\n$st',
      );
      scheduleUnknownNativeRecover(e, fallbackId: ModelId.smartTurn);
      return const SmartTurnVerdict(aboveThreshold: false);
    }
  }

  static double? _readProbability(List<Map<String, dynamic>> out) {
    if (out.isEmpty) {
      return null;
    }
    final row = out.first;
    final raw =
        row['probability'] ?? row['prob'] ?? row['end_of_turn'] ?? row['eot'];
    if (raw is num) {
      return raw.toDouble();
    }
    return null;
  }

  static List<double> _tailWindow(List<double> pcm, int maxSamples) {
    if (pcm.length <= maxSamples) {
      return pcm;
    }
    return pcm.sublist(pcm.length - maxSamples);
  }

  /// Test / session reset.
  static void resetForTests() {}
}
