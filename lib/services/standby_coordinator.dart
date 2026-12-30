import 'dart:async';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/providers/standby_settings_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/halo_text_hold.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'standby_coordinator.g.dart';

/// Device standby lifecycle driven by VAS voice-idle detection.
enum StandbyCoordinatorPhase { idle, entering, inStandby, waking }

/// Why Halo entered voice-idle / manual device standby.
enum StandbyReason { voiceIdle, manual }

class StandbyCoordinatorState {
  const StandbyCoordinatorState({
    this.phase = StandbyCoordinatorPhase.idle,
    this.listenOnWakeUsed = false,
    this.reason = StandbyReason.voiceIdle,
  });

  final StandbyCoordinatorPhase phase;
  final bool listenOnWakeUsed;
  final StandbyReason reason;

  bool get isInStandby =>
      phase == StandbyCoordinatorPhase.inStandby ||
      phase == StandbyCoordinatorPhase.entering;

  StandbyCoordinatorState copyWith({
    StandbyCoordinatorPhase? phase,
    bool? listenOnWakeUsed,
    StandbyReason? reason,
  }) {
    return StandbyCoordinatorState(
      phase: phase ?? this.phase,
      listenOnWakeUsed: listenOnWakeUsed ?? this.listenOnWakeUsed,
      reason: reason ?? this.reason,
    );
  }
}

@Riverpod(keepAlive: true)
class StandbyCoordinator extends _$StandbyCoordinator {
  static final _log = Logger('StandbyCoordinator');

  /// Last confirmed speech (VAD ≥ threshold). Drives voice-idle standby timing.
  DateTime? _lastSpeechAt;
  DateTime? _standbyBlockedUntil;
  int _displayStressTestHoldCount = 0;
  DateTime? _postWakeSpeechIgnoreUntil;
  bool _enterInFlight = false;
  bool _wakeInFlight = false;

  /// Charging-sleep coordinator owns Halo — voice-idle standby must not run.
  bool _chargingOwnsDevice = false;

  /// True while photo timer woke the device and will re-enter standby after shot.
  bool _photoStandbyCycleActive = false;

  /// The firmware acks a phone-initiated wake with a button-source keepalive
  /// ~100 ms later. Inside this window during a photo cycle that keepalive is
  /// the ack, not a user press.
  DateTime? _photoWakeAckUntil;
  static const _photoWakeAckWindow = Duration(seconds: 3);

  DateTime? _lastBlockLogAt;
  String? _lastBlockReason;
  DateTime? _lastIdleProgressLogAt;

  /// When capturing UI first blocked standby (non-idle-hint). After grace,
  /// restore "Say Hey Noa" so the silence clock can advance.
  DateTime? _capturingDisplayBlockStartedAt;
  static const _capturingDisplayBlockGrace = Duration(seconds: 45);
  Timer? _entryConfirmTimer;
  Timer? _deferredDisplayRestoreTimer;
  ProviderSubscription<RoomConnectionStatus>? _deferredLkDisplaySub;

  /// TTS / cloud downlink asked to wake — skip capturing HUD restore (GATT).
  bool _skipPostWakeDisplayRestore = false;

  /// Halo button woke the device — open a note once capturing is restored.
  bool _noteTakingRequestedOnWake = false;

  @override
  StandbyCoordinatorState build() {
    ref.onDispose(_cancelDeferredPostWakeDisplayRestore);
    ref.listen<bool>(appOverlayManagerProvider, (wasActive, isActive) {
      if (isActive) {
        _lastSpeechAt = null;
      }
    });
    ref.listen<bool>(agentSpeakingProvider, (wasSpeaking, isSpeaking) {
      if (isSpeaking && wasSpeaking != true && state.isInStandby) {
        unawaited(wakeForSpeech());
      }
    });

    return const StandbyCoordinatorState();
  }

  void _cancelDeferredPostWakeDisplayRestore() {
    _deferredDisplayRestoreTimer?.cancel();
    _deferredDisplayRestoreTimer = null;
    _deferredLkDisplaySub?.close();
    _deferredLkDisplaySub = null;
  }

  /// Bust layout cache immediately, then restore glass when LiveKit settles.
  void _scheduleDeferredPostWakeDisplayRestore() {
    _cancelDeferredPostWakeDisplayRestore();
    ref
        .read(displayControllerProvider.notifier)
        .invalidateLayoutCache(reason: 'standby-wake-lk-busy');
    _log.info(
      '[Standby] Scheduling deferred display restore — waiting for LiveKit',
    );

    // Container subscription: LiveKit reads this coordinator, so a ref.listen
    // here would be a circular dependency while the deferred restore waits.
    _deferredLkDisplaySub = ref.container.listen<RoomConnectionStatus>(
      liveKitControllerProvider.select((s) => s.roomStatus),
      (previous, next) {
        if (next == RoomConnectionStatus.connected) {
          _cancelDeferredPostWakeDisplayRestore();
          unawaited(
            _runPostWakeDisplayRestore(reason: 'deferred-lk-connected'),
          );
        }
      },
    );

    // If LiveKit already connected when we deferred, restore on next microtask.
    if (ref.read(liveKitControllerProvider).roomStatus ==
        RoomConnectionStatus.connected) {
      _cancelDeferredPostWakeDisplayRestore();
      scheduleMicrotask(() {
        unawaited(
          _runPostWakeDisplayRestore(reason: 'deferred-already-connected'),
        );
      });
      return;
    }

    _deferredDisplayRestoreTimer = Timer(const Duration(seconds: 8), () {
      _log.warning(
        '[Standby] Deferred display restore timed out — forcing resync',
      );
      _cancelDeferredPostWakeDisplayRestore();
      unawaited(_runPostWakeDisplayRestore(reason: 'deferred-timeout'));
    });
  }

