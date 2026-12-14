import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/power_save_state.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/voice/low_power_voice_hold.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/widgets/low_power_voice_dialog.dart';

final _log = Logger('LowPowerVoiceHint');

/// When Noa's voice runs on the phone (full on-device: Whisper, on-device
/// TTS, and loading those models) and Low Power Mode / Battery Saver is on,
/// the phone slows all of it down. Ask once whether to keep going or turn it
/// off, before the user tries to talk.
///
/// Rules:
/// - Only full on-device voice. Hybrid and own-key realtime speak through
///   the cloud, so power saving does not make them choppy.
/// - A voice session starting on screen asks first and waits for the
///   answer ([LowPowerVoiceHold]): "Keep going" starts it; after "Turn off"
///   it starts once power saving is off, and asks again while it is still on
///   (when the user is back, taps to start voice again, or after
///   [_turnOffWait]).
/// - During a running session (power saving turned on mid-session), asked
///   as soon as the app is ready for it: on screen, setup and the tour finished, no
///   other overlay open, not mid-conversation (that waits for the
///   conversation to end). This one does not pause the running session.
/// - Once per stretch of power saving: not again until it is turned off and
///   on again (or the app is opened again).
/// - "Keep going" (or tapping outside) stays quiet for [keepGoingQuiet],
///   across launches.
/// - Power saving unknown (no reading yet) is never treated as on.
///
/// Every conversation start logs the power state in every mode, so tester
/// reports of a slow or choppy voice show whether power saving was on.
class LowPowerVoicePrompt {
  LowPowerVoicePrompt({
    DateTime Function()? clock,
    this.keepGoingQuiet = const Duration(hours: 12),
    this.keptGoingAt,
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration keepGoingQuiet;

  /// When the user last chose "Keep going" (loaded from storage).
  DateTime? keptGoingAt;

  bool _askedThisStretch = false;
  bool _conversing = false;

  /// True when the prompt should open now. The caller then shows it, or
  /// calls [cancelAsk] if it could not.
  bool shouldAsk({
    required bool? lowPower,
    required bool onDeviceVoice,
    required bool foreground,
    required bool appReady,
    required bool conversing,
    required String modeName,
  }) {
    if (conversing && !_conversing) {
      _log.info(
        '[POWER] conversation start lowPower=${lowPower ?? 'unknown'} '
        'mode=$modeName',
      );
    }
    _conversing = conversing;
    if (lowPower == false) {
      // Turned off: the next time it comes on is a new stretch.
      _askedThisStretch = false;
      return false;
    }
    if (lowPower != true ||
        !onDeviceVoice ||
        !foreground ||
        !appReady ||
        conversing ||
        _askedThisStretch) {
      return false;
    }
    final kept = keptGoingAt;
    if (kept != null && _clock().difference(kept) < keepGoingQuiet) {
      return false;
    }
    _askedThisStretch = true;
    return true;
  }

  /// The prompt could not open (no screen to show it on): try again later.
  void cancelAsk() {
    _askedThisStretch = false;
  }

  /// The user chose to keep going: quiet for [keepGoingQuiet].
  DateTime keepGoing() {
    final now = _clock();
    keptGoingAt = now;
    return now;
  }
}

/// Watches power saving, the voice mode and whether the app is ready for a
/// prompt, and asks when they line up. Read once at startup.
final lowPowerVoiceHintProvider = Provider<LowPowerVoicePrompt>((ref) {
  final storedMs = UserPrefs().prefs.getInt(
    StorageKeys.lowPowerVoiceKeepGoingAtMs,
  );
  final prompt = LowPowerVoicePrompt(
    keptGoingAt: storedMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(storedMs),
  );
  // The open prompt's answer, so a session start that comes while it is up
  // waits for the same answer instead of asking twice.
  Future<LowPowerVoiceChoice?>? open;

  Future<LowPowerVoiceChoice?> showPrompt() async {
    final context = app_router.RouterConfig.rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      prompt.cancelAsk();
      return null;
    }
    _log.info('[POWER] asking: power saving on, on-device voice');
    final choice = await showLowPowerVoiceDialog(context);
    _log.info('[POWER] user chose ${choice.name}');
    if (choice == LowPowerVoiceChoice.dismissed) {
      // Closed by navigation, not by the user: ask again next time.
      prompt.cancelAsk();
    }
    if (choice == LowPowerVoiceChoice.keepGoing) {
      final at = prompt.keepGoing();
      unawaited(
        UserPrefs().prefs.setInt(
          StorageKeys.lowPowerVoiceKeepGoingAtMs,
          at.millisecondsSinceEpoch,
        ),
      );
    }
    return choice;
  }

  Future<LowPowerVoiceChoice?> startPrompt() {
    final answer = showPrompt().whenComplete(() => open = null);
    open = answer;
    return answer;
  }

  /// Whether the prompt is due now. [sessionStart]: a voice session is
  /// about to start (not yet conversing, whatever the last one was).
  bool due({bool sessionStart = false}) {
    // A saved own-key (realtime) choice still loading: the voice mode is not
    // known yet, so wait rather than guess.
    final keyKind = ref.read(savedRealtimeVoiceKeyKindProvider);
    if (!keyKind.hasValue) {
      return false;
    }
    final lk = ref.read(liveKitControllerProvider);
    // Before a session (sign-in, setup) there is no voice to slow down: the
    // session start asks. Outside a start, only a running session asks
    // (power saving turned on mid-session).
    if (!sessionStart && lk.roomStatus != RoomConnectionStatus.connected) {
      return false;
    }
    final mode = VoiceSessionMode.resolve(
      realtimeAgent: byokRealtimeKeySaved(ref.read),
    );
    final guide = ref.read(firstRunGuideProvider);
    final appReady =
        guide.hydrated &&
        guide.step == FirstRunGuideStep.done &&
        !ref.read(noaTutorialProvider).isActive &&
        !ref.read(appOverlayManagerProvider);
    return prompt.shouldAsk(
      lowPower: PowerSaveState.isOn,
      onDeviceVoice: mode == VoiceSessionMode.fullOnDevice,
      foreground: ref.read(appStateManagerProvider).isForeground,
      appReady: appReady,
      conversing: !sessionStart && lk.sessionPhase == SessionPhase.conversing,
      modeName: mode.name,
    );
  }

  void evaluate() {
    if (open != null) {
      return;
    }
    if (due()) {
      unawaited(startPrompt());
    }
  }

  // A voice session start waits for the answer.
  // A voice session start waits for the answer. "Turn off" waits for the
  // user (see [_waitForTurnOff]); power saving still on then asks again, so
  // voice starts only once it is off or the user chose "Keep going".
  LowPowerVoiceHold.ask = () async {
    var choice =
        await (open ?? (due(sessionStart: true) ? startPrompt() : null));
    while (choice == LowPowerVoiceChoice.turnOff) {
      await _waitForTurnOff();
      if (PowerSaveState.isOn != true) {
        _log.info('[POWER] power saving off — starting voice');
        return;
      }
      _log.info('[POWER] power saving still on — asking again');
      choice = await startPrompt();
    }
  };
  ref.onDispose(() => LowPowerVoiceHold.ask = null);

  ref.listen(
    liveKitControllerProvider.select(
      (s) => (s.sessionPhase, s.voiceSessionMode, s.roomStatus),
    ),
    (_, _) => evaluate(),
  );
  ref.listen(
    appStateManagerProvider.select((s) => s.isForeground),
    (_, _) => evaluate(),
  );
  ref.listen(
    firstRunGuideProvider.select((s) => (s.hydrated, s.step)),
    (_, _) => evaluate(),
  );
  ref.listen(
    noaTutorialProvider.select((s) => s.isActive),
    (_, _) => evaluate(),
  );
  ref.listen(appOverlayManagerProvider, (_, _) => evaluate());
  ref.listen(savedRealtimeVoiceKeyKindProvider, (_, _) => evaluate());
  final sub = PowerSaveState.changes.listen((_) => evaluate());
  ref.onDispose(sub.cancel);
  // State that is already known at startup.
  Future.microtask(evaluate);
  return prompt;
});

/// After "Turn off", the longest wait before asking again.
const _turnOffWait = Duration(minutes: 1);

/// After "Turn off": Android opened Battery Saver settings, iOS said where
/// the switch is. Returns when power saving goes off, Noa is back on screen,
/// the user tries to start voice again ([LowPowerVoiceHold.nudge]), or after
/// [_turnOffWait], whichever comes first. The caller then checks power
/// saving and asks again if it is still on.
Future<void> _waitForTurnOff() async {
  if (PowerSaveState.isOn != true) {
    return;
  }
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) {
      done.complete();
    }
  }

  final listener = AppLifecycleListener(onResume: finish);
  final power = PowerSaveState.changes.listen((on) {
    if (!on) {
      finish();
    }
  });
  final nudges = LowPowerVoiceHold.nudges.listen((_) => finish());
  try {
    await done.future.timeout(_turnOffWait, onTimeout: () {});
  } finally {
    listener.dispose();
    await power.cancel();
    await nudges.cancel();
  }
}
