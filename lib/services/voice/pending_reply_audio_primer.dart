import 'dart:async';

/// Phone/glassless: prime WebRTC playout after agent transcript, before speaking
/// attr (no soft-speak UI). Generation token cancels in-flight primes.
class PendingReplyAudioPrimer {
  PendingReplyAudioPrimer({
    this.maxAttempts = 10,
    this.retryInterval = const Duration(milliseconds: 1500),
  });

  final int maxAttempts;
  final Duration retryInterval;

  Timer? _timer;
  int _attempts = 0;
  int _generation = 0;
  bool _primeInFlight = false;

  int get attempts => _attempts;
  bool get isArmed => _timer?.isActive == true || _primeInFlight;

  /// Cancel timers and invalidate any in-flight [runPrime] callbacks.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _attempts = 0;
    _generation++;
    _primeInFlight = false;
  }

  void dispose() {
    cancel();
  }

  /// Start (or restart) priming for a newly latched transcript.
  void start({
    required bool Function() isLatchActive,
    required String? Function() agentState,
    required bool Function() heardAudible,
    required Future<void> Function() primeOnce,
    required void Function(String reason) onShouldClearLatch,
    required void Function(String message) logInfo,
    required void Function(String message) logWarning,
  }) {
    cancel();
    final gen = _generation;
    unawaited(
      _runPrimeCycle(
        generation: gen,
        isLatchActive: isLatchActive,
        agentState: agentState,
        heardAudible: heardAudible,
        primeOnce: primeOnce,
        onShouldClearLatch: onShouldClearLatch,
        logInfo: logInfo,
        logWarning: logWarning,
        fromWatchdog: false,
      ),
    );
  }

  /// Agent attr reached speaking — stop retrying.
  void onAgentSpeaking() {
    _timer?.cancel();
    _timer = null;
    _attempts = 0;
    _generation++;
  }

  Future<void> _runPrimeCycle({
    required int generation,
    required bool Function() isLatchActive,
    required String? Function() agentState,
    required bool Function() heardAudible,
    required Future<void> Function() primeOnce,
    required void Function(String reason) onShouldClearLatch,
    required void Function(String message) logInfo,
    required void Function(String message) logWarning,
    required bool fromWatchdog,
  }) async {
    if (generation != _generation) {
      return;
    }
    if (!isLatchActive()) {
      return;
    }

    final state = agentState();
    if (state == 'listening') {
      onShouldClearLatch(
        fromWatchdog
            ? 'listening during prime retry'
            : 'listening during prime',
      );
      return;
    }
    if (state == 'speaking' || heardAudible()) {
      _attempts = 0;
      return;
    }

    if (fromWatchdog) {
      if (_attempts >= maxAttempts) {
        logWarning(
          '[AUDIO_DOWNLINK] Pending-reply audio prime exhausted '
          '(state=${state ?? "null"})',
        );
        return;
      }
      _attempts++;
      logInfo(
        '[AUDIO_DOWNLINK] Retry priming phone agent audio '
        '(attempt=$_attempts, state=${state ?? "null"})',
      );
    }

    if (_primeInFlight) {
      // Coalesce: schedule one watchdog retry instead of stacking primes.
      _scheduleWatchdog(
        generation: generation,
        isLatchActive: isLatchActive,
        agentState: agentState,
        heardAudible: heardAudible,
        primeOnce: primeOnce,
        onShouldClearLatch: onShouldClearLatch,
        logInfo: logInfo,
        logWarning: logWarning,
      );
      return;
    }

    _primeInFlight = true;
    try {
      await primeOnce();
    } finally {
      if (generation == _generation) {
        _primeInFlight = false;
      }
    }

    if (generation != _generation) {
      return;
    }
    _scheduleWatchdog(
      generation: generation,
      isLatchActive: isLatchActive,
      agentState: agentState,
      heardAudible: heardAudible,
      primeOnce: primeOnce,
      onShouldClearLatch: onShouldClearLatch,
      logInfo: logInfo,
      logWarning: logWarning,
    );
  }

  void _scheduleWatchdog({
    required int generation,
    required bool Function() isLatchActive,
    required String? Function() agentState,
    required bool Function() heardAudible,
    required Future<void> Function() primeOnce,
    required void Function(String reason) onShouldClearLatch,
    required void Function(String message) logInfo,
    required void Function(String message) logWarning,
  }) {
    _timer?.cancel();
    if (generation != _generation) {
      return;
    }
    if (!isLatchActive()) {
      return;
    }
    final state = agentState();
    if (state == 'speaking' || heardAudible() || state == 'listening') {
      return;
    }
    if (_attempts >= maxAttempts) {
      return;
    }
    _timer = Timer(retryInterval, () {
      unawaited(
        _runPrimeCycle(
          generation: generation,
          isLatchActive: isLatchActive,
          agentState: agentState,
          heardAudible: heardAudible,
          primeOnce: primeOnce,
          onShouldClearLatch: onShouldClearLatch,
          logInfo: logInfo,
          logWarning: logWarning,
          fromWatchdog: true,
        ),
      );
    });
  }
}

/// Pure routing decision when agent transcript first arrives.
enum TranscriptAudioArmDecision {
  /// fullOnDevice — ignore cloud transcript audio latch.
  ignoreFullOnDevice,

  /// Barge PCM suppress still active — do not re-latch.
  ignoreBargeSuppressed,

  /// Agent already listening — late text must not re-open downlink.
  ignoreAgentListening,

  /// Already latched this turn.
  alreadyLatched,

  /// Halo BLE: soft-speak UI + LC3 tap.
  armHaloSoftSpeak,

  /// Phone/glassless: latch + prime playout, no soft-speak UI.
  armPhonePrimeOnly,
}

/// Testable policy for [markAgentTranscriptAudioActive].
abstract final class TranscriptAudioArmPolicy {
  TranscriptAudioArmPolicy._();

  static TranscriptAudioArmDecision decide({
    required bool fullOnDeviceVas,
    required bool bargePcmSuppressed,
    required String? lastCloudAgentState,
    required bool alreadyLatched,
    required bool haloBleRoute,
  }) {
    if (fullOnDeviceVas) {
      return TranscriptAudioArmDecision.ignoreFullOnDevice;
    }
    if (bargePcmSuppressed) {
      return TranscriptAudioArmDecision.ignoreBargeSuppressed;
    }
    if (lastCloudAgentState == 'listening') {
      return TranscriptAudioArmDecision.ignoreAgentListening;
    }
    if (alreadyLatched) {
      return TranscriptAudioArmDecision.alreadyLatched;
    }
    if (haloBleRoute) {
      return TranscriptAudioArmDecision.armHaloSoftSpeak;
    }
    return TranscriptAudioArmDecision.armPhonePrimeOnly;
  }
}
