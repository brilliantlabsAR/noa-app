import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/onboarding/providers/vision_setup_wait_provider.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice_activity_service.dart';

/// Whether the tutorial [NoaTutorialStep.modelDownload] step can auto-advance.
///
/// Post-login session load keeps models resident; disk checkpoint or VAS
/// listening/ready also satisfies this gate.
bool isTutorialVasModelsReady(Ref ref) {
  if (areVasSessionModelsReady(ref.read(modelRegistryProvider))) {
    return true;
  }

  final checkpoint = ref.read(modelPrefetchCoordinatorProvider).checkpoint;
  if (checkpoint.isPrefetchCompleteForCurrentRevision) {
    return true;
  }

  final vasPhase = ref.read(voiceActivityServiceProvider).phase;
  if (vasPhase == VoiceActivityPhase.ready ||
      vasPhase == VoiceActivityPhase.listening ||
      vasPhase == VoiceActivityPhase.conversing) {
    return true;
  }

  final bt = ref.read(bluetoothStatusProvider);
  final connected =
      ref.read(bluetoothControllerProvider).connectionState ==
      BluetoothConnectionState.connected;
  if (connected && bt.progress >= 1.0) {
    return true;
  }

  final registry = ref.read(modelRegistryProvider);
  return vasRequiredSessionModelIds(
    speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
  ).every((id) => registry[id]?.isReady ?? false);
}

/// Voice models Speaker ID needs (VAD / speaker ID / Whisper / TTS).
///
/// Vision is left out on purpose: enrollment never uses it, and its download
/// keeps going in the background while the user enrolls (its NPU warm waits
/// until enrollment ends). Setup then holds on
/// [isHaloVisionDownloadPending] before it finishes. A device with no voice
/// path (Frame) returns true so callers do not stall.
bool areSpeakerIdVoiceModelsReady(Ref ref) {
  final device =
      ref.read(deviceControllerProvider).device ??
      ref.read(bluetoothControllerProvider).connectedDevice;
  if (!VasCapability.isSupported(device)) {
    return true;
  }
  return SessionConnectModelGate.isVoicePipelineReady(
    ref.read(modelRegistryProvider),
    VoiceSessionMode.resolve(),
    includeVision: false,
  );
}

/// A voice model needed before Speaker ID failed to download or load, so
/// waiting on [areSpeakerIdVoiceModelsReady] would never end.
bool hasSpeakerIdVoiceModelError(Ref ref) {
  return _hasConnectModelError(ref, includeVision: false);
}

/// Halo full on-device: voice is set up but the vision models (VLM / CLIP /
/// Gemma) are not on disk yet. Setup waits here after enrollment so the user
/// leaves it with everything ready. False on Phone, hybrid, Frame, once a
/// connect model failed, or once the wait cap gave up (waiting would never
/// end).
bool isHaloVisionDownloadPending(Ref ref) {
  if (ref.read(visionSetupWaitGaveUpProvider)) {
    return false;
  }
  return isHaloVisionDownloadIncomplete(ref);
}

/// [isHaloVisionDownloadPending] without the wait cap — whether the vision
/// models are really still missing.
bool isHaloVisionDownloadIncomplete(Ref ref) {
  final device =
      ref.read(deviceControllerProvider).device ??
      ref.read(bluetoothControllerProvider).connectedDevice;
  if (!VasCapability.isSupported(device)) {
    return false;
  }
  final mode = VoiceSessionMode.resolve();
  final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
    glasslessPhone: ref.read(glasslessModeNotifierProvider),
    mode: mode,
  );
  if (!includeVision) {
    return false;
  }
  if (_hasConnectModelError(ref, includeVision: true)) {
    return false;
  }
  final registry = ref.read(modelRegistryProvider);
  // Vision models only: whether voice is resident right now does not matter.
  final voiceOnly = SessionConnectModelGate.connectUiModelOrder(
    mode,
    includeVision: false,
  ).toSet();
  final vision = SessionConnectModelGate.connectUiModelOrder(mode)
      .where((id) => !voiceOnly.contains(id));
  // Waiting on Wi-Fi, a cellular OK or the network: no progress until the
  // user acts elsewhere, so setup does not hold for it (it downloads later).
  if (vision.any((id) => _waitsOnUser(registry[id]?.activity))) {
    return false;
  }
  final checkpoint = ModelPrefetchCheckpoint();
  return vision.any(
    (id) => !SessionConnectModelGate.isConnectModelSatisfied(
      id,
      registry,
      checkpoint,
    ),
  );
}

bool _hasConnectModelError(Ref ref, {required bool includeVision}) {
  final device =
      ref.read(deviceControllerProvider).device ??
      ref.read(bluetoothControllerProvider).connectedDevice;
  if (!VasCapability.isSupported(device)) {
    return false;
  }
  final registry = ref.read(modelRegistryProvider);
  return SessionConnectModelGate.connectUiModelOrder(
    VoiceSessionMode.resolve(),
    includeVision: includeVision,
  ).any((id) => registry[id]?.hasError ?? false);
}

bool _waitsOnUser(ModelActivity? activity) {
  return activity == ModelActivity.waitingForWifi ||
      activity == ModelActivity.waitingForConfirmation ||
      activity == ModelActivity.waitingForNetwork;
}
