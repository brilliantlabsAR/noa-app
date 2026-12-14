import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/on_device_model_issues_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/home/providers/mic_session_flow_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/providers/settings_privacy_tour_step_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// True while BLE pairing, firmware, or Lua scripts are in flight.
///
/// Model download/load and LiveKit join are independent — they run on the
/// connection panel (device + NOA status rows), not as blocking modal phases.
bool isModalInDeviceConnectFlow(ModalDisplayState state) {
  switch (state) {
    case ModalDisplayState.connecting:
    case ModalDisplayState.checking:
    case ModalDisplayState.scanning:
    case ModalDisplayState.updating:
    case ModalDisplayState.scriptUploading:
      return true;
    case ModalDisplayState.idle:
    case ModalDisplayState.disconnected:
    case ModalDisplayState.offline:
    case ModalDisplayState.connected:
    case ModalDisplayState.aiModelLoading:
    case ModalDisplayState.speakerEnrollment:
    case ModalDisplayState.error:
      return false;
  }
}

/// After Halo firmware/Lua setup, advance to the connection panel.
/// LiveKit and session models are not gated here.
bool shouldPromoteModalToConnectedAfterDeviceSetup({
  required BrilliantDevice? connectedDevice,
  required bool manuallyDisconnected,
  required RoomConnectionStatus roomStatus,
  required VoiceSessionMode voiceSessionMode,
  required ModelRegistryState registry,
}) {
  return true;
}

/// Leaves the firmware/Lua version-check screen once device setup passed.
void advanceModalAfterDeviceSetupReady({
  required BluetoothStatus btStatus,
  required bool promoteToFullyConnected,
  required bool isVasHaloDevice,
}) {
  // setState refuses speakerEnrollment → connected unless force:true.
  btStatus.setState(ModalDisplayState.connected);
}

/// True while the user is disconnecting — never show connect-time model UI.
final settingsConnectModelUiSuppressedProvider = Provider<bool>((ref) {
  // Avoid rebuilds on scan/discoveredDevices / DFU progress churn.
  final glassless = ref.watch(glasslessModeNotifierProvider);
  final ble = ref.watch(
    bluetoothControllerProvider.select(
      (s) => (s.userInitiatedDisconnect, s.connectionState),
    ),
  );
  // Halo: user-initiated BLE disconnect hides model checklist.
  // Phone: abortBleForPhoneMode() also sets userInitiatedDisconnect so BLE
  // does not auto-reconnect — that must NOT hide Phone download/load chrome.
  if (!glassless && ble.$1) {
    return true;
  }
  // Halo requires BLE. Phone mode has no Halo link — do not suppress on BLE.
  if (!glassless && ble.$2 != BluetoothConnectionState.connected) {
    return true;
  }

  final manuallyDisconnected = ref.watch(
    liveKitControllerProvider.select((s) => s.manuallyDisconnected),
  );
  if (manuallyDisconnected) {
    return true;
  }
  return false;
});

/// LiveKit (NOA) session is live — unlock connect-time model sections.
///
/// Halo: BLE connected + past device-setup flow + room connected.
/// Phone: room connected / joining, or mic/manual phone connect in flight.
/// Token fetch can take tens of seconds while TTS etc. still download — show
/// download/load chrome during that window (not only after room=connected).
final noaLiveForInlinePanelProvider = Provider<bool>((ref) {
  final glassless = ref.watch(glasslessModeNotifierProvider);
  final roomStatus = ref.watch(
    liveKitControllerProvider.select((s) => s.roomStatus),
  );

  if (glassless) {
    if (roomStatus == RoomConnectionStatus.connected ||
        roomStatus == RoomConnectionStatus.connecting ||
        roomStatus == RoomConnectionStatus.preparing ||
        roomStatus == RoomConnectionStatus.reconnecting) {
      return true;
    }
    final frame = ref.watch(
      liveKitControllerProvider.select((s) => s.sessionPhase),
    );
    if (frame == SessionPhase.initializing) {
      return true;
    }
    final micConnecting =
        ref.watch(micSessionFlowProvider) == MicSessionPhase.connecting;
    if (micConnecting) {
      return true;
    }
    return false;
  }

  if (roomStatus != RoomConnectionStatus.connected) {
    return false;
  }

  final ble = ref.watch(
    bluetoothControllerProvider.select(
      (s) => (s.connectionState, s.connectedDevice != null),
    ),
  );
  if (ble.$1 != BluetoothConnectionState.connected || !ble.$2) {
    return false;
  }

  final displayState = ref.watch(
    bluetoothStatusProvider.select((s) => s.displayState),
  );
  if (isModalInDeviceConnectFlow(displayState)) {
    return false;
  }

  return true;
});

