import 'dart:math' as math;

import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Adaptive AC-RMS step-up over a TTS-leak baseline (Dev Tools).
///
/// Two bars over Noa's echo: the EMA step (1.25x the leak average, or the
/// speech margin above it) and the echo peak (the loudest recent echo
/// syllable times [peakRatio]). A frame must clear both, so a user only
/// needs to be a bit louder than Noa's loudest syllable, and a loud
/// syllable of Noa's own cannot pass as a barge.
class AdaptiveRmsStepGate {
  AdaptiveRmsStepGate({
    this.staticFloor = PipelineConfig.interruptionRmsEnergyThreshold,
    this.ratio = PipelineConfig.adaptiveRmsStepRatio,
    this.maxGate = PipelineConfig.adaptiveRmsStepMaxGate,
    this.speechMargin = PipelineConfig.adaptiveRmsSpeechMargin,
    this.tauMs = PipelineConfig.adaptiveRmsStepTauMs,
    this.frameMs = PipelineConfig.vadFrameMs,
    this.peakRatio = PipelineConfig.adaptiveRmsPeakRatio,
    this.peakHalfLifeMs = PipelineConfig.adaptiveRmsPeakHalfLifeMs,
    this.peakMaxGate = PipelineConfig.adaptiveRmsPeakMaxGate,
  });

  final double staticFloor;
  final double ratio;
  final double maxGate;
  final double speechMargin;
  final int tauMs;
  final int frameMs;
  final double peakRatio;
  final int peakHalfLifeMs;
  final double peakMaxGate;

  double? _baseline;
  double? _peak;

  double? get baseline => _baseline;

  /// Loudest recent echo frame (decaying), or null before any echo.
  double? get echoPeak => _peak;

  /// Bar from the echo peak alone (0 before any echo).
  double get peakGate {
    final p = _peak;
    if (p == null) {
      return 0;
    }
    final stepped = p * peakRatio;
    return stepped > peakMaxGate ? peakMaxGate : stepped;
  }

  double get effectiveGate {
    final b = _baseline;
    if (b == null) {
      return staticFloor;
    }
    final stepped = b * ratio;
    final capped = stepped > maxGate ? maxGate : stepped;
    if (capped < staticFloor) {
      return math.max(staticFloor, peakGate);
    }
    return math.max(capped, peakGate);
  }

  void reset() {
    _baseline = null;
    _peak = null;
  }

  double observe({required double rms, required bool updateBaseline}) {
    if (updateBaseline) {
      final current = _baseline;
      if (current == null) {
        _baseline = rms;
      } else {
        final tau = tauMs < 1 ? 1 : tauMs;
        final alpha = (frameMs / tau).clamp(0.0, 1.0);
        _baseline = current + alpha * (rms - current);
      }
      final peak = _peak;
      if (peak == null) {
        _peak = rms;
      } else {
        final halfLife = peakHalfLifeMs < 1 ? 1 : peakHalfLifeMs;
        final decayed = peak * math.pow(0.5, frameMs / halfLife);
        _peak = rms > decayed ? rms : decayed;
      }
    }
    return effectiveGate;
  }

  bool passesRms(double rms) {
    if (rms < staticFloor) {
      return false;
    }
    if (rms < peakGate) {
      return false;
    }
    if (rms >= effectiveGate) {
      return true;
    }
    final b = _baseline;
    if (b != null && rms >= b + speechMargin) {
      return true;
    }
    return false;
  }
}
