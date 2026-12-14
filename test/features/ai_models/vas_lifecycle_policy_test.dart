import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Documents the SDK-aligned iOS background lifecycle policy implemented in
/// [ModelRegistryNotifier.stopAndResetModel] and [main.dart].
///
/// Device QA checklist (manual — run on iOS with Halo + VAS enabled):
/// 1. Connect Halo, enter conversing via "Hey Noa", background the app.
/// 2. Confirm WW still fires after resume (models were not stopModel'd).
/// 3. Complete a voice turn in background if audio session stays active.
/// 4. Force-quit / detach — no mediaserverd crash from stopModel on inactive.
void main() {
  test('background lifecycle states skip model teardown (SDK policy)', () {
    const backgroundStates = {
      AppLifecycleState.paused,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    };

    for (final state in backgroundStates) {
      expect(
        _shouldSkipStopModelForBackground(state),
        isTrue,
        reason: '$state must keep models resident for background VAS',
      );
    }

    expect(
      _shouldSkipStopModelForBackground(AppLifecycleState.resumed),
      isFalse,
    );
    expect(
      _shouldSkipStopModelForBackground(AppLifecycleState.detached),
      isFalse,
    );
  });

  test('detached is the only state that should call shutdownAllModels', () {
    expect(
      _lifecycleRequiresFullModelShutdown(AppLifecycleState.detached),
      isTrue,
    );
    expect(
      _lifecycleRequiresFullModelShutdown(AppLifecycleState.paused),
      isFalse,
    );
  });

  test('wake word pipeline blocked when quota or overlay active', () {
    expect(_shouldRunWakeWordPipeline(quotaExceeded: true), isFalse);
    expect(_shouldRunWakeWordPipeline(overlayActive: true), isFalse);
    expect(_shouldRunWakeWordPipeline(standbyActive: true), isFalse);
    expect(
      _shouldRunWakeWordPipeline(connected: true, frameCapturing: false),
      isFalse,
    );
    expect(
      _shouldRunWakeWordPipeline(connected: true, frameCapturing: true),
      isTrue,
    );
  });

  test(
    'LK conversing should reconcile when VAS listening after turn ended',
    () {
      expect(
        _shouldReconcileLiveKitCapturing(
          vasListening: true,
          lkCapturing: false,
          lkConversing: true,
          coordinatorIdle: true,
          agentSpeaking: false,
        ),
        isTrue,
      );
      expect(
        _shouldReconcileLiveKitCapturing(
          vasListening: true,
          lkCapturing: false,
          lkConversing: true,
          coordinatorPostResponse: true,
          agentSpeaking: false,
        ),
        isFalse,
      );
      expect(
        _shouldReconcileLiveKitCapturing(
          vasListening: false,
          lkCapturing: false,
          lkConversing: true,
          coordinatorIdle: true,
          agentSpeaking: false,
        ),
        isFalse,
      );
    },
  );
}

/// Mirror of [ModelRegistryNotifier._shouldSkipStopModelForBackground] for tests.
bool _shouldSkipStopModelForBackground(AppLifecycleState lifecycle) {
  return lifecycle == AppLifecycleState.paused ||
      lifecycle == AppLifecycleState.inactive ||
      lifecycle == AppLifecycleState.hidden;
}

/// Mirror of main.dart detached-only shutdown policy.
bool _lifecycleRequiresFullModelShutdown(AppLifecycleState lifecycle) {
  return lifecycle == AppLifecycleState.detached;
}

/// Mirror of [VoiceActivityService._shouldArmWakeWordListening] for tests.
bool _shouldRunWakeWordPipeline({
  bool connected = true,
  bool frameCapturing = true,
  bool overlayActive = false,
  bool standbyActive = false,
  bool quotaExceeded = false,
  bool pipelineHalted = false,
  bool vasSupported = true,
}) {
  if (pipelineHalted || !vasSupported) {
    return false;
  }
  if (!connected) {
    return false;
  }
  if (overlayActive || standbyActive || quotaExceeded) {
    return false;
  }
  return frameCapturing;
}

/// Mirror of [VoiceActivityService._reconcileLiveKitCapturingForListening].
bool _shouldReconcileLiveKitCapturing({
  required bool vasListening,
  required bool lkCapturing,
  required bool lkConversing,
  bool coordinatorIdle = false,
  bool coordinatorTimedOut = false,
  bool coordinatorPostResponse = false,
  bool agentSpeaking = false,
}) {
  if (!vasListening || lkCapturing) {
    return false;
  }
  if (!lkConversing) {
    return false;
  }
  if (agentSpeaking) {
    return false;
  }
  if (coordinatorPostResponse) {
    return false;
  }
  return coordinatorIdle || coordinatorTimedOut;
}
