import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('MicSessionOrchestrator');

/// Connect→converse from the mic button. Soft helper — yields if the user
/// connects manually mid-wait.
class MicSessionOrchestrator {
  MicSessionOrchestrator(this._ref);

  final Ref _ref;

  static const _readyTimeout = Duration(seconds: 45);
  static const _pollInterval = Duration(milliseconds: 250);

  /// The last phone start timed out or failed: the next tap resets fully.
  bool _phoneStartFailed = false;

  Future<void> handleMicTap() async {
    final flow = _ref.read(micSessionFlowProvider.notifier);
    final phase = _ref.read(micSessionFlowProvider);

    if (phase == MicSessionPhase.conversing || isConversationActive) {
      await endConversation();
      return;
    }

    if (phase == MicSessionPhase.connecting) {
      // Second tap while connecting: cancel wait, restart fresh.
      flow.yieldToManual();
    }

    final phoneMode = _ref.read(glasslessModeNotifierProvider);
    final readiness = _ref.read(noaSessionReadinessProvider);

    if (readiness.isSessionReady) {
      if (!phoneMode) {
        final device = _ref.read(deviceControllerProvider).device;
        if (device == null) {
          await _startHaloConnectFlow();
          return;
        }
      }
      final gen = flow.startFromMic();
      await _enterConversing(gen);
      return;
    }

    if (phoneMode) {
      await _startPhoneConnectFlow();
    } else {
      await _startHaloConnectFlow();
    }
  }

  Future<void> _startPhoneConnectFlow() async {
    final flow = _ref.read(micSessionFlowProvider.notifier);
    if (!_ref.read(isConnectedProvider)) {
      LocalNotification.showWarning('Please enable internet connection');
      flow.markError();
      return;
    }

    // Room already joined, voice models still loading: a reset here would
    // throw the load away and start it again. Wait for it instead.
    final roomStatus = _ref.read(liveKitControllerProvider).roomStatus;
    // A tap after a start that failed or timed out restarts from scratch.
    final alreadyStarting =
        !_phoneStartFailed &&
        roomStatus == RoomConnectionStatus.connected &&
        _ref.read(noaSessionReadinessProvider).isStarting;

    final gen = flow.startFromMic();
    _log.info('Mic phone connect gen=$gen alreadyStarting=$alreadyStarting');

    // Open Settings so connect-time model download/load UI is visible (same
    // surface as "Start Voice Session"), including during token wait.
    _ref.read(settingsOverlayOpenProvider.notifier).openWithTargetPx(2000.0);

    // Stays up, with a spinner, for as long as the models really load.
    final loading = alreadyStarting
        ? LocalNotification.showProgress('Loading voice models…')
        : null;
    try {
      if (!alreadyStarting) {
        final lk = _ref.read(liveKitControllerProvider.notifier);
        await lk.ensureReadyForGlasslessInit();
        if (!_stillOwned(gen)) {
          return;
        }
        await lk.initializeGlassless();
        if (!_stillOwned(gen)) {
          return;
        }
      }

      final ready = await _waitUntilReady(gen);
      if (!_stillOwned(gen)) {
        return;
      }
      if (ready) {
        loading?.done('Voice is ready');
      }
      if (!ready) {
        _log.warning('Mic phone connect timed out gen=$gen');
        _phoneStartFailed = true;
        await _onPhoneStartTimedOut();
        flow.markError();
        return;
      }

      _phoneStartFailed = false;
      await _enterConversing(gen);
    } catch (e, st) {
      _log.warning('Mic phone connect failed', e, st);
      _phoneStartFailed = true;
      if (_stillOwned(gen)) {
        LocalNotification.showError(
          'Could not start Phone voice — check Settings.',
          duration: const Duration(seconds: 4),
        );
        flow.markError();
      }
    } finally {
      // Timed out, failed or taken over: the message for that replaces it.
      loading?.dismiss();
    }
  }

  /// Room joined and models still loading: leave the load running and say
  /// so (a first load can take minutes). Never joined: an abandoned start left
  /// "Starting…" behind, so put the session back to Off for a clean retry.
  Future<void> _onPhoneStartTimedOut() async {
    final roomStatus = _ref.read(liveKitControllerProvider).roomStatus;
    if (roomStatus == RoomConnectionStatus.connected) {
      LocalNotification.showWarning(
        'Still loading voice models — this can take a few minutes the first '
        'time. Tap again to restart.',
        duration: const Duration(seconds: 5),
      );
      return;
    }
    LocalNotification.showError(
      'Voice session did not start — tap to try again.',
      duration: const Duration(seconds: 4),
    );
    try {
      await _ref.read(liveKitControllerProvider.notifier).cancelNoaConnecting();
    } catch (e) {
      _log.fine('Reset after phone start timeout failed: $e');
    }
  }

  Future<void> _startHaloConnectFlow() async {
    final flow = _ref.read(micSessionFlowProvider.notifier);
    final bt = _ref.read(bluetoothControllerProvider);
    final pairedId = bt.pairedDeviceId.trim();

    if (pairedId.isEmpty) {
      _log.info('Mic Halo: no paired device — scan + Settings');
      flow.clear();
      await _ref.read(bluetoothControllerProvider.notifier).startScanning();
      _ref.read(settingsOverlayOpenProvider.notifier).openWithTargetPx(2000.0);
      return;
    }

    final gen = flow.startFromMic();
    _log.info('Mic Halo reconnect gen=$gen paired=$pairedId');

    try {
      await _ref
          .read(bluetoothControllerProvider.notifier)
          .reconnectImmediately();
      if (!_stillOwned(gen)) {
        return;
      }

      final ready = await _waitUntilReady(gen, requireHaloDevice: true);
      if (!_stillOwned(gen)) {
        return;
      }
      if (!ready) {
        _log.warning('Mic Halo connect timed out gen=$gen');
        LocalNotification.showError(
          'Halo is taking too long — try Settings.',
          duration: const Duration(seconds: 4),
        );
        flow.markError();
        return;
      }

      await _enterConversing(gen);
    } catch (e, st) {
      _log.warning('Mic Halo connect failed', e, st);
      if (_stillOwned(gen)) {
        LocalNotification.showError(
          'Could not connect Halo — try Settings.',
          duration: const Duration(seconds: 4),
        );
        flow.markError();
      }
    }
  }

