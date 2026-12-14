import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/core/utils/ios_audio_session.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/core/utils/halo_ble_keep_alive.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/session_teardown_coordinator.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';

final _log = Logger('DeviceModeSwitch');

/// True when switching modes would interrupt an active Halo or NOA session.
bool needsDeviceModeSwitchConfirmation(WidgetRef ref) {
  if (isDeviceModeSwitchInProgress()) {
    return true;
  }

  final lkStatus = ref.read(liveKitRoomStatusProvider);
  if (lkStatus == RoomConnectionStatus.connected ||
      lkStatus == RoomConnectionStatus.connecting ||
      lkStatus == RoomConnectionStatus.preparing ||
      lkStatus == RoomConnectionStatus.reconnecting) {
    return true;
  }

  final btState = ref.read(bluetoothControllerProvider);
  final hasActiveBleLink =
      btState.connectionState != BluetoothConnectionState.disconnected &&
      btState.connectionState != BluetoothConnectionState.offline;
  if (hasActiveBleLink) {
    return true;
  }

  return false;
}

/// Clears visible BLE setup UI (modal overlay + inline display state).
void dismissBluetoothConnectionUi(ProviderContainer container) {
  container.read(bluetoothStatusProvider.notifier)
    ..setState(ModalDisplayState.idle)
    ..hide();
}

/// Forget-device-style confirmation before switching Halo ↔ Phone while connected.
Future<bool> confirmDeviceModeSwitch(
  BuildContext context,
  WidgetRef ref, {
  required bool phoneMode,
}) async {
  final targetLabel = phoneMode ? 'Phone' : 'Halo';
  final deviceName = ref.read(bluetoothControllerProvider).deviceName;
  final haloName = deviceName.isNotEmpty ? deviceName : 'Halo';

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Switch to $targetLabel mode?'),
      content: Text(
        phoneMode
            ? 'This will disconnect $haloName and switch to your phone '
                  'microphone. Your NOA session stays connected.'
            : 'This will switch back to $haloName and its microphone. '
                  'Your NOA session stays connected; glasses may reconnect '
                  'if needed.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('Switch to $targetLabel'),
        ),
      ],
    ),
  );

  return confirmed == true;
}

/// User-initiated switch to Phone: abort Halo BLE, flip glassless, soft-rebind
/// mic into the same LiveKit room (no room teardown).
Future<void> switchToPhoneMode(ProviderContainer container) async {
  _log.info('Switching to Phone mode (soft rebind — keep LiveKit room)');

  dismissBluetoothConnectionUi(container);
  container.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();

  // Cancel in-flight Halo setup before flipping mode so probe/script work stops.
  container.read(deviceControllerProvider.notifier).cancelPostConnectionSetup();

  // Stop Halo keep-alive / Android FGS immediately — do not wait for BLE unlink.
  unawaited(HaloBleKeepAlive.forceStop(reason: 'mode_switch_to_phone'));
  unawaited(stopForegroundService());

  // Flip mode first so BLE reconnect paths and LiveKit guards see Phone mode.
  await container.read(glasslessModeNotifierProvider.notifier).setEnabled(true);
  await container
      .read(speakerIdNotifierProvider.notifier)
      .restoreEnrollment(glasslessPhone: true);
  ModelPrefetchCheckpoint().markVisionModelsSessionSkipped(
    reason: 'phone/glassless soft mode switch',
  );
  // Abort Halo-scheduled VLM warm so phone never starts listening under VLM load.
  VasModelLoadSequence.cancelPendingVlmNpuWarm(
    reason: 'phone/glassless soft mode switch',
  );

  // Soft-detach Halo IO while GATT may still be up, then drop BLE.
  await container
      .read(liveKitControllerProvider.notifier)
      .softDetachHaloIoKeepRoom(reason: 'mode_switch_to_phone');

  await container
      .read(bluetoothControllerProvider.notifier)
      .abortBleForPhoneMode();

  container.read(standbyCoordinatorProvider.notifier).reset();

  container.read(deviceControllerProvider.notifier).reset();
  container.read(displayControllerProvider.notifier).resetForNewSession();
}

