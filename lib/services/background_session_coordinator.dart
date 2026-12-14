import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/halo_session_ui_status.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/core/utils/halo_ble_keep_alive.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('BackgroundSessionCoordinator');

enum DisconnectReason {
  manual, // User tapped Noa button to disconnect
  autoTimeout, // Silence duration exceeded
  haloDropped, // BLE connection lost
  rejoining, // LiveKit dropped but a soft rejoin is pending — not a disconnect
  other,
}

/// Immutable snapshot of the Halo-gated background policy.
class BackgroundSessionState {
  const BackgroundSessionState({
    this.haloLinked = false,
    this.sessionKeepAliveActive = false,
    this.wasNoaConnectedBefore = false,
    this.lastDisconnectReason = DisconnectReason.other,
  });

  /// Halo glasses are BLE-connected — the single gate for all background
  /// parity behavior (WS heartbeat, keep-alive, FGS, model loads).
  final bool haloLinked;

  /// The session-scoped keep-alive hold (iOS silent engine + voice session)
  /// is currently held by the coordinator.
  final bool sessionKeepAliveActive;

  /// Tracks whether Noa was ever connected in this session.
  /// Used to distinguish between "never connected" and "was connected then disconnected".
  final bool wasNoaConnectedBefore;

  /// Reason for the most recent disconnect (manual, timeout, etc).
  final DisconnectReason lastDisconnectReason;

  BackgroundSessionState copyWith({
    bool? haloLinked,
    bool? sessionKeepAliveActive,
    bool? wasNoaConnectedBefore,
    DisconnectReason? lastDisconnectReason,
  }) {
    return BackgroundSessionState(
      haloLinked: haloLinked ?? this.haloLinked,
      sessionKeepAliveActive:
          sessionKeepAliveActive ?? this.sessionKeepAliveActive,
      wasNoaConnectedBefore:
          wasNoaConnectedBefore ?? this.wasNoaConnectedBefore,
      lastDisconnectReason: lastDisconnectReason ?? this.lastDisconnectReason,
    );
  }
}

/// Single owner of "background parity active": everything that keeps the app
/// alive while locked is gated on Halo being BLE-connected, and the heavy
/// audio-session hold is further scoped to an active voice session.
///
/// - iOS: session-scoped [HaloBleKeepAlive] hold (silent engine + audio
///   session) from mic-start until session end + grace, so lock screen never
///   freezes the isolate mid-conversation. Per-TTS holds in TtsAudioService
///   remain as a refcounted fallback.
/// - Android: process survival comes from the connected-device foreground
///   service; this coordinator only mirrors session status into its
///   notification.
/// - Realtime WS: re-applies the Halo-gated heartbeat policy when Halo
///   connects/disconnects while already backgrounded.
class BackgroundSessionCoordinator extends Notifier<BackgroundSessionState> {
  /// Rides out soft rejoins / brief idle gaps without dropping the audio
  /// session (restarting it on lock screen may not succeed).
  static const _releaseGrace = Duration(seconds: 10);

  Timer? _releaseTimer;
  String? _lastNotificationStatus;

  @override
  BackgroundSessionState build() {
    ref.listen(
      bluetoothControllerProvider.select((s) => s.connectedDevice?.type),
      (previous, next) {
        _onHaloLinkChanged(next == BrilliantDeviceType.halo);
      },
    );
    // Observer only: LiveKit reads this coordinator (session keep-alive),
    // so no graph edge back to LiveKit — container subscription.
    final lkFrameSub = ref.container.listen(
      liveKitControllerProvider.select((s) => s.sessionPhase),
      (previous, next) => _evaluate(),
    );
    ref.onDispose(lkFrameSub.close);
    ref.listen(agentSpeakingProvider, (previous, next) {
      _updateAndroidNotification();
    });
    ref.listen(conversationCoordinatorProvider, (previous, next) {
      _updateAndroidNotification();
    });
    ref.listen(
      chatOverlayNotifierProvider.select((s) => s.isTyping),
      (previous, next) => _updateAndroidNotification(),
    );
    ref.listen(agentToolActivityProvider, (previous, next) {
      _updateAndroidNotification();
    });
    ref.listen(
      deviceControllerProvider.select((s) => s.isCharging),
      (previous, next) => _updateAndroidNotification(),
    );
    ref.listen(
      haloChargingSleepProvider.select((s) => s.isOnCharger),
      (previous, next) => _updateAndroidNotification(),
    );
    ref.listen(
      standbyCoordinatorProvider.select((s) => s.isInStandby),
      (previous, next) => _updateAndroidNotification(),
    );
    ref.listen(
      isNoteTakingActiveProvider,
      (previous, next) => _updateAndroidNotification(),
    );
    ref.onDispose(() {
      _releaseTimer?.cancel();
      unawaited(HaloBleKeepAlive.forceStop(reason: 'coordinator_disposed'));
    });

    final haloLinked =
        ref.read(bluetoothControllerProvider).connectedDevice?.type ==
        BrilliantDeviceType.halo;
    return BackgroundSessionState(haloLinked: haloLinked);
  }

  /// True while background parity (Halo-gated persistence) is allowed.
  bool get isParityActive => state.haloLinked;

