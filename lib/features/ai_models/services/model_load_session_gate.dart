import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/ai_models/models/model_id.dart';

/// Models that must stay [ModelPhase.ready] during LiveKit connect load.
const Set<ModelId> kVasSessionModelIds = {
  ModelId.vad,
  ModelId.wakeWord,
  ModelId.whisper,
  ModelId.tts,
};

/// Priority for VAS model load operations — higher priority interrupts lower.
enum ModelLoadPriority { prefetch, session, connect }

/// Serializes concurrent VAS model loads via priority-aware depth counters.
/// Lower-priority [VasModelLoadSequence] runs poll [shouldAbort] and yield
/// at step boundaries when a higher-priority load becomes active.
final modelLoadSessionGateProvider = Provider<ModelLoadSessionGate>(
  (ref) => ModelLoadSessionGate(),
);

class ModelLoadSessionGate {
  int _connectLoadDepth = 0;
  int _sessionLoadDepth = 0;
  int _vlmCaptionDepth = 0;

  /// One-shot callbacks fired when the last connect load ends.
  /// Used by [VasSessionModelCoordinator] to re-enqueue after connect.
  final List<void Function()> _onConnectRelease = [];

  bool get isConnectLoadActive => _connectLoadDepth > 0;

  bool get isSessionLoadActive => _sessionLoadDepth > 0;

  /// Returns true if [myPriority] should abort at its next step boundary.
  bool shouldAbort(ModelLoadPriority myPriority) {
    switch (myPriority) {
      case ModelLoadPriority.prefetch:
        return isConnectLoadActive || isSessionLoadActive;
      case ModelLoadPriority.session:
        return isConnectLoadActive;
      case ModelLoadPriority.connect:
        return false;
    }
  }

  /// One-shot callback fired when connect load depth drops to zero.
  void onConnectRelease(void Function() callback) {
    _onConnectRelease.add(callback);
  }

  void beginConnectLoad() {
    _connectLoadDepth++;
  }

  void endConnectLoad() {
    if (_connectLoadDepth > 0) {
      _connectLoadDepth--;
    }
    if (_connectLoadDepth == 0) {
      _notifyConnectRelease();
    }
  }

  void _notifyConnectRelease() {
    final callbacks = List<void Function()>.from(_onConnectRelease);
    _onConnectRelease.clear();
    for (final cb in callbacks) {
      cb();
    }
  }

  void beginSessionLoad() {
    _sessionLoadDepth++;
  }

  void endSessionLoad() {
    if (_sessionLoadDepth > 0) {
      _sessionLoadDepth--;
    }
  }

  bool blocksPrefetchInvalidate(ModelId id) {
    if (!kVasSessionModelIds.contains(id)) {
      return false;
    }
    return isConnectLoadActive || isSessionLoadActive;
  }

  /// True while [VisionLanguageService] is captioning a queued frame.
  bool get isVlmCaptionActive => _vlmCaptionDepth > 0;

  void beginVlmCaption() {
    _vlmCaptionDepth++;
  }

  void endVlmCaption() {
    if (_vlmCaptionDepth > 0) {
      _vlmCaptionDepth--;
    }
  }

  /// Blocks warm-cache / manual [ModelRegistry.stopAndResetModel] for VLM while
  /// a caption is in flight or connect/session load is active.
  bool blocksVlmInvalidate() {
    return isVlmCaptionActive || isConnectLoadActive || isSessionLoadActive;
  }
}