/// User-initiated switch to Halo: stop phone mic, disable glassless, reconnect
/// BLE if paired. LiveKit room stays up; Halo mic attaches after BLE ready.
Future<void> switchToHaloMode(ProviderContainer container) async {
  _log.info('Switching to Halo mode (soft rebind — keep LiveKit room)');

  dismissBluetoothConnectionUi(container);
  container.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();

  // Clear phone mode first so mic-restart guards and UI cannot treat this as
  // glassless while Halo reconnects.
  await container
      .read(glasslessModeNotifierProvider.notifier)
      .setEnabled(false);
  await container
      .read(speakerIdNotifierProvider.notifier)
      .restoreEnrollment(glasslessPhone: false);
  ModelPrefetchCheckpoint().clearVisionSessionSkips();
  // Phone never fetched vision; start it now instead of waiting for the
  // Halo connect to trigger it.
  container.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
  await container
      .read(liveKitControllerProvider.notifier)
      .releasePhoneMicCapture();
  await container.read(voiceActivityServiceProvider.notifier).stopGlassless();

  await IosAudioSession.releasePhoneCapture();

  container.read(displayControllerProvider.notifier).resetForNewSession();
  container.read(standbyCoordinatorProvider.notifier).reset();

  // Always clear Phone-abort BLE suppress — even with no paired ID yet — so
  // scan / system-connect / later OTA reconnect are not stuck on
  // "User initiated disconnect, skipping auto-reconnect".
  final bt = container.read(bluetoothControllerProvider.notifier);
  bt.clearPhoneModeBleSuppress();

  // Do not await BLE reconnect on the UI-critical path — fire and settle in BG.
  // Use reconnectImmediately so userInitiatedDisconnect from a prior Phone
  // abort cannot block Halo reconnect.
  final pairedId = container.read(bluetoothControllerProvider).pairedDeviceId;
  if (pairedId.isNotEmpty) {
    container
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.offline);
    unawaited(bt.reconnectImmediately());
  } else {
    container
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.disconnected);
  }
}

/// Applies the selected device mode from the segmented control.
///
/// Soft path: never leaves the LiveKit room. Only rebinds mic / speaker /
/// vision. Never auto-switches — only called from explicit user UI.
///
/// Uses [ProviderContainer] (not [WidgetRef]) so awaits survive Settings
/// overlay rebuilds / unmount without "ref disposed" Crashlytics.
Future<void> applyDeviceMode(
  ProviderContainer container, {
  required bool phoneMode,
  bool deferVoiceSession = false,
}) async {
  if (isDeviceModeSwitchInProgress()) {
    _log.fine('Mode switch already in progress — ignoring duplicate request');
    return;
  }

  final currentlyPhone = container.read(glasslessModeNotifierProvider);
  if (currentlyPhone == phoneMode) {
    return;
  }

  setDeviceModeSwitchInProgress(true);
  container
      .read(deviceModeSwitchInProgressProvider.notifier)
      .setInProgress(true);
  container.read(micSessionFlowProvider.notifier).yieldToManual();
  container
      .read(voiceActivityServiceProvider.notifier)
      .cancelCapturingListeningGuard();
  try {
    if (phoneMode) {
      await switchToPhoneMode(container);
    } else {
      await switchToHaloMode(container);
    }

    // Deferred Phone switch (tutorial "I don't have Halo") with no live room:
    // the rebind would join a glassless session and wait on the session model
    // load (minutes on first install). The "Start Voice Session" step joins.
    if (phoneMode &&
        deferVoiceSession &&
        container.read(liveKitControllerProvider).roomStatus !=
            RoomConnectionStatus.connected) {
      _log.info('Phone switch deferred — no live room, skip audio rebind');
      return;
    }

    try {
      await container
          .read(liveKitControllerProvider.notifier)
          .rebindAudioForDeviceMode(phoneMode: phoneMode);
    } catch (e) {
      _log.warning('Soft audio rebind failed: $e');
      clearStuckAiModelLoadingUi(container);
      if (phoneMode &&
          !deferVoiceSession &&
          container.read(glasslessModeNotifierProvider)) {
        // Fall back only when there is no room yet.
        final lk = container.read(liveKitControllerProvider);
        if (lk.roomStatus == RoomConnectionStatus.disconnected) {
          try {
            await container
                .read(liveKitControllerProvider.notifier)
                .ensureReadyForGlasslessInit();
            await container
                .read(liveKitControllerProvider.notifier)
                .initializeGlassless();
          } catch (initError) {
            _log.warning('Phone mode LiveKit init failed: $initError');
            container
                .read(bluetoothStatusProvider.notifier)
                .setState(ModalDisplayState.idle);
          }
        }
      }
    }
  } finally {
    setDeviceModeSwitchInProgress(false);
    container
        .read(deviceModeSwitchInProgressProvider.notifier)
        .setInProgress(false);
  }
}
