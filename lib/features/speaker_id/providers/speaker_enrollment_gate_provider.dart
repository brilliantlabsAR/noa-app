import 'dart:async';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_enrollment_validator.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'speaker_enrollment_gate_provider.g.dart';

final _log = Logger('SpeakerEnrollmentGate');

/// True when speaker enrollment is not blocking the connect session.
@Riverpod(keepAlive: true)
bool speakerEnrollmentSettled(Ref ref) {
  if (ref.watch(speakerEnrollmentGateProvider)) {
    return true;
  }
  ref.watch(speakerIdEnrollmentEpochProvider);
  ref.watch(speakerIdNotifierProvider);
  return ref.read(speakerIdNotifierProvider.notifier).isEnrolled;
}

/// Blocks the audio pipeline until mandatory speaker enrollment completes.
@Riverpod(keepAlive: true)
class SpeakerEnrollmentGate extends _$SpeakerEnrollmentGate {
  Completer<void>? _waiter;
  bool _uiActive = false;

  @override
  bool build() {
    // An "enrolled" latch is personal: a new account starts unlatched even if
    // the logout sweep has not run yet.
    ref.watch(appStateManagerProvider.select((s) => s.userId));
    ref.onDispose(() {
      if (_waiter != null && !_waiter!.isCompleted) {
        _waiter!.complete();
      }
      _waiter = null;
      _uiActive = false;
    });
    return false;
  }

  bool get isAwaitingUi => _uiActive;

  /// Waits until enrollment exists or the UI completes a successful enroll.
  ///
  /// Does not treat teardown/cancel as enrolled — [state] stays false unless
  /// [SpeakerIdNotifier.isEnrolled] is true after the waiter releases.
  Future<void> awaitComplete(BrilliantDevice? device) async {
    await ref
        .read(speakerIdNotifierProvider.notifier)
        .restoreEnrollment(
          glasslessPhone: ref.read(glasslessModeNotifierProvider),
        );
    if (ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
      _log.info('[Gate] Voice profile restored — skipping enrollment UI');
      state = true;
      return;
    }

    // Enrollment needs VAD + SID (+ Whisper on full) — never block on VLM.
    _log.info('[Gate] Warming enrollment models (vad/sid/whisper) before UI');
    await ref
        .read(speakerEnrollmentValidatorProvider)
        .ensureEnrollmentModelsReady();
    if (!ref.mounted) {
      return;
    }
    if (ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
      _log.info('[Gate] Voice profile ready after model wait — skipping UI');
      state = true;
      return;
    }

    // Mid-session re-enroll (Phone↔Halo): release mic/LC3 so enroll capture
    // owns the pipe. Soft-detach usually already stopped VAS; this is a safety.
    try {
      final vasState = ref.read(voiceActivityServiceProvider);
      if (vasState.isActive) {
        _log.info('[Gate] Stopping active VAS before enrollment UI');
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .stop(unloadModels: false);
      }
    } catch (e) {
      _log.fine('[Gate] VAS stop before enroll (non-fatal): $e');
    }
    if (!ref.mounted) {
      return;
    }

    _log.info('[Gate] Enrollment required — showing calibration UI');
    _uiActive = true;
    state = false;
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.speakerEnrollment);

    await ref.read(displayControllerProvider.notifier).clearTextDisplay();

    _waiter = Completer<void>();
    await _waiter!.future;
    _uiActive = false;

    final enrolled = ref.read(speakerIdNotifierProvider.notifier).isEnrolled;
    if (!enrolled) {
      _log.warning(
        '[Gate] Waiter released without enrollment — pipeline stays blocked',
      );
      state = false;
      return;
    }

    state = true;
    _log.info('[Gate] Enrollment complete — audio pipeline may start');
  }

  /// Called by [SpeakerEnrollmentContent] after successful embed + save.
  void completeEnrollment() {
    // If awaitComplete is waiting, wake it. Otherwise resume capture directly.
    final hadActiveWaiter = _waiter != null && !_waiter!.isCompleted;
    if (hadActiveWaiter) {
      _waiter!.complete();
    }
    _waiter = null;
    _uiActive = false;
    state = true;

    final roomStatus = ref.read(liveKitControllerProvider).roomStatus;
    if (roomStatus != RoomConnectionStatus.connected) {
      return;
    }

    final liveKit = ref.read(liveKitControllerProvider.notifier);
    // Mid-connect enroll: waiter returns so VAS_LOAD can finish CLIP/Gemma
    // (and VLM disk if needed). Arming mic/"Say Hey Noa" here races ANE and
    // makes wake feel broken — post-load path activates capture when load ends.
    if (hadActiveWaiter && liveKit.isConnectModelLoadInFlight) {
      _log.info(
        '[Gate] Enrollment complete mid-connect — defer listening until '
        'CLIP/Gemma (vision disk) finish; stay on aiModelLoading',
      );
      if (!ref.read(glasslessModeNotifierProvider)) {
        ref
            .read(bluetoothStatusProvider.notifier)
            .setState(ModalDisplayState.aiModelLoading, force: true);
      }
      return;
    }

    // Mid-session re-enroll (or post-load): connect load is idle — arm capture.
    // Do not flash Halo/Phone "connected" chrome until voice (+ vision disk) ready.
    final mode = ref.read(voiceSessionModeProvider);
    final glassless = ref.read(glasslessModeNotifierProvider);
    final registry = ref.read(modelRegistryProvider);
    // Halo+full: wait for VLM disk if not downloaded; skip NPU wait if cached.
    final pipelineReady = SessionConnectModelGate.isVoicePipelineReady(
      registry,
      mode,
      includeVision: SessionConnectModelGate.shouldIncludeVisionOnConnect(
        glasslessPhone: glassless,
        mode: mode,
      ),
    );
    // Phone: idle (glassless panel). Halo: connected or aiModelLoading.
    final nextState = glassless
        ? ModalDisplayState.idle
        : (pipelineReady
              ? ModalDisplayState.connected
              : ModalDisplayState.aiModelLoading);
    ref.read(bluetoothStatusProvider.notifier).setState(nextState, force: true);

    unawaited(liveKit.resumeCaptureAfterSpeakerEnrollment(delayed: true));
  }

  /// Releases any in-flight [awaitComplete] without marking enrollment done.
  ///
  /// Used on session teardown / disconnect. Does not advance to connected.
  void cancelAwaiting() {
    if (_waiter != null && !_waiter!.isCompleted) {
      _waiter!.complete();
    }
    _waiter = null;
    _uiActive = false;
    state = false;
    if (ref.read(bluetoothStatusProvider).displayState ==
        ModalDisplayState.speakerEnrollment) {
      ref
          .read(bluetoothStatusProvider.notifier)
          .setState(ModalDisplayState.idle);
    }
  }
}

/// Whether connect UI should treat speaker enrollment as a blocking phase.
@Riverpod(keepAlive: true)
bool isSpeakerEnrollmentBlocking(Ref ref) {
  final displayState = ref.watch(
    bluetoothStatusProvider.select((s) => s.displayState),
  );
  return displayState == ModalDisplayState.speakerEnrollment;
}
