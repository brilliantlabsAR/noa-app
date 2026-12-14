import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice_activity_service.dart';

/// Derived NOA voice-session state for connection UI (Halo + Phone).
///
/// Labels stay session-level (Connecting… / Starting… / On). Model download
/// and load detail belongs only in [SettingsConnectModelDownloadSection] /
/// [SettingsConnectModelLoadSection] (and modal [AIModelLoadingContent]).
class NoaSessionReadiness {
  const NoaSessionReadiness({
    required this.compactLabel,
    required this.fullLabel,
    required this.color,
    required this.isStarting,
    required this.isSessionReady,
  });

  final String compactLabel;
  final String fullLabel;
  final Color color;
  final bool isStarting;

  /// True when the user can speak and expect a response (mic + VAS + room live).
  final bool isSessionReady;
}

/// Watches LiveKit, VAS, model load, and mode-switch state for accurate NOA UI.
final noaSessionReadinessProvider = Provider<NoaSessionReadiness>((ref) {
  // Avoid rebuilds on unrelated LiveKit field churn (transcripts, etc.).
  final lk = ref.watch(
    liveKitControllerProvider.select(
      (s) => (
        s.roomStatus,
        s.sessionPhase,
        s.isCaptureSessionActive,
        s.isMicUplinkActive,
        s.voiceSessionMode,
        s.manuallyDisconnected,
        s.device,
      ),
    ),
  );
  final registry = ref.watch(modelRegistryProvider);
  final glassless = ref.watch(glasslessModeNotifierProvider);
  final modelsLoading = !SessionConnectModelGate.isVoicePipelineReady(
    registry,
    lk.$5,
    includeVision: false,
  );
  final vasPhase = ref.watch(
    voiceActivityServiceProvider.select((s) => s.phase),
  );
  final modeSwitch = ref.watch(deviceModeSwitchInProgressProvider);
  final bleState = ref.watch(bluetoothConnectionStateProvider);
  final deviceInStandby = ref.watch(
    standbyCoordinatorProvider.select((s) => s.isInStandby),
  );
  // Only on-charger hold overlays NOA as Off/Standby. After unplug the glasses
  // stay dark until the Halo button, but the room may already be live — do not
  // keep showing Standby (that looked like "tap the phone Device column").
  final chargingHold = ref.watch(
    haloChargingSleepProvider.select((s) => s.isOnCharger),
  );

  return computeNoaSessionReadiness(
    roomStatus: lk.$1,
    sessionPhase: lk.$2,
    isCaptureSessionActive: lk.$3,
    isMicUplinkActive: lk.$4,
    modelsLoading: modelsLoading,
    haloBleActive: _isHaloBleActive(bleState),
    manuallyDisconnected: lk.$6,
    vasPhase: vasPhase,
    glassless: glassless,
    modeSwitch: modeSwitch,
    vasGatedSession: glassless
        ? VasCapability.isOnDeviceListeningSupported()
        : VasCapability.isSupported(lk.$7),
    deviceInStandby: deviceInStandby || chargingHold,
  );
});

bool _isHaloBleActive(BluetoothConnectionState state) {
  switch (state) {
    case BluetoothConnectionState.connected:
    case BluetoothConnectionState.checking:
    case BluetoothConnectionState.connecting:
      return true;
    case BluetoothConnectionState.disconnected:
    case BluetoothConnectionState.offline:
    case BluetoothConnectionState.error:
    case BluetoothConnectionState.scanning:
    case BluetoothConnectionState.uploading:
    case BluetoothConnectionState.firmwareUpdating:
    case BluetoothConnectionState.sleeping:
    case BluetoothConnectionState.deviceReset:
      return false;
  }
}

