import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';

final _log = Logger('SessionTeardown');

/// Why a NOA / LiveKit / VAS session is being torn down.
enum SessionTeardownReason {
  modeSwitchToPhone,
  modeSwitchToHalo,
  forgetDevice,
  logout,
  settings,
  phoneUserDisconnect,
}

/// Clears a stuck [ModalDisplayState.aiModelLoading] panel after VAS abort /
/// cancel so the STT progress UI cannot freeze near 100%.
///
/// Accepts [Ref] or [WidgetRef] (both expose `.read`).
/// Call only while the caller’s [ref] is still mounted (no prior await).
void clearStuckAiModelLoadingUi(dynamic ref) {
  try {
    ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
  } catch (_) {}
  final bt = ref.read(bluetoothStatusProvider);
  if (bt.displayState != ModalDisplayState.aiModelLoading) {
    return;
  }
  _log.info('Clearing stuck aiModelLoading UI');
  ref.read(bluetoothStatusProvider.notifier).setState(ModalDisplayState.idle);
}

/// Resets Bluetooth modal display after session end.
///
/// Takes the [BluetoothStatus] notifier (captured before any await) so this
/// never uses a disposed [WidgetRef].
void resetBluetoothModalAfterTeardown(
  BluetoothStatus notifier,
  SessionTeardownReason reason,
) {
  switch (reason) {
    case SessionTeardownReason.modeSwitchToPhone:
    case SessionTeardownReason.logout:
    case SessionTeardownReason.phoneUserDisconnect:
    case SessionTeardownReason.settings:
    case SessionTeardownReason.modeSwitchToHalo:
      notifier.setState(ModalDisplayState.idle);
    case SessionTeardownReason.forgetDevice:
      notifier.setState(ModalDisplayState.disconnected);
  }
}

/// Stops VAS and leaves the LiveKit room (never [LiveKitController.reset] alone).
///
/// Notifiers must be read from [ref] **before** the first await by the caller,
/// or captured at the start of this function before any await — never use
/// [WidgetRef.read] after an await (widget may already be disposed).
Future<void> teardownLiveKitAndVas(
  WidgetRef ref, {
  bool unloadVasModels = true,
  Duration? liveKitCleanupTimeout,
  bool fastModeSwitch = false,
}) async {
  // Capture keepAlive notifiers while [ref] is still valid.
  final vas = ref.read(voiceActivityServiceProvider.notifier);
  final lk = ref.read(liveKitControllerProvider.notifier);

  // Halo → Phone: stop Halo VAS first so [_rxAudio] is cleared before any
  // glassless stop / LiveKit leave. Phone → Halo: release phone mic first.
  if (fastModeSwitch) {
    try {
      await vas.stop(unloadModels: unloadVasModels);
    } catch (e) {
      _log.fine('VAS stop during mode-switch teardown (non-fatal): $e');
    }
    try {
      await lk.releasePhoneMicCapture();
    } catch (e) {
      _log.fine(
        'Phone mic release during mode-switch teardown (non-fatal): $e',
      );
    }
  } else {
    try {
      await lk.releasePhoneMicCapture();
    } catch (e) {
      _log.fine('Phone mic release during teardown (non-fatal): $e');
    }

    try {
      await vas.stop(unloadModels: unloadVasModels);
    } catch (e) {
      _log.fine('VAS stop during teardown (non-fatal): $e');
    }
  }

  if (!lk.needsSessionCleanup) {
    return;
  }

  try {
    final cleanup = lk.cleanup(fastModeSwitch: fastModeSwitch);
    if (liveKitCleanupTimeout != null) {
      await cleanup.timeout(liveKitCleanupTimeout);
    } else {
      await cleanup;
    }
  } catch (e, st) {
    _log.warning('LiveKit cleanup failed — forcing reset: $e', e, st);
    try {
      await lk.reset();
    } catch (_) {}
  }
}

/// Unified session teardown for forget, mode switch, settings, and phone disconnect.
///
/// Safe across async gaps: Bluetooth modal reset uses a notifier captured
/// before awaits so a disposed [WidgetRef] cannot crash teardown.
Future<void> sessionTeardown(
  WidgetRef ref, {
  required SessionTeardownReason reason,
}) async {
  _log.info('Session teardown ($reason)');

  // Capture before any await — callers often fire this from widgets that
  // unmount when connection UI updates mid-teardown.
  final btStatus = ref.read(bluetoothStatusProvider.notifier);

  try {
    ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
  } catch (e) {
    _log.fine('Enrollment cancel during session teardown (non-fatal): $e');
  }
  try {
    ref.read(conversationCoordinatorProvider.notifier).reset();
  } catch (e) {
    _log.fine('Conversation reset during session teardown (non-fatal): $e');
  }
  final keepVasModels =
      reason == SessionTeardownReason.modeSwitchToPhone ||
      reason == SessionTeardownReason.modeSwitchToHalo;
  final modeSwitch =
      reason == SessionTeardownReason.modeSwitchToPhone ||
      reason == SessionTeardownReason.modeSwitchToHalo;
  await teardownLiveKitAndVas(
    ref,
    unloadVasModels: !keepVasModels,
    liveKitCleanupTimeout: modeSwitch ? const Duration(seconds: 12) : null,
    fastModeSwitch: modeSwitch,
  );
  resetBluetoothModalAfterTeardown(btStatus, reason);
}

/// Logout-only UI reset (LiveKit/BLE handled by [BluetoothController]).
void sessionTeardownUiOnLogout(Ref ref) {
  final bt = ref.read(bluetoothStatusProvider.notifier);
  bt.setState(ModalDisplayState.idle);
  bt.hide();
}
