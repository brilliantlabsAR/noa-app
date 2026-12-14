import 'dart:async';

import 'package:noa/features/ai_models/models/pipeline_config.dart';

/// Ducking barge-in continuation window (StageAI voice_assistant pattern).
///
/// Armed when wake word / VAD fires during TTS. Caller ducks volume then [arm]s;
/// sustained VAD speech within [PipelineConfig.continuationWindowMs] commits
/// the interruption; otherwise restore TTS volume.
class DuckController {
  DuckController({
    this.frameDuration = const Duration(milliseconds: 32),
    this.requiredSpeechMs = PipelineConfig.continuationMinSpeechMs,
  });

  final Duration frameDuration;

  /// Sustained speech required before [onCommit] (ms).
  final int requiredSpeechMs;

  double get _vadThreshold => PipelineConfig.interruptionVadThreshold;

  Duration get _window =>
      const Duration(milliseconds: PipelineConfig.continuationWindowMs);

  int get _requiredSpeechFrames =>
      (requiredSpeechMs / frameDuration.inMilliseconds).ceil().clamp(1, 1000);

  /// Sustained speech within the window — stop TTS and listen.
  void Function()? onCommit;

  /// Window elapsed without sustained speech — restore TTS volume.
  void Function()? onRestore;

  bool _active = false;
  bool _resolved = false;
  int _speechFrames = 0;
  Timer? _windowTimer;

  bool get isActive => _active;

  /// Wake word / VAD fired during TTS. Re-arm refreshes the window.
  void arm() {
    if (_active) {
      _restartWindowTimer();
      return;
    }
    _active = true;
    _resolved = false;
    _speechFrames = 0;
    _restartWindowTimer();
  }

  void onVadProbability(double prob) {
    if (!_active || _resolved) {
      return;
    }
    if (prob >= _vadThreshold) {
      _speechFrames++;
      if (_speechFrames >= _requiredSpeechFrames) {
        _commit();
      }
    }
  }

  /// TTS ended while ducked — abandon silently.
  void cancel() {
    if (!_active) {
      return;
    }
    _active = false;
    _resolved = true;
    _windowTimer?.cancel();
    _windowTimer = null;
  }

  void reset() {
    cancel();
    _speechFrames = 0;
    _resolved = false;
  }

  void _restartWindowTimer() {
    _windowTimer?.cancel();
    _windowTimer = Timer(_window, _restore);
  }

  void _commit() {
    if (_resolved) {
      return;
    }
    _resolved = true;
    _active = false;
    _windowTimer?.cancel();
    _windowTimer = null;
    onCommit?.call();
  }

  void _restore() {
    if (_resolved) {
      return;
    }
    _resolved = true;
    _active = false;
    _windowTimer = null;
    onRestore?.call();
  }
}