bool _connectModelUiBaseGates(Ref ref) {
  if (!VasCapability.isPlatformSupported()) {
    return false;
  }
  // Phone + Halo: show dedicated download/load chrome while session models
  // fetch/warm. Phone uses includeVision:false; glassless panel returns after.
  if (ref.watch(settingsConnectModelUiSuppressedProvider)) {
    return false;
  }
  // Enrollment owns the surface while calibration UI is up.
  if (ref.watch(isSpeakerEnrollmentBlockingProvider)) {
    return false;
  }
  if (!ref.watch(noaLiveForInlinePanelProvider)) {
    return false;
  }
  return true;
}

/// Replaces the connection panel while session models fetch from network.
///
/// Only after LiveKit room is connected — never while NOA is still joining.
final settingsConnectDownloadSectionVisibleProvider = Provider<bool>((ref) {
  if (!_connectModelUiBaseGates(ref)) {
    return false;
  }
  // Once the session is fully usable, never reopen download chrome.
  if (ref.watch(connectSessionSettledProvider)) {
    return false;
  }

  final voiceSessionMode = ref.watch(
    liveKitControllerProvider.select((s) => s.voiceSessionMode),
  );
  final registry = ref.watch(modelRegistryProvider);
  final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
    glasslessPhone: ref.watch(glasslessModeNotifierProvider),
    mode: voiceSessionMode,
  );
  return SessionConnectModelGate.connectUiIsDownloadPhase(
    registry,
    voiceSessionMode,
    includeVision: includeVision,
  );
});

/// Connect-time models are downloading or loading — the Settings checklist
/// ("Downloading AI Models" / "Getting Voice AI Ready") is up. False while
/// Halo or LiveKit is simply not connected.
final connectModelsLoadingProvider = Provider<bool>((ref) {
  return ref.watch(settingsConnectDownloadSectionVisibleProvider) ||
      ref.watch(settingsConnectLoadSectionVisibleProvider);
});

/// Replaces the connection panel after downloads, before voice pipeline ready.
///
/// Sticky until [connectSessionSettledProvider]: keep this panel up across
/// OOM unload gaps and mid-TTS enrollment return. Vision warm must not keep
/// "Getting Voice AI Ready" open after voice models are live.
final settingsConnectLoadSectionVisibleProvider = Provider<bool>((ref) {
  if (!_connectModelUiBaseGates(ref)) {
    return false;
  }
  if (ref.watch(connectSessionSettledProvider)) {
    return false;
  }
  // Connect vision prep (CLIP + Gemma start/park) holds voice: keep the
  // loading panel up until it is done.
  if (ref.watch(
    imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
  )) {
    return true;
  }

  final voiceSessionMode = ref.watch(
    liveKitControllerProvider.select((s) => s.voiceSessionMode),
  );
  final registry = ref.watch(modelRegistryProvider);
  final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
    glasslessPhone: ref.watch(glasslessModeNotifierProvider),
    mode: voiceSessionMode,
  );

  // Download phase owns the surface exclusively.
  if (SessionConnectModelGate.connectUiIsDownloadPhase(
    registry,
    voiceSessionMode,
    includeVision: includeVision,
  )) {
    return false;
  }

  if (SessionConnectModelGate.connectUiIsLoadPhase(
    registry,
    voiceSessionMode,
    includeVision: includeVision,
  )) {
    return true;
  }

  // Hold while VAS connect load still owns the modal (progress callbacks),
  // even if the registry briefly looks ready between unload/reload steps.
  final displayState = ref.watch(
    bluetoothStatusProvider.select((s) => s.displayState),
  );
  if (displayState == ModalDisplayState.aiModelLoading &&
      !SessionConnectModelGate.isVoicePipelineReady(
        registry,
        voiceSessionMode,
        includeVision: includeVision,
      )) {
    return true;
  }

  // Phone never sets ModalDisplayState.aiModelLoading — keep the same
  // checklist chrome sticky across OOM unload/reload gaps so we do not fall
  // back to the glassless Start button with duplicated phase text.
  final glassless = ref.watch(glasslessModeNotifierProvider);
  if (glassless &&
      !SessionConnectModelGate.isVoicePipelineReady(
        registry,
        voiceSessionMode,
        includeVision: includeVision,
      )) {
    return true;
  }

  return false;
});

