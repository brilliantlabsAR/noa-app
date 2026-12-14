import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/voice/voice_session_owner.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'voice_interaction_coordinator.g.dart';

final _log = Logger('VoiceInteractionCoordinator');

// ═══════════════════════════════════════════════════════════════════════════
// INVENTORY — direct local voice resource callsites (local voice orchestration)
//
// **TtsAudioService.speak** (on-device bubble / programs / misc):
//   • lib/features/overlay/widgets/shared/pixel_bubble.dart
//   • lib/features/programs/simple/simple_program_executor.dart
//   • lib/controllers/livekit/livekit_transcription_handler.dart
//
// **TtsAudioService.stopSpeaking** (prefer routing through this coordinator
// when the goal is "clear overlay / session voice resources"):
//   • lib/services/voice_activity_service.dart (interrupt / teardown)
//   • lib/controllers/livekit/livekit_room_manager.dart (session teardown —
//     uses localTeardownForReason(liveKitSessionEnd))
//   • releaseAll / overlay dispose — localTeardownForReason(overlayReleased)
//   • lib/features/game/providers/encounter_controller.dart
//   • lib/features/overlay/widgets/shared/pixel_bubble.dart
//   • lib/features/chat/providers/chat_overlay_provider.dart
//   • lib/widgets/global_page_header.dart
//
// **VoiceActivityService.listenForFormInput** — only via
//   [listenForFormInputWhenReady] here (callers: universal_interaction_overlay).
//
// **VoiceActivityService.cancelFormInputListen** — here ([_preemptTeardown]);
//   VAS may clear completers internally on phase changes.
//
// **MicMutingService.setOverlayActive** — LiveKit session framing only:
//   • lib/controllers/livekit_controller.dart
// **MicMutingService.resetOverlayGate** — lib/controllers/livekit/livekit_room_manager.dart
// ═══════════════════════════════════════════════════════════════════════════

/// Why [localTeardownForReason] was invoked (logging + iOS native bridge policy).
enum LocalTeardownReason {
  /// LiveKit room/session resources are being torn down.
  liveKitSessionEnd,

  /// Overlay released / coordinator reset — same local resource order, no
  /// extra native bridge teardown (unlike [liveKitSessionEnd] on iOS).
  overlayReleased,
}

/// Immutable coordinator snapshot (replaced whole on each update).
class VoiceInteractionState {
  final VoiceSessionOwner owner;
  final int epoch;

  const VoiceInteractionState({
    this.owner = VoiceSessionOwner.none,
    this.epoch = 0,
  });

  static const initial = VoiceInteractionState();
}

/// Invariants (owner / epoch):
/// 1. [epoch] increments on every successful [syncToDesiredOwner] transition to
///    a **new** non-none owner after [_preemptTeardown].
/// 2. Any async work that must not cross an owner change carries
///    `(VoiceSessionOwner expectedOwner, int expectedEpoch)` and must re-read
///    [_matches] before touching VAS / TTS.
/// 3. On owner switch: **preempt** order is always: stop local TTS (VAS only) →
///    [cancelFormInputListen]. LiveKit and VAD core loops stay in their services.
/// 4. [releaseAll] resets owner to none after the same preempt sequence.
///
/// Central coordinator for **ordering** on-device TTS and form-fill STT for
/// Genesis + encounter + mini-app program runs — without replacing
/// [TtsAudioService], [VoiceActivityService], or LiveKit overlay resume paths.
///
/// **Scope:** monotonic epoch + owner for preemption; `waitForTtsClear` +
/// `listenForFormInputWhenReady` for STT arming after TTS.
@Riverpod(keepAlive: true)
class VoiceInteractionCoordinator extends _$VoiceInteractionCoordinator {
  @override
  VoiceInteractionState build() => VoiceInteractionState.initial;

  bool _matches(VoiceSessionOwner owner, int epoch) =>
      state.owner == owner && state.epoch == epoch;

