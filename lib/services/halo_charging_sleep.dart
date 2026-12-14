import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/halo_charging_sleep_policy.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';

export 'package:noa/services/halo_charging_sleep_policy.dart';

final haloChargingSleepProvider =
    NotifierProvider<HaloChargingSleep, HaloChargingSleepState>(
      HaloChargingSleep.new,
    );

/// Plug → dark charging hold. Unplug → stay dark until button. Not voice-idle
/// standby (listen-on-wake, photos, 15s silence clock).
class HaloChargingSleep extends Notifier<HaloChargingSleepState> {
  static final _log = Logger('HaloChargingSleep');

  bool _enterInFlight = false;
  Timer? _entryConfirmTimer;
  Timer? _postWakeTimer;
  DateTime? _wakeCooldownUntil;

  @override
  HaloChargingSleepState build() {
    ref.onDispose(() {
      _entryConfirmTimer?.cancel();
      _postWakeTimer?.cancel();
    });
    // Observer only: the background coordinator and Live Activity listen to
    // this provider, and their dependents read the VAS. A ref.listen on the
    // VAS here would put the VAS inside its own dependency loop.
    final vasPhaseSub = ref.container.listen<VoiceActivityPhase>(
      voiceActivityServiceProvider.select((s) => s.phase),
      (was, next) {
        if (next == VoiceActivityPhase.listening) {
          unawaited(enterIfChargerIdleListening());
        }
      },
    );
    ref.onDispose(vasPhaseSub.close);
    return const HaloChargingSleepState();
  }

  /// 0x0C charging bit from Halo. Do not [ref.listen] device controller (cycle).
  void onChargerChanged({required bool wasCharging, required bool isCharging}) {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    state = state.copyWith(chargerPlugged: isCharging);
    if (!wasCharging && isCharging) {
      ref.read(standbyCoordinatorProvider.notifier).markChargingOwnsDevice();
      unawaited(enterIfChargerIdleListening());
    }
    if (wasCharging && !isCharging) {
      if (state.isAsleep) {
        unawaited(_onUnplug());
      } else {
        ref.read(standbyCoordinatorProvider.notifier).clearChargingOwnsDevice();
        // No hold but LiveKit may still be parked from plug-in — resume it.
        _resumeLiveKitIfStalePause(reason: 'unplug_without_hold');
      }
    }
  }

  /// Lua `App started` — Halo is awake; clear stale charging hold / LiveKit pause.
  void onDeviceLuaRestarted() {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    _cancelEntryWatchdog();
    if (state.isAsleep) {
      _log.info(
        '[ChargingSleep] Lua restarted while ${state.phase.name} — hold cleared',
      );
      state = state.copyWith(phase: HaloChargingSleepPhase.idle);
      _armPostWakeCooldown();
    }
    ref.read(standbyCoordinatorProvider.notifier).clearChargingOwnsDevice();
    // Unblock only — post-connection setup will initialize LiveKit.
    ref
        .read(liveKitControllerProvider.notifier)
        .releaseChargingPause(reason: 'lua_restart');
  }

