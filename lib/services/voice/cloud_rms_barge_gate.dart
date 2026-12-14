import 'dart:typed_data';

import 'package:noa/core/utils/audio_rms.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/services/voice/adaptive_rms_step_gate.dart';

/// Sustained AC-RMS barge-in gate for the moments the local VAD is not
/// running (VAS phase outside listening / conversing). No VAD / SID.
class CloudRmsBargeGate {
  int _speechSamples = 0;
  final AdaptiveRmsStepGate _adaptiveGate = AdaptiveRmsStepGate();

  double lastGate = PipelineConfig.interruptionRmsEnergyThreshold;
  double? lastBaseline;

  static int get confirmSamples {
    const ms = PipelineConfig.hybridInterruptionMinSpeechMs;
    return (ms * 16).clamp(1, 160000);
  }

  void reset() {
    _speechSamples = 0;
    _adaptiveGate.reset();
    lastGate = PipelineConfig.interruptionRmsEnergyThreshold;
    lastBaseline = null;
  }

  void clearSpeechProgress() {
    _speechSamples = 0;
  }

  bool observePcm16Le(
    Uint8List pcm16Le, {
    double threshold = PipelineConfig.interruptionRmsEnergyThreshold,
  }) {
    final count = pcm16Le.lengthInBytes ~/ 2;
    if (count == 0) {
      return false;
    }
    final view = ByteData.sublistView(pcm16Le, 0, count * 2);
    final samples = List<double>.filled(count, 0);
    for (var i = 0; i < count; i++) {
      samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    final rms = audioRmsEnergyAc(samples);
    final allowed = _rmsAllowed(rms: rms, threshold: threshold);
    if (allowed) {
      _speechSamples += count;
      if (_speechSamples >= confirmSamples) {
        _speechSamples = 0;
        return true;
      }
      return false;
    }
    if (_speechSamples > 0) {
      _speechSamples = 0;
    }
    return false;
  }

  bool _rmsAllowed({required double rms, required double threshold}) {
    final updateBaseline = _speechSamples == 0;
    lastGate = _adaptiveGate.observe(rms: rms, updateBaseline: updateBaseline);
    lastBaseline = _adaptiveGate.baseline;
    return rms >= threshold && _adaptiveGate.passesRms(rms);
  }
}