/// True when connect-time loading is done — LiveKit live and voice models ready.
final connectSessionSettledProvider = Provider<bool>((ref) {
  final displayState = ref.watch(
    bluetoothStatusProvider.select((s) => s.displayState),
  );
  if (isModalInDeviceConnectFlow(displayState)) {
    return false;
  }

  final glassless = ref.watch(glasslessModeNotifierProvider);
  // Phone has no Halo BLE — skip BLE gate. Still wait for room + models.
  if (!glassless) {
    final ble = ref.watch(
      bluetoothControllerProvider.select(
        (s) => (s.connectionState, s.connectedDevice != null),
      ),
    );
    if (ble.$1 != BluetoothConnectionState.connected || !ble.$2) {
      return false;
    }
  }

  final lk = ref.watch(
    liveKitControllerProvider.select((s) => (s.roomStatus, s.voiceSessionMode)),
  );
  if (lk.$1 != RoomConnectionStatus.connected) {
    return false;
  }

  if (ref.watch(isSpeakerEnrollmentBlockingProvider)) {
    return false;
  }

  // Voice resumes only after connect vision prep — not settled before.
  if (ref.watch(
    imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
  )) {
    return false;
  }

  final registry = ref.watch(modelRegistryProvider);
  // Halo + fullOnDevice only; hybrid/cloud/Phone never wait on vision.
  final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
    glasslessPhone: glassless,
    mode: lk.$2,
  );
  if (!SessionConnectModelGate.isVoicePipelineReady(
    registry,
    lk.$2,
    includeVision: includeVision,
  )) {
    return false;
  }

  return ref.watch(speakerEnrollmentSettledProvider);
});

/// Post-connect vision-tier prefetch (after voice session is fully live).
final settingsModelDownloadSectionVisibleProvider = Provider<bool>((ref) {
  if (!VasCapability.isPlatformSupported()) {
    return false;
  }

  if (ref.watch(settingsConnectDownloadSectionVisibleProvider)) {
    return false;
  }
  if (ref.watch(settingsConnectLoadSectionVisibleProvider)) {
    return false;
  }

  // First-run tour (Privacy coach): show download progress before any
  // session exists. Connect sections above still take priority.
  final tourActive = ref.watch(
    postTabWalkthroughProvider.select((s) => s.isWorldMapTourActive),
  );
  // Watched unconditionally, before any early return: dropping this watch
  // mid-connect tripped Riverpod's pausedActiveSubscriptionCount assert.
  final sessionSettled = ref.watch(connectSessionSettledProvider);
  // Tour Privacy coach targets this section: keep it up even when every
  // model is ready.
  if (ref.watch(settingsPrivacyTourStepProvider)) {
    return true;
  }
  if (!tourActive && !sessionSettled) {
    return false;
  }

  final ui = ref.watch(modelPrefetchUiProvider);
  final hasIssues = ref.watch(hasOnDeviceModelIssuesProvider);
  return !ui.isComplete || hasIssues;
});