  /// Non-button hold end — resume LiveKit if still parked.
  void _resumeLiveKitIfStalePause({required String reason}) {
    final lk = ref.read(liveKitControllerProvider.notifier);
    if (!lk.liveKitPausedForCharging) {
      return;
    }
    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      lk.releaseChargingPause(reason: reason);
      return;
    }
    _log.info('[ChargingSleep] Resuming LiveKit capture ($reason)');
    unawaited(
      lk.ensureCapturingAfterStandbyWake(device).catchError((Object e) {
        _log.warning('[ChargingSleep] Resume after $reason failed: $e');
      }),
    );
  }

  /// Lua `Entering charging standby`.
  Future<void> onDeviceEnteredChargingSleep() async {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    _cancelEntryWatchdog();
    ref.read(standbyCoordinatorProvider.notifier).yieldToChargingSleep();
    ref
        .read(voiceActivityServiceProvider.notifier)
        .discardStandbyPendingAudio();
    ref
        .read(voiceActivityServiceProvider.notifier)
        .markDeviceStandbyConfirmed();
    if (state.phase != HaloChargingSleepPhase.onCharger) {
      state = state.copyWith(
        phase: HaloChargingSleepPhase.onCharger,
        chargerPlugged: true,
      );
    }
    _log.info('[ChargingSleep] Device confirmed charging hold');
    _leaveLiveKitIfNeeded();
  }

  Future<void> enterIfChargerIdleListening() async {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (!state.chargerPlugged || !state.isIdle || _enterInFlight) {
      return;
    }
    if (_inWakeCooldown) {
      _log.info('[ChargingSleep] Entry blocked (post-wake cooldown)');
      return;
    }
    final blocked = _blockReason();
    if (blocked != null) {
      _log.info('[ChargingSleep] Entry blocked ($blocked) — will retry');
      return;
    }

    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return;
    }

    _enterInFlight = true;
    ref.read(standbyCoordinatorProvider.notifier).yieldToChargingSleep();
    state = state.copyWith(phase: HaloChargingSleepPhase.onCharger);

    _log.info('[ChargingSleep] Charger connected — entering deep sleep');

    try {
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .pauseForDeviceStandby();
      await ref
          .read(deviceControllerProvider.notifier)
          .sendStandby(device, listenOnWake: false);
      ref
          .read(voiceActivityServiceProvider.notifier)
          .discardStandbyPendingAudio();
      _leaveLiveKitIfNeeded();
      if (state.phase == HaloChargingSleepPhase.onCharger) {
        _startEntryWatchdog();
      }
    } catch (e, st) {
      _log.warning('[ChargingSleep] Failed to enter: $e', e, st);
      _cancelEntryWatchdog();
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .cancelDeviceStandbyPause();
      state = state.copyWith(phase: HaloChargingSleepPhase.idle);
    } finally {
      _enterInFlight = false;
    }
  }

  Future<void> onKeepalive({required int source}) async {
    if (!state.isAsleep) {
      return;
    }
    if (StandbyKeepaliveSource.isHeartbeatOnly(source)) {
      ref.read(bluetoothControllerProvider.notifier).recordDeviceActivity();
      return;
    }
    if (source != StandbyKeepaliveSource.button) {
      ref.read(bluetoothControllerProvider.notifier).recordDeviceActivity();
      _log.info(
        '[ChargingSleep] Ignoring keepalive '
        '${StandbyKeepaliveSource.label(source)}',
      );
      return;
    }

    _log.info('[ChargingSleep] Button — waking from charging hold');
    _cancelEntryWatchdog();
    state = state.copyWith(phase: HaloChargingSleepPhase.idle);
    _armPostWakeCooldown();
    await ref
        .read(standbyCoordinatorProvider.notifier)
        .completeWakeFromChargingHold(
          wakeSource: StandbyKeepaliveSource.button,
        );
  }

  /// Lua `Wake layout ready` (or equivalent) — glasses left charging hold.
  void onGlassesWokeFromHold() {
    if (state.isIdle) {
      return;
    }
    _log.info('[ChargingSleep] Glasses awake — charging hold cleared');
    _cancelEntryWatchdog();
    state = state.copyWith(phase: HaloChargingSleepPhase.idle);
    _armPostWakeCooldown();
    ref.read(standbyCoordinatorProvider.notifier).clearChargingOwnsDevice();
    _resumeLiveKitIfStalePause(reason: 'wake_layout_ready');
  }

  Future<void> _onUnplug() async {
    if (!state.isAsleep) {
      return;
    }
    state = state.copyWith(phase: HaloChargingSleepPhase.awaitingTap);
    _log.info('[ChargingSleep] Unplug — stay asleep until button tap');
    if (!shouldRejoinLiveKitAfterChargerUnplug(
      glassless: ref.read(glasslessModeNotifierProvider),
      chargingSleepAsleep: true,
      manuallyDisconnected: ref
          .read(liveKitControllerProvider)
          .manuallyDisconnected,
      liveKitPausedForCharging: ref
          .read(liveKitControllerProvider.notifier)
          .liveKitPausedForCharging,
    )) {
      return;
    }
    await ref
        .read(liveKitControllerProvider.notifier)
        .rejoinLiveKitRoomAfterCharging();
  }

  void _leaveLiveKitIfNeeded() {
    if (!shouldLeaveLiveKitForChargingSleep(
      glassless: ref.read(glasslessModeNotifierProvider),
    )) {
      return;
    }
    unawaited(
      ref
          .read(liveKitControllerProvider.notifier)
          .leaveLiveKitRoomForCharging(),
    );
  }

  void _startEntryWatchdog() {
    _entryConfirmTimer?.cancel();
    _entryConfirmTimer = Timer(StandbyConfig.standbyEntryConfirmTimeout, () {
      _entryConfirmTimer = null;
      if (state.phase != HaloChargingSleepPhase.onCharger) {
        return;
      }
      if (state.chargerPlugged) {
        _log.warning(
          '[ChargingSleep] Confirm timed out — keeping hold (Lua likely in '
          'frame.standby)',
        );
        _leaveLiveKitIfNeeded();
        return;
      }
      _log.warning('[ChargingSleep] Confirm timed out — rolling back');
      unawaited(_rollback());
    });
  }

  void _cancelEntryWatchdog() {
    _entryConfirmTimer?.cancel();
    _entryConfirmTimer = null;
  }

  bool get _inWakeCooldown {
    final until = _wakeCooldownUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  void _armPostWakeCooldown() {
    _wakeCooldownUntil = DateTime.now().add(
      StandbyConfig.postWakeStandbyCooldown,
    );
    _postWakeTimer?.cancel();
    _postWakeTimer = Timer(StandbyConfig.postWakeStandbyCooldown, () {
      _postWakeTimer = null;
      _wakeCooldownUntil = null;
      unawaited(enterIfChargerIdleListening());
    });
  }

  Future<void> _rollback() async {
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .cancelDeviceStandbyPause();
    state = state.copyWith(phase: HaloChargingSleepPhase.idle);
  }

  String? _blockReason() {
    if (isDeviceModeSwitchInProgress()) {
      return 'device mode switch';
    }
    if (!VasCapability.isSupported()) {
      return 'VAS not supported';
    }
    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return 'no device';
    }
    if (ref.read(bluetoothControllerProvider).connectionState !=
        BluetoothConnectionState.connected) {
      return 'bt not connected';
    }
    final vasPhase = ref.read(voiceActivityServiceProvider).phase;
    if (vasPhase != VoiceActivityPhase.listening) {
      return 'vas phase=$vasPhase';
    }
    if (ref.read(appOverlayManagerProvider)) {
      return 'overlay';
    }
    if (ref.read(simpleExecutionStateNotifierProvider).isRunning) {
      return 'program running';
    }
    if (ref.read(encounterControllerProvider).status != EncounterStatus.idle) {
      return 'encounter';
    }
    if (ref.read(agentSpeakingProvider)) {
      return 'agent speaking';
    }
    return null;
  }
}