  /// Called from the main.dart lifecycle hub on every lifecycle change.
  void handleAppLifecycleState(AppLifecycleState lifecycle) {
    _evaluate();
  }

  void _onHaloLinkChanged(bool linked) {
    if (state.haloLinked == linked) {
      return;
    }
    state = state.copyWith(haloLinked: linked);
    _log.info('[BG_SESSION] Halo link changed → linked=$linked');

    // Halo connect/disconnect while backgrounded must re-apply the WS policy.
    ref
        .read(realtimeConnectionServiceProvider.notifier)
        .reevaluateBackgroundPolicy();

    if (!linked) {
      _releaseTimer?.cancel();
      _releaseTimer = null;
      if (state.sessionKeepAliveActive) {
        state = state.copyWith(
          sessionKeepAliveActive: false,
          lastDisconnectReason: DisconnectReason.haloDropped,
        );
      }
      // BLE is gone — drop every hold immediately (TTS holds included).
      unawaited(HaloBleKeepAlive.forceStop(reason: 'halo_disconnected'));
      _lastNotificationStatus = null;
      return;
    }

    _evaluate();
  }

  void _evaluate() {
    final sessionPhase = ref.read(liveKitControllerProvider).sessionPhase;
    final sessionRunning =
        sessionPhase == SessionPhase.joining ||
        sessionPhase == SessionPhase.capturing ||
        sessionPhase == SessionPhase.conversing;
    final desired = state.haloLinked && sessionRunning;

    if (desired) {
      _releaseTimer?.cancel();
      _releaseTimer = null;
      if (!state.sessionKeepAliveActive) {
        state = state.copyWith(
          sessionKeepAliveActive: true,
          wasNoaConnectedBefore: true,
          lastDisconnectReason: DisconnectReason.other,
        );
        _log.info('[BG_SESSION] Session keep-alive ON (frame=$sessionPhase)');
        unawaited(
          HaloBleKeepAlive.acquire(
            reason: 'session',
            sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
          ),
        );
      }
    } else if (state.sessionKeepAliveActive && _releaseTimer == null) {
      _releaseTimer = Timer(_releaseGrace, _releaseSessionHold);
      _log.fine(
        '[BG_SESSION] Session idle (frame=$sessionPhase) — release in '
        '${_releaseGrace.inSeconds}s unless it resumes',
      );
    }

    _updateAndroidNotification();
  }

  void _releaseSessionHold() {
    _releaseTimer = null;
    if (!state.sessionKeepAliveActive) {
      return;
    }
    var reason = DisconnectReason.autoTimeout;
    try {
      if (ref.read(liveKitControllerProvider.notifier).isSoftRejoinPending) {
        reason = DisconnectReason.rejoining;
      }
    } catch (_) {}
    state = state.copyWith(
      sessionKeepAliveActive: false,
      lastDisconnectReason: reason,
    );
    _log.info(
      '[BG_SESSION] Session keep-alive OFF (grace elapsed, reason=${reason.name})',
    );
    unawaited(HaloBleKeepAlive.release(reason: 'session'));
  }

  /// Set disconnect reason to manual when user taps the Noa button.
  void setManualDisconnect() {
    if (state.sessionKeepAliveActive) {
      state = state.copyWith(lastDisconnectReason: DisconnectReason.manual);
      _log.info('[BG_SESSION] Manual disconnect requested via Noa button');
    }
  }

  /// Mirrors session status into the Android FGS notification
  /// (Say Hey Noa / listening / thinking / speaking), updating only on change.
  void _updateAndroidNotification() {
    if (!Platform.isAndroid || !state.haloLinked) {
      return;
    }

    final lk = ref.read(liveKitControllerProvider);
    final toolLabel = ref.read(agentToolActivityProvider);
    final deviceState = ref.read(deviceControllerProvider);
    final chargingSleep = ref.read(haloChargingSleepProvider);
    final isCharging = deviceState.isCharging || chargingSleep.isOnCharger;
    final isStandby = ref.read(standbyCoordinatorProvider).isInStandby;
    final isNoteTakingActive = ref.read(isNoteTakingActiveProvider);

    final statusKey = HaloSessionUiStatus.resolve(
      sessionPhase: lk.sessionPhase,
      agentSpeaking: ref.read(agentSpeakingProvider),
      phase: ref.read(conversationCoordinatorProvider),
      overlayTyping: ref.read(chatOverlayNotifierProvider).isTyping,
      voiceSessionMode: lk.voiceSessionMode,
      toolActivityActive: toolLabel != null && toolLabel.isNotEmpty,
      isStandby: isStandby,
      isCharging: isCharging,
      isNoteTakingActive: isNoteTakingActive,
    );
    final status = HaloSessionUiStatus.androidNotificationText(statusKey);

    if (status == _lastNotificationStatus) {
      return;
    }
    _lastNotificationStatus = status;

    final deviceName = ref.read(bluetoothControllerProvider).deviceName;
    updateSessionNotification(status: status, deviceName: deviceName);
  }
}

final backgroundSessionCoordinatorProvider =
    NotifierProvider<BackgroundSessionCoordinator, BackgroundSessionState>(
      BackgroundSessionCoordinator.new,
    );
