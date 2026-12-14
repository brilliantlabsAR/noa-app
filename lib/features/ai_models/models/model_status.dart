/// Load phase for a single model.
enum ModelPhase {
  /// Not started — [ModelRegistryNotifier.ensureReady] has not been called yet.
  idle,

  /// Downloading / initialising.
  loading,

  /// In memory and ready for inference.
  ready,

  /// Load failed — [ModelStatus.errorMessage] contains the reason.
  error,
}

/// Fine-grained activity while a model is not idle/ready.
///
/// Set **only** by [ModelRegistryNotifier] at known transition points so the
/// connect UI never invents stages (avoids download/compile/ready races).
enum ModelActivity {
  /// No in-flight work (idle / ready / generic).
  none,

  /// Network artifact fetch in progress.
  downloading,

  /// Archive extract after download (iOS SDK `unpacking`).
  unpacking,

  /// Per-engine prep before CoreML compile (iOS SDK `preparing`).
  preparing,

  /// Native startModel / engine compile after bytes are present.
  ///
  /// Used on iOS (CoreML/ANE). Android QNN start rarely emits this; the UI
  /// should show [loading] instead so connect does not look stuck on compile.
  compiling,

  /// Play AI pack parked until an unmetered network is available (Android).
  waitingForWifi,

  /// Play AI pack parked until the user approves a large cellular download.
  waitingForConfirmation,

  /// Apple Background Assets parked while the device is offline.
  waitingForNetwork,

  /// Apple Background Assets cancelled a stalled transfer and is re-requesting.
  retrying,

  /// Resident load from disk (no network).
  loading,

  /// Post-load warm-up inference (TTS only today).
  warmingUp,

  /// stopModel / component unload in flight.
  unloading,
}

/// Immutable snapshot of a single model's load state.
class ModelStatus {
  const ModelStatus({
    this.phase = ModelPhase.idle,
    this.progress = 0.0,
    this.activity = ModelActivity.none,
    this.engineIndex,
    this.engineCount,
    this.downloadedBytes,
    this.totalBytes,
    this.errorMessage,
  });

  final ModelPhase phase;

  /// Download / init progress in [0, 1]. Only meaningful while [phase] is
  /// [ModelPhase.loading] and [activity] is [ModelActivity.downloading].
  final double progress;

  /// Truthful sub-stage owned by the registry — UI reads this; never guesses.
  final ModelActivity activity;

  /// 1-based engine being worked on (iOS SDK), when [engineCount] is set.
  final int? engineIndex;

  /// Total engines in this start (iOS SDK), when the phase is per-engine.
  final int? engineCount;

  /// Bytes fetched so far, when the SDK reports them.
  final int? downloadedBytes;

  /// Total bytes for this fetch, when the source reported a length.
  final int? totalBytes;

  final String? errorMessage;

  bool get isReady => phase == ModelPhase.ready;
  bool get isLoading => phase == ModelPhase.loading;
  bool get hasError => phase == ModelPhase.error;

  ModelStatus copyWith({
    ModelPhase? phase,
    double? progress,
    ModelActivity? activity,
    int? engineIndex,
    int? engineCount,
    int? downloadedBytes,
    int? totalBytes,
    String? errorMessage,
    bool clearError = false,
    bool clearEngineCounters = false,
    bool clearBytes = false,
  }) => ModelStatus(
    phase: phase ?? this.phase,
    progress: progress ?? this.progress,
    activity: activity ?? this.activity,
    engineIndex: clearEngineCounters ? null : (engineIndex ?? this.engineIndex),
    engineCount: clearEngineCounters ? null : (engineCount ?? this.engineCount),
    downloadedBytes: clearBytes
        ? null
        : (downloadedBytes ?? this.downloadedBytes),
    totalBytes: clearBytes ? null : (totalBytes ?? this.totalBytes),
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );

  @override
  String toString() =>
      'ModelStatus(phase: $phase, activity: $activity, '
      'progress: ${progress.toStringAsFixed(2)}'
      '${engineCount != null ? ", engine: $engineIndex/$engineCount" : ""}'
      '${totalBytes != null ? ", bytes: $downloadedBytes/$totalBytes" : ""}'
      '${errorMessage != null ? ", error: $errorMessage" : ""})';
}