  Future<void> _enterConversing(int gen) async {
    if (!_stillOwned(gen)) {
      return;
    }
    // If the frame is still in idle/initializing (room just joined but VAS/STT
    // haven't armed yet), toggleConversing hits its silent else-branch and
    // does nothing. Wait briefly for 'capturing' before toggling.
    await _waitForCapturing(gen);
    if (!_stillOwned(gen)) {
      return;
    }
    await _toggleConversing();
    if (!_stillOwned(gen)) {
      return;
    }
    // Allow one short grace period for Riverpod state propagation after toggle.
    var frame = _ref.read(liveKitControllerProvider).sessionPhase;
    if (frame != SessionPhase.conversing) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!_stillOwned(gen)) {
        return;
      }
      frame = _ref.read(liveKitControllerProvider).sessionPhase;
    }
    if (frame == SessionPhase.conversing) {
      _ref.read(micSessionFlowProvider.notifier).markConversing();
    } else {
      _log.warning(
        '[MicOrch] Toggle did not reach conversing (frame=${frame.name}) — clearing',
      );
      // Toggle may have failed (invalid state); leave connecting briefly then idle.
      _ref.read(micSessionFlowProvider.notifier).clear();
    }
  }

  /// Wait up to 3 s for [SessionPhase.capturing] before we try to toggle.
  /// Handles the race where the room is live but the frame is still
  /// idle/initializing (VAS/STT arm is in-flight).
  Future<void> _waitForCapturing(int gen) async {
    const capturingPollMs = 100;
    const capturingTimeoutMs = 3000;
    var elapsed = 0;
    while (elapsed < capturingTimeoutMs) {
      final frame = _ref.read(liveKitControllerProvider).sessionPhase;
      if (frame == SessionPhase.capturing || frame == SessionPhase.conversing) {
        return;
      }
      if (!_stillOwned(gen)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: capturingPollMs));
      elapsed += capturingPollMs;
    }
    _log.warning(
      '[MicOrch] Timed out waiting for capturing — proceeding anyway '
      '(frame=${_ref.read(liveKitControllerProvider).sessionPhase.name})',
    );
  }

  /// Same rule as the Settings stop button: the frame is conversing, or the
  /// conversation coordinator still has a turn open (thinking, replying,
  /// follow-up window), or the agent is speaking.
  bool get isConversationActive {
    if (_ref.read(liveKitControllerProvider).sessionPhase ==
        SessionPhase.conversing) {
      return true;
    }
    final phase = _ref.read(conversationCoordinatorProvider);
    final idle =
        phase == ConversationPhase.idle || phase == ConversationPhase.timedOut;
    return !idle || _ref.read(agentSpeakingProvider);
  }

  /// Stop means stop. A conversing frame goes through the normal toggle; a
  /// turn that is still open while the frame already sits in capturing (a
  /// follow-up window that outlived a stop) is closed here so the disc and
  /// the Settings card cannot disagree.
  Future<void> endConversation() async {
    final flow = _ref.read(micSessionFlowProvider.notifier);
    if (_ref.read(liveKitControllerProvider).sessionPhase ==
        SessionPhase.conversing) {
      await _toggleConversing();
      flow.clear();
      return;
    }
    _log.info('[MicOrch] stop with frame capturing — closing the open turn');
    try {
      await _ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    } catch (e) {
      _log.fine('[MicOrch] stopSpeaking on stop failed: $e');
    }
    if (_ref.read(agentSpeakingProvider)) {
      _ref.read(agentSpeakingProvider.notifier).reset();
    }
    _ref
        .read(conversationCoordinatorProvider.notifier)
        .notifyConversationEnded();
    flow.clear();
  }

  Future<void> _toggleConversing() async {
    final phoneMode = _ref.read(glasslessModeNotifierProvider);
    if (phoneMode) {
      await _ref.read(liveKitControllerProvider.notifier).toggleConversing();
      return;
    }
    await _ref
        .read(deviceControllerProvider.notifier)
        .toggleAssistantAudioFromUi();
  }

  Future<bool> _waitUntilReady(
    int gen, {
    bool requireHaloDevice = false,
  }) async {
    final deadline = DateTime.now().add(_readyTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (!_stillOwned(gen)) {
        return false;
      }
      if (_ref.read(deviceModeSwitchInProgressProvider)) {
        _ref.read(micSessionFlowProvider.notifier).yieldToManual();
        return false;
      }
      final ready = _ref.read(noaSessionReadinessProvider).isSessionReady;
      if (ready) {
        if (!requireHaloDevice) {
          return true;
        }
        final device = _ref.read(deviceControllerProvider).device;
        final ble = _ref.read(bluetoothControllerProvider).connectionState;
        if (device != null && ble == BluetoothConnectionState.connected) {
          return true;
        }
      }
      await Future<void>.delayed(_pollInterval);
    }
    return false;
  }

  bool _stillOwned(int gen) {
    return _ref.read(micSessionFlowProvider.notifier).isMicOwned(gen);
  }
}

final micSessionOrchestratorProvider = Provider<MicSessionOrchestrator>((ref) {
  return MicSessionOrchestrator(ref);
});