  Future<void> _runPostWakeDisplayRestore({required String reason}) async {
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      return;
    }
    if (_shouldSkipPostWakeDisplayRestore()) {
      _noteTakingRequestedOnWake = false;
      _log.info(
        '[Standby] Post-wake display restore skipped ($reason) — speech owns GATT',
      );
      return;
    }
    final startNote = _noteTakingRequestedOnWake;
    _noteTakingRequestedOnWake = false;
    _log.info('[Standby] Post-wake display restore ($reason)');
    try {
      if (!VasCapability.isSupported(device)) {
        await ref
            .read(liveKitControllerProvider.notifier)
            .enterConversingPhase();
        return;
      }

      final vasPhase = ref.read(voiceActivityServiceProvider).phase;
      final lkState = ref.read(liveKitControllerProvider).sessionPhase;
      if (vasPhase == VoiceActivityPhase.conversing ||
          lkState == SessionPhase.conversing) {
        // Glass was cleared on standby — restore mode chrome (not speech layout).
        await ref
            .read(displayControllerProvider.notifier)
            .enterConversingState(capturingDot: false);
        return;
      }

      await ref
          .read(liveKitControllerProvider.notifier)
          .enterCapturingPhase(updateDisplay: false);
      if (startNote) {
        // Button wake → straight into note-taking; its HUD replaces the
        // idle capturing hint.
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .startNoteTakingFromButton(reason: 'standby_button_wake');
        return;
      }
      // Timed restore — do not block wake completion on GATT stalls.
      unawaited(
        ref
            .read(displayControllerProvider.notifier)
            .restoreCapturingHintAfterStandbyWake()
            .catchError((Object e) {
              _log.warning('[Standby] Display restore after wake failed: $e');
            }),
      );
    } catch (e) {
      _log.warning('[Standby] Display restore after wake failed: $e');
      if (VasCapability.isSupported(device)) {
        await ref
            .read(displayControllerProvider.notifier)
            .forceResyncDisplay(reason: 'standby-wake-restore-failed');
      } else {
        await ref
            .read(displayControllerProvider.notifier)
            .enterConversingState(capturingDot: true);
      }
    }
  }

  void _armSilenceClock() {
    _lastSpeechAt = DateTime.now();
  }

  /// Whether the silence clock may run in the current capturing display state.
  bool _canArmSilenceClockForCapturingDisplay() {
    if (!_isCapturingMode()) {
      return true;
    }
    return ref
        .read(displayControllerProvider.notifier)
        .isShowingCapturingIdleHint();
  }

  void _armSilenceClockIfAllowed() {
    if (!_canArmSilenceClockForCapturingDisplay()) {
      _log.fine(
        '[Standby] Silence clock not armed — capturing display not idle hint',
      );
      return;
    }
    _armSilenceClock();
  }

  /// Arms the silence clock only when it was never started (e.g. missed
  /// [onListeningStarted]). Idempotent guard passes must not reset the clock.
  void ensureSilenceClockArmed() {
    if (state.isInStandby) {
      return;
    }
    if (_lastSpeechAt == null) {
      _armSilenceClockIfAllowed();
      _log.fine('[Standby] Silence clock armed (fallback)');
    }
  }

  void _logStandbyBlocked(String reason) {
    final now = DateTime.now();
    if (reason == _lastBlockReason &&
        _lastBlockLogAt != null &&
        now.difference(_lastBlockLogAt!) < const Duration(seconds: 5)) {
      return;
    }
    _lastBlockLogAt = now;
    _lastBlockReason = reason;
    _log.info('[Standby] Voice idle but entry blocked ($reason) — will retry');
  }

  bool get isInStandby => state.isInStandby;

  /// Charging deep-sleep owns Halo; skip voice-idle standby until button wake.
  void markChargingOwnsDevice() {
    _chargingOwnsDevice = true;
  }

  void clearChargingOwnsDevice() {
    _chargingOwnsDevice = false;
  }

  /// Drop phone-side voice-idle standby without resuming VAS (charging holds pause).
  void yieldToChargingSleep() {
    _chargingOwnsDevice = true;
    _cancelEntryConfirmWatchdog();
    _enterInFlight = false;
    state = const StandbyCoordinatorState();
  }

  /// Button wake after charging hold / unplug tap-to-wake.
  Future<void> completeWakeFromChargingHold({required int wakeSource}) async {
    _chargingOwnsDevice = false;
    if (!state.isInStandby) {
      state = const StandbyCoordinatorState(
        phase: StandbyCoordinatorPhase.inStandby,
        listenOnWakeUsed: false,
      );
    }
    await _finishDeviceWake(wakeSource: wakeSource);
  }

  /// Photo timer is mid wake→capture→standby cycle.
  bool get isPhotoStandbyCycleActive => _photoStandbyCycleActive;

  /// Wake Halo briefly so an interval photo can shoot, then
  /// [reenterStandbyAfterPhotoCapture] returns to standby if still idle.
  Future<bool> wakeForPhotoCapture() => _wakeForShortCycle(
    label: 'photo',
    wakeLog: 'Photo interval — waking for capture',
  );

  /// Wake Halo for a short glass cue (+XP coin, idle ❤️) shown while in
  /// standby. Same brief cycle as an interval photo: no HUD restore, and
  /// [reenterStandbyAfterGlance] returns to standby when the cue is done.
  Future<bool> wakeForGlance() => _wakeForShortCycle(
    label: 'glance',
    wakeLog: 'Glance — waking briefly for a glass cue',
  );

  /// Ends a [wakeForGlance] cycle: back to standby unless the user started
  /// something while Halo was awake.
  Future<void> reenterStandbyAfterGlance() =>
      _reenterStandbyAfterShortCycle(label: 'Glance');

  Future<bool> _wakeForShortCycle({
    required String label,
    required String wakeLog,
  }) async {
    if (ref.read(glasslessModeNotifierProvider)) {
      return true;
    }
    if (_chargingOwnsDevice) {
      _log.info('[Standby] $label wake skipped — charging sleep owns Halo');
      return false;
    }
    if (!state.isInStandby) {
      return true;
    }
    if (_wakeInFlight || _enterInFlight || _photoStandbyCycleActive) {
      _log.info('[Standby] $label wake skipped — wake/enter already in flight');
      return false;
    }

    _photoStandbyCycleActive = true;
    _photoWakeAckUntil = DateTime.now().add(_photoWakeAckWindow);
    // Photo-only wake: no HUD restore. Restoring the capturing hint here
    // blocked standby on "capturing display active" for 45 s after every
    // interval photo — Halo stayed awake ~60 s of each 120 s cycle. A user
    // wake during the cycle restores the HUD in [onKeepalive].
    _skipPostWakeDisplayRestore = true;
    _log.info('[Standby] $wakeLog');
    try {
      await _finishDeviceWake(
        wakeSource: StandbyKeepaliveSource.button,
        sourceLabel: label,
      );
      // Short gate only — photo path re-enters standby explicitly when done.
      _standbyBlockedUntil = DateTime.now().add(const Duration(seconds: 1));
      final awake = !state.isInStandby;
      if (!awake) {
        _photoStandbyCycleActive = false;
        _photoWakeAckUntil = null;
        _log.warning('[Standby] $label wake did not leave standby');
      }
      return awake;
    } catch (e, st) {
      _photoStandbyCycleActive = false;
      _photoWakeAckUntil = null;
      _log.warning('[Standby] $label wake failed: $e', e, st);
      return false;
    } finally {
      _skipPostWakeDisplayRestore = false;
    }
  }

  /// After a photo taken during [wakeForPhotoCapture], return to standby unless
  /// the user started a conversation while awake.
  Future<void> reenterStandbyAfterPhotoCapture() =>
      _reenterStandbyAfterShortCycle(label: 'Photo capture');

  Future<void> _reenterStandbyAfterShortCycle({required String label}) async {
    if (!_photoStandbyCycleActive) {
      return;
    }
    try {
      if (state.isInStandby) {
        return;
      }
      final lk = ref.read(liveKitControllerProvider);
      if (lk.sessionPhase == SessionPhase.conversing) {
        _log.info('[Standby] $label re-standby aborted — frame conversing');
        return;
      }
      final vasPhase = ref.read(voiceActivityServiceProvider).phase;
      if (vasPhase == VoiceActivityPhase.conversing) {
        _log.info('[Standby] $label re-standby aborted — VAS conversing');
        return;
      }
      if (ref.read(agentSpeakingProvider)) {
        _log.info('[Standby] $label re-standby aborted — agent speaking');
        return;
      }
      final device = ref.read(connectedBluetoothDeviceProvider);
      if (device == null) {
        return;
      }
      // Allow immediate re-entry (bypass post-wake cooldown).
      _standbyBlockedUntil = null;
      _postWakeSpeechIgnoreUntil = null;
      _capturingDisplayBlockStartedAt = null;
      _log.info('[Standby] $label done — returning to standby');
      await enterStandbyManual(device);
    } finally {
      _photoStandbyCycleActive = false;
      _photoWakeAckUntil = null;
    }
  }

  /// AAD woke Halo but no wake word followed inside the WW window. Nothing
  /// the user did needs the device awake, so return to standby now instead
  /// of waiting out the post-wake ignore window plus the idle threshold
  /// (~70 s awake per false AAD trigger in the field). A real wake — button,
  /// wake word, conversation — never reaches this path.
  Future<void> reenterStandbyAfterAadWakeWithoutWakeWord() async {
    if (ref.read(glasslessModeNotifierProvider) || _chargingOwnsDevice) {
      return;
    }
    if (state.isInStandby || _wakeInFlight || _enterInFlight) {
      return;
    }
    if (_photoStandbyCycleActive) {
      // The photo path owns re-entry.
      return;
    }
    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return;
    }
    final lk = ref.read(liveKitControllerProvider);
    if (lk.sessionPhase == SessionPhase.conversing) {
      _log.info('[Standby] AAD no-WW re-standby aborted — frame conversing');
      return;
    }
    final vas = ref.read(voiceActivityServiceProvider);
    if (vas.phase != VoiceActivityPhase.listening) {
      _log.info(
        '[Standby] AAD no-WW re-standby aborted — VAS ${vas.phase.name}',
      );
      return;
    }
    if (ref.read(isNoteTakingActiveProvider) ||
        ref.read(agentSpeakingProvider)) {
      _log.info('[Standby] AAD no-WW re-standby aborted — user activity');
      return;
    }
    final block = _standbyBlockReason();
    if (block != 'unknown' && block != 'capturing display active') {
      _log.info('[Standby] AAD no-WW re-standby aborted — $block');
      return;
    }
    _standbyBlockedUntil = null;
    _postWakeSpeechIgnoreUntil = null;
    _capturingDisplayBlockStartedAt = null;
    _log.info('[Standby] AAD wake without wake word — returning to standby');
    await enterStandbyManual(device);
  }

  /// Exits standby because Halo TTS / cloud agent audio is starting.
  ///
  /// Does not restore capturing HUD — that path [resetForNewSession]s and
  /// SET_LAYOUTs text over in-flight LC3, which goes silent.
  Future<void> wakeForSpeech() async {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    _skipPostWakeDisplayRestore = true;
    if (state.isInStandby) {
      _log.info(
        '[Standby] Speech starting — wake without capturing HUD restore',
      );
      await _finishDeviceWake(wakeSource: StandbyKeepaliveSource.button);
      return;
    }
    if (_wakeInFlight) {
      _log.info(
        '[Standby] Speech starting — display restore suppressed (wake in flight)',
      );
      return;
    }
    _skipPostWakeDisplayRestore = false;
  }

  bool _shouldSkipPostWakeDisplayRestore() {
    if (_skipPostWakeDisplayRestore) {
      return true;
    }
    if (ref.read(agentSpeakingProvider)) {
      return true;
    }
    if (HaloAudioTxBridge.isTransmitting) {
      return true;
    }
    // Teleprompter owns the glass; a restore would swap its layout for
    // the speech layout.
    if (ref.read(haloTextHoldProvider)) {
      return true;
    }
    return false;
  }

  /// Exits phone-side standby when UI needs the mic (overlay, encounter prompt)
  /// without a device keepalive (timeout heartbeats while still in standby are ignored).
  Future<void> exitStandbyForUserInteraction() async {
    // User/UI took over — do not force re-standby after a photo wake.
    _photoStandbyCycleActive = false;
    if (state.isInStandby) {
      _log.info('[Standby] User interaction — finishing device wake');
      await _finishDeviceWake(wakeSource: StandbyKeepaliveSource.button);
      return;
    }
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .cancelDeviceStandbyPause();
  }

  /// Called from [VoiceActivityService] on a genuine transition into listening
  /// (session start, conversing→listening, standby wake). Resets voice-idle
  /// timing. Do not call from [VoiceActivityService.ensureCapturingListening] —
  /// use [ensureSilenceClockArmed] there so periodic guards cannot defer standby.
  void onListeningStarted() {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (state.isInStandby) {
      return;
    }
    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus != RoomConnectionStatus.connected) {
      _log.fine(
        '[Standby] VAS listening but NOA not yet connected — deferring silence clock',
      );
      return;
    }
    _armSilenceClockIfAllowed();
    _log.fine('[Standby] Silence clock reset (listening started)');
  }

  /// Called from [LiveKitController] when the voice pipeline is fully ready
  /// (agent audio connected for cloud, capture active for hybrid/full).
  /// Arms the silence clock if VAS is already listening.
  void onNoaConnected() {
    if (state.isInStandby) {
      return;
    }
    final vasPhase = ref.read(voiceActivityServiceProvider).phase;
    if (vasPhase == VoiceActivityPhase.listening) {
      _armSilenceClockIfAllowed();
      _log.fine(
        '[Standby] Silence clock armed (NOA connected while VAS listening)',
      );
    }
  }

  /// Called from [VoiceActivityService] when leaving the listening phase.
  void onListeningStopped() {
    _lastSpeechAt = null;
  }

  /// Fresh silence baseline after device standby wake (post-resume, pre-guards).
  void onStandbyWakeComplete() {
    if (state.isInStandby) {
      return;
    }
    _postWakeSpeechIgnoreUntil = DateTime.now().add(
      StandbyConfig.postWakeSpeechIgnoreForStandby,
    );
    // Count voice-idle from ignore-window end so mic/LC3 warm-up cannot
    // satisfy the threshold early; speech updates stay suppressed until then.
    _lastSpeechAt = _postWakeSpeechIgnoreUntil;
    _log.info(
      '[Standby] Silence clock armed after standby wake '
      '(speech ignored for ${StandbyConfig.postWakeSpeechIgnoreForStandby.inSeconds}s)',
    );
  }

  /// Called from [VoiceActivityService] when sustained speech is detected
  /// during the listening phase (onset confirmed, wake-word phase speech, or capturing speech).
  void recordSpeechActivity({bool confirmedSpeech = false}) {
    if (state.isInStandby) {
      return;
    }
    // Real speech onset or active capturing speech confirmed — clear the post-wake
    // ignore window so speech immediately resets the silence timer.
    if (confirmedSpeech) {
      _postWakeSpeechIgnoreUntil = null;
    } else if (_postWakeSpeechIgnoreUntil != null &&
        DateTime.now().isBefore(_postWakeSpeechIgnoreUntil!)) {
      return;
    }
    _lastSpeechAt = DateTime.now();
  }

  /// Resets voice-idle timing while in capturing mode when Halo shows content
  /// other than the default "Say Hey Noa" idle hint (image, encounter, wave, etc.).
  void recordCapturingDisplayActivity() {
    if (state.isInStandby) {
      return;
    }
    final lk = ref.read(liveKitControllerProvider);
    if (lk.sessionPhase != SessionPhase.capturing) {
      return;
    }
    _lastSpeechAt = DateTime.now();
    _log.fine('[Standby] Silence clock reset (capturing display activity)');
  }

  bool _isVoiceIdleForStandby() {
    final lastSpeech = _lastSpeechAt;
    if (lastSpeech == null) {
      return false;
    }
    final now = DateTime.now();
    // Post-wake baseline may be scheduled at ignore-window end — not idle yet.
    if (now.isBefore(lastSpeech)) {
      return false;
    }
    if (_postWakeSpeechIgnoreUntil != null &&
        now.isBefore(_postWakeSpeechIgnoreUntil!)) {
      return false;
    }
    final timeout = ref.read(standbySettingsNotifierProvider).silenceTimeout;
    return now.difference(lastSpeech) >= timeout;
  }

  bool _isStandbyEntryBlocked() {
    if (_displayStressTestHoldCount > 0) {
      return true;
    }
    if (_standbyBlockedUntil != null &&
        DateTime.now().isBefore(_standbyBlockedUntil!)) {
      return true;
    }
    if (state.isInStandby ||
        _enterInFlight ||
        _wakeInFlight ||
        _chargingOwnsDevice ||
        state.phase == StandbyCoordinatorPhase.waking) {
      return true;
    }
    return false;
  }

  /// Called from [VoiceActivityService] on each VAD silence frame in listening mode.
  void evaluateVoiceIdleSilence() {
    // Phone has no Halo display/power cycle — never evaluate standby.
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (_isStandbyEntryBlocked()) {
      return;
    }

    final vasPhase = ref.read(voiceActivityServiceProvider).phase;
    if (vasPhase != VoiceActivityPhase.listening) {
      return;
    }

    // Never enter standby while capturing speech or STT is actively accumulating.
    if (ref.read(sttAudioServiceProvider.notifier).isCapturedSpeechActive ||
        ref.read(sttAudioServiceProvider)) {
      recordSpeechActivity(confirmedSpeech: true);
      return;
    }
    // Button-opened note: only the button ends it, so voice idle never does.
    if (ref.read(isNoteTakingActiveProvider)) {
      recordSpeechActivity(confirmedSpeech: true);
      return;
    }

    if (_lastSpeechAt == null) {
      ensureSilenceClockArmed();
      return;
    }

    if (_photoStandbyCycleActive) {
      // Photo-only wake: no HUD was restored and the photo path re-enters
      // standby itself — never start the capturing-display latch here.
      return;
    }

    // An overlay (encounter, story, genesis, …) owns the glass: the opponent
    // portrait is not a stuck hint to restore over. The 45 s latch below
    // wiped a PvP quiz's Halo card mid-match (10-11).
    if (ref.read(appOverlayManagerProvider)) {
      _capturingDisplayBlockStartedAt = null;
      _logStandbyBlocked('overlay active');
      return;
    }

    if (_isCapturingMode() &&
        !ref
            .read(displayControllerProvider.notifier)
            .isShowingCapturingIdleHint()) {
      _capturingDisplayBlockStartedAt ??= DateTime.now();
      final blockedFor = DateTime.now().difference(
        _capturingDisplayBlockStartedAt!,
      );
      if (blockedFor < _capturingDisplayBlockGrace) {
        recordCapturingDisplayActivity();
        _logStandbyBlocked('capturing display active');
        return;
      }
      _log.info(
        '[Standby] Capturing display latched '
        '${blockedFor.inSeconds}s — restoring idle hint',
      );
      _capturingDisplayBlockStartedAt = null;
      unawaited(
        ref
            .read(displayControllerProvider.notifier)
            .enterCapturingState(showListeningHint: true, capturingDot: true),
      );
      return;
    }
    _capturingDisplayBlockStartedAt = null;

    if (!_isVoiceIdleForStandby()) {
      _logVoiceIdleProgressIfDue();
      return;
    }

    if (!_canEnterStandby()) {
      _logStandbyBlocked(_standbyBlockReason());
      return;
    }

    unawaited(enterStandbyFromVoiceIdle());
  }

  void _logVoiceIdleProgressIfDue() {
    final lastSpeech = _lastSpeechAt;
    if (lastSpeech == null) {
      return;
    }
    final now = DateTime.now();
    if (_lastIdleProgressLogAt != null &&
        now.difference(_lastIdleProgressLogAt!) < const Duration(seconds: 30)) {
      return;
    }
    _lastIdleProgressLogAt = now;
    final timeout = ref.read(standbySettingsNotifierProvider).silenceTimeout;
    final idleFor = now.difference(lastSpeech);
    final remaining = timeout - idleFor;
    if (remaining.isNegative) {
      _log.info(
        '[Standby] Voice idle ${idleFor.inSeconds}s (≥${timeout.inSeconds}s) '
        '— awaiting entry',
      );
    }
  }

  void _startEntryConfirmWatchdog() {
    _entryConfirmTimer?.cancel();
    _entryConfirmTimer = Timer(StandbyConfig.standbyEntryConfirmTimeout, () {
      _entryConfirmTimer = null;
      if (state.phase == StandbyCoordinatorPhase.entering) {
        unawaited(_rollbackUnconfirmedStandbyEntry());
      }
    });
  }

  void _cancelEntryConfirmWatchdog() {
    _entryConfirmTimer?.cancel();
    _entryConfirmTimer = null;
  }

  Future<void> _rollbackUnconfirmedStandbyEntry() async {
    _log.warning(
      '[Standby] Device did not confirm standby within '
      '${StandbyConfig.standbyEntryConfirmTimeout.inSeconds}s — rolling back',
    );
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .cancelDeviceStandbyPause();
    state = const StandbyCoordinatorState();
    _armSilenceClock();
  }

  Future<void> enterStandbyFromVoiceIdle() async {
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    if (_isStandbyEntryBlocked()) {
      return;
    }

    if (!_isVoiceIdleForStandby()) {
      return;
    }

    if (!_canEnterStandby()) {
      _logStandbyBlocked(_standbyBlockReason());
      _armSilenceClock();
      return;
    }

    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return;
    }

    _enterInFlight = true;
    state = state.copyWith(
      phase: StandbyCoordinatorPhase.entering,
      reason: StandbyReason.voiceIdle,
    );
    onListeningStopped();

    final listenOnWake = ref.read(standbySettingsNotifierProvider).listenOnWake;

    _log.info(
      '[Standby] Voice idle threshold reached — sending standby '
      '(listenOnWake=$listenOnWake)',
    );

    try {
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .pauseForDeviceStandby();
      await ref
          .read(deviceControllerProvider.notifier)
          .sendStandby(device, listenOnWake: listenOnWake);
      state = state.copyWith(listenOnWakeUsed: listenOnWake);
      ref
          .read(voiceActivityServiceProvider.notifier)
          .discardStandbyPendingAudio();
      // Lua may confirm during sendStandby — do not start a watchdog after
      // we are already inStandby.
      if (state.phase == StandbyCoordinatorPhase.entering) {
        _startEntryConfirmWatchdog();
      }
    } catch (e, st) {
      _log.warning('[Standby] Failed to enter standby: $e', e, st);
      _cancelEntryConfirmWatchdog();
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .cancelDeviceStandbyPause();
      state = const StandbyCoordinatorState();
      _armSilenceClock();
    } finally {
      _enterInFlight = false;
    }
  }

  /// Manual standby (Developer Tools) — skips voice-idle gates except device.
  Future<void> enterStandbyManual(BrilliantDevice device) async {
    if (state.isInStandby || _enterInFlight) {
      return;
    }

    _enterInFlight = true;
    state = state.copyWith(
      phase: StandbyCoordinatorPhase.entering,
      reason: StandbyReason.manual,
    );
    onListeningStopped();

    final listenOnWake = ref.read(standbySettingsNotifierProvider).listenOnWake;

    try {
      if (ref.read(voiceActivityServiceProvider).isActive) {
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .pauseForDeviceStandby();
      } else {
        ref.read(voiceActivityServiceProvider.notifier).suspendInference();
      }
      await ref
          .read(deviceControllerProvider.notifier)
          .sendStandby(device, listenOnWake: listenOnWake);
      state = state.copyWith(listenOnWakeUsed: listenOnWake);
      ref
          .read(voiceActivityServiceProvider.notifier)
          .discardStandbyPendingAudio();
      _startEntryConfirmWatchdog();
    } catch (e, st) {
      _log.warning('[Standby] Manual standby failed: $e', e, st);
      _cancelEntryConfirmWatchdog();
      await ref
          .read(voiceActivityServiceProvider.notifier)
          .cancelDeviceStandbyPause();
      state = const StandbyCoordinatorState();
    } finally {
      _enterInFlight = false;
    }
  }

  Future<void> onKeepalive({required int source}) async {
    if (ref.read(glasslessModeNotifierProvider) ||
        isDeviceModeSwitchInProgress()) {
      _log.fine(
        '[Standby] Keepalive ignored — phone mode or device mode switch',
      );
      return;
    }

    if (StandbyKeepaliveSource.isHeartbeatOnly(source)) {
      ref.read(bluetoothControllerProvider.notifier).recordDeviceActivity();
      _log.fine(
        '[Standby] Heartbeat keepalive (${StandbyKeepaliveSource.label(source)})',
      );
      return;
    }

    if (!StandbyKeepaliveSource.isUserWake(source)) {
      _log.warning(
        '[Standby] Unknown keepalive source=${StandbyKeepaliveSource.label(source)} '
        '— treating as user wake while inStandby=${state.isInStandby}',
      );
    }

    // Lua reports a phone-initiated wake as `bt` (older scripts: `button`).
    if ((source == StandbyKeepaliveSource.button ||
            source == StandbyKeepaliveSource.bt) &&
        _isPhotoWakeAck()) {
      // Firmware ack of the phone-initiated photo wake, not a press. Treating
      // it as a user wake cancelled every photo re-standby.
      ref.read(bluetoothControllerProvider.notifier).recordDeviceActivity();
      _log.info(
        '[Standby] Wakeup keepalive '
        'source=${StandbyKeepaliveSource.label(source)} — photo wake ack, '
        'photo cycle continues',
      );
      return;
    }

    _log.info(
      '[Standby] Wakeup keepalive source=${StandbyKeepaliveSource.label(source)}',
    );

    // Real device wake (AAD/tap) cancels photo-only re-standby.
    if (StandbyKeepaliveSource.isUserWake(source)) {
      final cancelledPhotoCycle = _photoStandbyCycleActive;
      _photoStandbyCycleActive = false;
      _photoWakeAckUntil = null;
      if (cancelledPhotoCycle && !state.isInStandby) {
        // Awake only for a photo, HUD never restored — the user is here now,
        // so run the restore the photo wake skipped (button opens a note).
        _noteTakingRequestedOnWake = source == StandbyKeepaliveSource.button;
        _skipPostWakeDisplayRestore = false;
        _log.info('[Standby] User wake during photo cycle — restoring HUD');
        ref
            .read(displayControllerProvider.notifier)
            .invalidateLayoutCache(reason: 'photo-cycle-user-wake');
        unawaited(_runPostWakeDisplayRestore(reason: 'photo-cycle-user-wake'));
        return;
      }
    }

    if (!state.isInStandby) {
      return;
    }

    // Button wake opens a note once capturing is restored. AAD (voice) wake
    // stays on the wake-word path → conversing.
    _noteTakingRequestedOnWake = source == StandbyKeepaliveSource.button;
    await _finishDeviceWake(wakeSource: source);
  }

  /// Lua confirmed the device entered standby — discard stale BLE audio and
  /// resync if the phone falsely exited standby before the device did.
  Future<void> onDeviceEnteredStandby({
    StandbyReason reason = StandbyReason.voiceIdle,
  }) async {
    // Lua stops the speaker on standby entry. Without this the next reply is
    // sent to a stopped speaker, because the phone still counts it as started.
    // A confirm from before the last wake says nothing about the speaker now.
    if (!_isStaleStandbyConfirm) {
      ref
          .read(deviceControllerProvider.notifier)
          .markHaloSpeakerStoppedExternally();
    }
    if (_chargingOwnsDevice) {
      return;
    }
    ref
        .read(voiceActivityServiceProvider.notifier)
        .discardStandbyPendingAudio();
    ref
        .read(voiceActivityServiceProvider.notifier)
        .markDeviceStandbyConfirmed();

    if (state.phase == StandbyCoordinatorPhase.entering) {
      _cancelEntryConfirmWatchdog();
      state = state.copyWith(
        phase: StandbyCoordinatorPhase.inStandby,
        reason: reason,
      );
      _log.info(
        '[Standby] Device confirmed standby entry reason=${reason.name}',
      );
      return;
    }

    if (state.phase == StandbyCoordinatorPhase.inStandby) {
      return;
    }

    if (state.phase == StandbyCoordinatorPhase.idle) {
      if (_isStaleStandbyConfirm) {
        _log.warning(
          '[Standby] Ignoring stale device standby confirm during post-wake window',
        );
        return;
      }
      _log.warning(
        '[Standby] Device entered standby while phone was idle '
        '(reason=${reason.name}) — resyncing phone to device standby',
      );
      await _resyncPhoneToDeviceStandby(reason: reason);
    }
  }

  /// Awake again, and the confirm arrived within the post-wake window.
  bool get _isStaleStandbyConfirm {
    final until = _postWakeSpeechIgnoreUntil;
    return state.phase == StandbyCoordinatorPhase.idle &&
        until != null &&
        DateTime.now().isBefore(until);
  }

  Future<void> _resyncPhoneToDeviceStandby({
    StandbyReason reason = StandbyReason.voiceIdle,
  }) async {
    if (_wakeInFlight) {
      return;
    }
    const listenOnWake = false;
    await ref
        .read(voiceActivityServiceProvider.notifier)
        .pauseForDeviceStandby();
    state = StandbyCoordinatorState(
      phase: StandbyCoordinatorPhase.inStandby,
      listenOnWakeUsed: listenOnWake,
      reason: reason,
    );
    _log.info(
      '[Standby] Phone resynced to device standby '
      '(listenOnWake=$listenOnWake, reason=${reason.name}, device-initiated)',
    );
  }

  bool _isPhotoWakeAck() {
    final until = _photoWakeAckUntil;
    return _photoStandbyCycleActive &&
        until != null &&
        DateTime.now().isBefore(until);
  }

  /// Resync mic, display, and VAS after Halo exits device standby.
  /// [sourceLabel] names phone-initiated wakes (photo) that reuse the
  /// button source byte.
  Future<void> _finishDeviceWake({
    required int wakeSource,
    String? sourceLabel,
  }) async {
    if (!state.isInStandby || _wakeInFlight) {
      _noteTakingRequestedOnWake = false;
      return;
    }

    if (ref.read(glasslessModeNotifierProvider) ||
        isDeviceModeSwitchInProgress()) {
      _log.fine('[Standby] Wake skipped — phone mode or device mode switch');
      _noteTakingRequestedOnWake = false;
      state = const StandbyCoordinatorState();
      return;
    }

    _wakeInFlight = true;
    state = state.copyWith(phase: StandbyCoordinatorPhase.waking);
    // User wake (button / TTS) — stop the standby vision drain now. A photo
    // wake only takes a shot, a glance wake only draws (heart / +XP), and an
    // AAD wake is ambient sound (often every 10–25 s) — vision keeps running;
    // a real wake word pre-empts on fire.
    if (sourceLabel != 'photo' &&
        sourceLabel != 'glance' &&
        wakeSource != StandbyKeepaliveSource.aad) {
      ref
          .read(visionLanguageServiceProvider.notifier)
          .preemptForVoice(
            'standby_wake:${sourceLabel ?? StandbyKeepaliveSource.label(wakeSource)}',
          );
    }
    _standbyBlockedUntil = DateTime.now().add(
      StandbyConfig.postWakeStandbyCooldown,
    );
    _postWakeSpeechIgnoreUntil = DateTime.now().add(
      StandbyConfig.postWakeSpeechIgnoreForStandby,
    );
    _log.fine(
      '[Standby] Wake started — standby blocked until $_standbyBlockedUntil',
    );

    try {
      final listenOnWake = state.listenOnWakeUsed;
      final device = ref.read(connectedBluetoothDeviceProvider);

      var wakeResyncOk = true;

      if (device != null && device.type == BrilliantDeviceType.halo) {
        try {
          if (!listenOnWake) {
            ref
                .read(deviceControllerProvider.notifier)
                .clearHaloSpeakerQueue(reason: 'deviceWake');
          }
          if (!listenOnWake) {
            try {
              await ref
                  .read(haloDeviceBusProvider.notifier)
                  .sendCommand(device, DeviceProtocolFlags.stopPlaybackFlag);
              ref
                  .read(deviceControllerProvider.notifier)
                  .markHaloSpeakerStoppedExternally();
            } catch (e) {
              _log.fine(
                '[Standby] stopPlayback before mic start (non-fatal): $e',
              );
            }
          }

          await ref
              .read(voiceActivityServiceProvider.notifier)
              .resumeFromDeviceStandby(
                deviceMicAlreadyLive: listenOnWake,
                device: device,
              );

          if (!listenOnWake) {
            await ref
                .read(haloDeviceBusProvider.notifier)
                .startListening(device);
          }

          ref
              .read(displayControllerProvider.notifier)
              .setHaloMicStreaming(true);

          // Do not arm Halo speaker after AAD wake. Comfort/silence TX on a
          // missed Hey Noa is heard as speech and then starves real TTS.
          // TTS arms the speaker when the agent actually responds.

          _log.info(
            '[Standby] Wake complete (listenOnWake=$listenOnWake, '
            'source=${sourceLabel ?? StandbyKeepaliveSource.label(wakeSource)}, '
            'LC3 resumed)',
          );
        } catch (e, st) {
          wakeResyncOk = false;
          _log.warning('[Standby] Wake resync failed: $e', e, st);
        }
      } else {
        ref.read(voiceActivityServiceProvider.notifier).resumeAfterStandby();
      }

      if (!wakeResyncOk) {
        _noteTakingRequestedOnWake = false;
        state = state.copyWith(phase: StandbyCoordinatorPhase.inStandby);
        _log.warning(
          '[Standby] Wake incomplete — phone remains in standby until retry',
        );
        return;
      }

      ref.read(bluetoothControllerProvider.notifier).recordDeviceActivity();

      final lkNotifier = ref.read(liveKitControllerProvider.notifier);
      final resumeLkCapture = lkNotifier.liveKitPausedForCharging;
      if (resumeLkCapture && device != null) {
        try {
          await lkNotifier.ensureCapturingAfterStandbyWake(device);
        } catch (e, st) {
          _log.warning(
            '[Standby] Capture after charging wake failed: $e',
            e,
            st,
          );
        }
      }

      // Mic/LC3 are live — exit [waking], arm the silence clock, and clear
      // [_wakeInFlight] before display restore. evaluateVoiceIdleSilence treats
      // [_wakeInFlight] like [waking] and returns silently; awaiting
      // restoreCapturingHintAfterStandbyWake (display queue / Lua layout / BLE)
      // can take seconds or stall indefinitely while VAS keeps logging VAD idle.
      state = const StandbyCoordinatorState();
      onStandbyWakeComplete();
      _wakeInFlight = false;

      final skipDisplay = _shouldSkipPostWakeDisplayRestore();
      _skipPostWakeDisplayRestore = false;
      if (skipDisplay) {
        _noteTakingRequestedOnWake = false;
        _log.info(
          '[Standby] Skip post-wake HUD — '
          '${_photoStandbyCycleActive ? 'photo-only wake' : 'speech/TTS owns GATT'}',
        );
      } else {
        // Always bust layout cache after wake — Lua rebuilt an empty TextLayout.
        ref
            .read(displayControllerProvider.notifier)
            .invalidateLayoutCache(reason: 'standby-wake');

        if (device != null && VasCapability.isSupported(device)) {
          final lk = ref.read(liveKitControllerProvider);
          final lkBusy =
              lk.roomStatus == RoomConnectionStatus.reconnecting ||
              lk.roomStatus == RoomConnectionStatus.preparing ||
              lk.roomStatus == RoomConnectionStatus.connecting;
          if (lkBusy) {
            _log.info(
              '[Standby] Deferring display restore — LiveKit reconnect in progress',
            );
            _scheduleDeferredPostWakeDisplayRestore();
          } else {
            await _runPostWakeDisplayRestore(reason: 'standby-wake');
          }
        } else if (device != null) {
          await _runPostWakeDisplayRestore(reason: 'standby-wake-non-vas');
        }
      }
    } finally {
      _wakeInFlight = false;
    }
  }

  void reset() {
    _cancelEntryConfirmWatchdog();
    _cancelDeferredPostWakeDisplayRestore();
    state = const StandbyCoordinatorState();
    _enterInFlight = false;
    _wakeInFlight = false;
    _chargingOwnsDevice = false;
    _photoStandbyCycleActive = false;
    _skipPostWakeDisplayRestore = false;
    _noteTakingRequestedOnWake = false;
    _lastSpeechAt = null;
    _standbyBlockedUntil = null;
    _postWakeSpeechIgnoreUntil = null;
    _lastBlockLogAt = null;
    _lastBlockReason = null;
    _lastIdleProgressLogAt = null;
    _displayStressTestHoldCount = 0;
  }

  /// Suppresses voice-idle standby while Developer Tools display stress runs.
  void beginDisplayStressTestHold() {
    _displayStressTestHoldCount++;
    if (_displayStressTestHoldCount == 1) {
      _log.info(
        '[Standby] Display stress test — voice-idle standby suppressed',
      );
    }
  }

  /// Re-enables voice-idle standby after display stress tests finish.
  void endDisplayStressTestHold() {
    if (_displayStressTestHoldCount <= 0) {
      return;
    }
    _displayStressTestHoldCount--;
    if (_displayStressTestHoldCount == 0) {
      _log.info(
        '[Standby] Display stress test ended — voice-idle standby restored',
      );
    }
  }

  bool _isCapturingMode() {
    return ref.read(liveKitControllerProvider).sessionPhase ==
        SessionPhase.capturing;
  }

  String _standbyBlockReason() {
    if (_displayStressTestHoldCount > 0) {
      return 'display stress test running';
    }
    if (!VasCapability.isSupported()) {
      return 'VAS not supported on platform';
    }

    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return 'no connected device';
    }
    if (!VasCapability.isSupported(device)) {
      return 'VAS not supported on device';
    }

    final btState = ref.read(bluetoothControllerProvider).connectionState;
    if (btState != BluetoothConnectionState.connected) {
      return 'bt=$btState';
    }

    final lk = ref.read(liveKitControllerProvider);
    final lkSessionActive =
        lk.isCaptureSessionActive ||
        (lk.roomStatus == RoomConnectionStatus.connected &&
            (lk.sessionPhase == SessionPhase.capturing ||
                lk.sessionPhase == SessionPhase.conversing));
    if (!lkSessionActive) {
      return 'lk not active (streaming=${lk.isCaptureSessionActive} '
          'frame=${lk.sessionPhase.name} room=${lk.roomStatus.name})';
    }

    final vasPhase = ref.read(voiceActivityServiceProvider).phase;
    if (vasPhase != VoiceActivityPhase.listening) {
      return 'vas phase=$vasPhase';
    }

    if (ref.read(sttAudioServiceProvider.notifier).isCapturedSpeechActive) {
      return 'captured speech active';
    }

    if (ref.read(sttAudioServiceProvider)) {
      return 'stt active';
    }

    if (ref.read(appOverlayManagerProvider)) {
      return 'overlay active';
    }

    if (ref.read(simpleExecutionStateNotifierProvider).isRunning) {
      return 'program running';
    }

    if (ref.read(haloTextHoldProvider)) {
      return 'Teleprompter active';
    }

    final encounterStatus = ref.read(encounterControllerProvider).status;
    if (encounterStatus != EncounterStatus.idle) {
      return 'encounter=$encounterStatus';
    }

    if (ref.read(agentSpeakingProvider)) {
      return 'agent speaking';
    }

    if (HaloAudioTxBridge.isTransmitting) {
      return 'halo audio TX';
    }

    // Finish the current JPEG capture before standby — interval photos may
    // briefly wake the device, shoot, then call reenterStandbyAfterPhotoCapture.
    try {
      if (ref.read(liveKitControllerProvider.notifier).isPhotoCaptureInFlight) {
        return 'photo capture in flight';
      }
    } catch (_) {}
    try {
      if (ref
          .read(standbyCoordinatorProvider.notifier)
          .isPhotoStandbyCycleActive) {
        return 'photo standby cycle';
      }
    } catch (_) {}

    if (_isCapturingMode() &&
        !ref
            .read(displayControllerProvider.notifier)
            .isShowingCapturingIdleHint()) {
      return 'capturing display active';
    }

    return 'unknown';
  }

  bool _canEnterStandby() {
    return _standbyBlockReason() == 'unknown';
  }
}
