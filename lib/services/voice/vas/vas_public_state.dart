/// Public VAS phase/state — shared by VoiceActivityService and consumers.
library;

enum VoiceActivityPhase {
  /// Service not started / models not loaded.
  inactive,

  /// Loading and downloading models.
  loading,

  /// Models loaded into memory, ready to start.
  ready,

  /// Actively listening: VAD → WakeWord pipeline running.
  listening,

  /// User said the wake word — LiveKit conversing state active.
  conversing,

  /// Fatal error — call [start] again to retry.
  error,
}

class VoiceActivityState {
  const VoiceActivityState({
    this.phase = VoiceActivityPhase.inactive,
    this.loadProgress = 0.0,
    this.loadingModel = '',
    this.errorMessage,
    this.speechOnsetConfirmed = false,
    this.deviceStandbyPaused = false,
  });

  final VoiceActivityPhase phase;
  final double loadProgress;
  final String loadingModel;
  final String? errorMessage;

  /// VAD confirmed speech while capturing — scoring wake word.
  /// VLM/Gemma must yield immediately; VAD + WW stay running.
  final bool speechOnsetConfirmed;

  /// Halo voice-idle standby — VAS inference paused, NPU free for VLM.
  final bool deviceStandbyPaused;

  bool get isActive =>
      phase != VoiceActivityPhase.inactive &&
      phase != VoiceActivityPhase.loading &&
      phase != VoiceActivityPhase.ready &&
      phase != VoiceActivityPhase.error;

  VoiceActivityState copyWith({
    VoiceActivityPhase? phase,
    double? loadProgress,
    String? loadingModel,
    String? errorMessage,
    bool? speechOnsetConfirmed,
    bool? deviceStandbyPaused,
    bool clearError = false,
  }) {
    return VoiceActivityState(
      phase: phase ?? this.phase,
      loadProgress: loadProgress ?? this.loadProgress,
      loadingModel: loadingModel ?? this.loadingModel,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      speechOnsetConfirmed: speechOnsetConfirmed ?? this.speechOnsetConfirmed,
      deviceStandbyPaused: deviceStandbyPaused ?? this.deviceStandbyPaused,
    );
  }
}