/// Pure derivation — room connected alone is not "On"; audio + VAS must be live.
NoaSessionReadiness computeNoaSessionReadiness({
  required RoomConnectionStatus roomStatus,
  required SessionPhase sessionPhase,
  required bool isCaptureSessionActive,
  required bool isMicUplinkActive,
  required bool modelsLoading,
  required bool haloBleActive,
  required bool manuallyDisconnected,
  required VoiceActivityPhase vasPhase,
  required bool glassless,
  required bool modeSwitch,
  required bool vasGatedSession,
  bool deviceInStandby = false,
}) {
  if (roomStatus == RoomConnectionStatus.noInternet) {
    return const NoaSessionReadiness(
      compactLabel: 'No network',
      fullLabel: 'No Internet',
      color: Colors.blueGrey,
      isStarting: false,
      isSessionReady: false,
    );
  }

  if (roomStatus == RoomConnectionStatus.failed) {
    return const NoaSessionReadiness(
      compactLabel: 'Failed',
      fullLabel: 'Failed',
      color: Colors.red,
      isStarting: false,
      isSessionReady: false,
    );
  }

  // Charging-hold drops the room while BLE stays up. Do not show Connecting…
  // from the models-loading heuristic — NOA is Off until unplug rejoins.
  if (!glassless &&
      deviceInStandby &&
      roomStatus == RoomConnectionStatus.disconnected) {
    return const NoaSessionReadiness(
      compactLabel: 'Off',
      fullLabel: 'Disconnected',
      color: Colors.grey,
      isStarting: false,
      isSessionReady: false,
    );
  }

  if (roomStatus == RoomConnectionStatus.disconnected) {
    final joinInProgress =
        haloBleActive &&
        vasGatedSession &&
        !manuallyDisconnected &&
        (modelsLoading ||
            sessionPhase == SessionPhase.initializing ||
            sessionPhase == SessionPhase.joining);

    if (joinInProgress) {
      return const NoaSessionReadiness(
        compactLabel: 'Connecting…',
        fullLabel: 'Connecting to NOA…',
        color: Colors.orange,
        isStarting: true,
        isSessionReady: false,
      );
    }

    return const NoaSessionReadiness(
      compactLabel: 'Off',
      fullLabel: 'Disconnected',
      color: Colors.grey,
      isStarting: false,
      isSessionReady: false,
    );
  }

  // Mid-session ICE/media heal — distinct from first join "Connecting…".
  if (roomStatus == RoomConnectionStatus.reconnecting) {
    return const NoaSessionReadiness(
      compactLabel: 'Reconnecting…',
      fullLabel: 'Reconnecting…',
      color: Colors.orange,
      isStarting: true,
      isSessionReady: false,
    );
  }

  final connecting =
      roomStatus == RoomConnectionStatus.connecting ||
      roomStatus == RoomConnectionStatus.preparing;

  if (connecting) {
    return const NoaSessionReadiness(
      compactLabel: 'Connecting…',
      fullLabel: 'Connecting to NOA…',
      color: Colors.orange,
      isStarting: true,
      isSessionReady: false,
    );
  }

  final audioLive = glassless ? isMicUplinkActive : isCaptureSessionActive;
  final voiceFrameLive =
      sessionPhase == SessionPhase.capturing ||
      sessionPhase == SessionPhase.conversing;
  final vasVoiceLive =
      vasPhase == VoiceActivityPhase.listening ||
      vasPhase == VoiceActivityPhase.conversing;

  if (!glassless &&
      deviceInStandby &&
      roomStatus == RoomConnectionStatus.connected) {
    // Stale charging/standby flags must not hide an active conversation.
    final voiceLive = audioLive && voiceFrameLive && vasVoiceLive;
    if (!voiceLive) {
      return const NoaSessionReadiness(
        compactLabel: 'Standby',
        fullLabel: 'Standby',
        color: Colors.orange,
        isStarting: false,
        isSessionReady: false,
      );
    }
  }

  final tearingDown =
      modeSwitch ||
      sessionPhase == SessionPhase.leaving ||
      sessionPhase == SessionPhase.joining;

  final vasStillBooting =
      vasGatedSession &&
      (vasPhase == VoiceActivityPhase.inactive ||
          vasPhase == VoiceActivityPhase.loading);

  // LiveKit connected — voice pipeline (models, mic, VAS) still booting.
  final isStarting =
      tearingDown ||
      modelsLoading ||
      !audioLive ||
      !voiceFrameLive ||
      vasStillBooting;

  if (isStarting) {
    return const NoaSessionReadiness(
      compactLabel: 'Starting…',
      fullLabel: 'Starting session…',
      color: Colors.orange,
      isStarting: true,
      isSessionReady: false,
    );
  }

  final conversing =
      sessionPhase == SessionPhase.conversing ||
      vasPhase == VoiceActivityPhase.conversing;

  if (conversing) {
    return const NoaSessionReadiness(
      compactLabel: 'On',
      fullLabel: 'Conversing',
      color: Colors.green,
      isStarting: false,
      isSessionReady: true,
    );
  }

  return const NoaSessionReadiness(
    compactLabel: 'On',
    fullLabel: 'Listening',
    color: Colors.green,
    isStarting: false,
    isSessionReady: true,
  );
}