  /// Stops on-device TTS and cancels in-flight form-fill STT completers.
  ///
  /// Does **not** reset [state] / epoch — callers use this as the shared first
  /// step of preemption and session teardown.
  void _preemptTeardown() {
    if (VasCapability.isSupported()) {
      try {
        ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
      } catch (e) {
        _log.fine('[VIC] stopSpeaking during preempt: $e');
      }
    }
    try {
      ref.read(voiceActivityServiceProvider.notifier).cancelFormInputListen();
    } catch (e) {
      _log.fine('[VIC] cancelFormInputListen during preempt: $e');
    }
  }

  /// Ordered local teardown for session end / diagnostics.
  ///
  /// Sequence: [_preemptTeardown] (stop TTS + cancel form-fill STT).
  ///
  /// Note: [TtsAudioService.teardownNativePlayback] is intentionally NOT called
  /// here. Calling AVAudioSession.setActive(false) during LiveKit session init
  /// blocks the iOS main thread while the OS notifies the BLE/audio stack —
  /// freezing the app. The main branch never performed this teardown and worked
  /// correctly; [stopSpeaking] → [_invokeBridgeStop] (stopStream) is sufficient.
  Future<void> localTeardownForReason(LocalTeardownReason reason) async {
    _log.info('[VIC] localTeardown reason=${reason.name}');
    _preemptTeardown();
  }

  void _acquire(VoiceSessionOwner owner) {
    if (owner == VoiceSessionOwner.none) {
      return;
    }
    _preemptTeardown();
    final nextEpoch = state.epoch + 1;
    state = VoiceInteractionState(owner: owner, epoch: nextEpoch);
    _log.info('[VIC] acquire owner=$owner epoch=$nextEpoch');
  }

  /// Sync from one derived owner (overlay applies genesis > encounter > none).
  void syncToDesiredOwner(VoiceSessionOwner desired) {
    if (desired == VoiceSessionOwner.none) {
      if (state.owner != VoiceSessionOwner.none) {
        releaseAll();
      }
      return;
    }
    if (state.owner == desired) {
      return;
    }
    _acquire(desired);
  }

  /// Idempotent full reset (e.g. overlay dispose).
  void releaseAll() {
    if (state.owner == VoiceSessionOwner.none) {
      return;
    }
    unawaited(localTeardownForReason(LocalTeardownReason.overlayReleased));
    state = VoiceInteractionState.initial;
    _log.info('[VIC] releaseAll');
  }

  /// Waits until [agentSpeakingProvider] is false while session matches.
  ///
  /// Returns `false` if the session was preempted / released during the wait.
  /// Uses a Completer + coarse timer (not a 50ms busy-spin).
  Future<bool> waitForTtsClear({
    required VoiceSessionOwner expectedOwner,
    required int expectedEpoch,
  }) async {
    if (!_matches(expectedOwner, expectedEpoch)) {
      return false;
    }
    if (ref.read(agentSpeakingProvider)) {
      final cleared = Completer<void>();
      Timer? poll;
      poll = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!_matches(expectedOwner, expectedEpoch) ||
            !ref.read(agentSpeakingProvider)) {
          if (!cleared.isCompleted) {
            cleared.complete();
          }
          poll?.cancel();
        }
      });
      try {
        await cleared.future;
      } finally {
        poll.cancel();
      }
    }
    if (!_matches(expectedOwner, expectedEpoch)) {
      return false;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _matches(expectedOwner, expectedEpoch);
  }

  /// Waits for TTS to clear, validates session, then arms [listenForFormInput].
  ///
  /// Completes [completer] with `null` if the session is no longer valid.
  /// [openEnded] / [smartTurn] are the Story Mode reply (no onset deadline,
  /// Noa's turn detection) — see [VoiceActivityService.listenForFormInput].
  Future<void> listenForFormInputWhenReady(
    Completer<String?> completer, {
    required VoiceSessionOwner expectedOwner,
    required int expectedEpoch,
    bool openEnded = false,
    bool smartTurn = false,
  }) async {
    final ok = await waitForTtsClear(
      expectedOwner: expectedOwner,
      expectedEpoch: expectedEpoch,
    );
    if (!ok) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return;
    }
    ref
        .read(voiceActivityServiceProvider.notifier)
        .listenForFormInput(
          completer,
          openEnded: openEnded,
          smartTurn: smartTurn,
        );
  }
}
