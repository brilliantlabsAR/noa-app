import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/services/aec_bridge_service.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mic_muting_service.g.dart';

// Software-based mic gate that mutes outgoing audio while the agent is speaking by dropping PCM packets early.
// Avoids unreliable BLE mic control (which breaks streams on Android) and instead keeps audio flowing while selectively filtering based on route (speaker/Bluetooth vs headphones).
// ─── Tuneable ────────────────────────────────────────────────
// _speakerUnmuteDelay: extra window after agent stops speaking on
//   phone speaker, to swallow the ~1 s TTS audio tail.
// ─────────────────────────────────────────────────────────────
@Riverpod(keepAlive: true)
class MicMutingService extends _$MicMutingService {
  static final _log = Logger('MicMutingService');

  /// Extra window after agent stops speaking on phone speaker to
  /// swallow the TTS tail before accepting user audio again.
  static const Duration _speakerUnmuteDelay = Duration(milliseconds: 1000);

  /// When `true`, the mic gate is never raised while VAS (on-device models)
  /// is active. This allows [VoiceActivityService] to detect real-time
  /// interruptions via its own VAD pipeline without the gate blocking audio.
  ///
  /// Persisted via [UserPrefs]. Use [setRealtimeInterruption] to change.
  bool realtimeInterruptionEnabled =
      AecConstants.defaultRealtimeInterruptionEnabled;

  /// Software gate raised while Genesis / Encounter / MiniApp owns the
  /// interaction. Drops PCM packets before they reach LiveKit publish —
  /// zero BLE operations, no mic start/stop round-trips.
  ///
  /// Raised via [setOverlayActive(true)] when an overlay starts;
  /// lowered via [setOverlayActive(false)] when it ends.
  /// Independent of the agent-speaking gate ([state]).
  bool _overlayActive = false;

  Timer? _openTimer;

  @override
  bool build() {
    // Restore persisted preference. UserPrefs is initialized in main() before
    // runApp, but provider mount order (and unit-test containers) must not
    // hard-fail the whole graph — fall back to the compile-time default.
    try {
      realtimeInterruptionEnabled = UserPrefs().realtimeInterruptionEnabled;
    } catch (_) {
      realtimeInterruptionEnabled =
          AecConstants.defaultRealtimeInterruptionEnabled;
    }

    ref.listen<ConversationPhase>(conversationCoordinatorProvider, (
      previous,
      next,
    ) {
      if (next == ConversationPhase.agentSpeaking) {
        _maybeGate();
      } else if (previous == ConversationPhase.agentSpeaking) {
        _scheduleOpen();
      }
    });

    ref.onDispose(() => _openTimer?.cancel());

    return false; // initial state: gate open
  }

  /// Persists and applies the real-time interruption setting.
  Future<void> setRealtimeInterruption(bool value) async {
    realtimeInterruptionEnabled = value;
    await UserPrefs().saveRealtimeInterruptionEnabled(value);
    _log.info('[MIC_GATE] realtimeInterruptionEnabled = $value');
  }

  // ─────────────────────────────────────────────────────────────
  // Public API — read by LiveKitController and VoiceActivityService
  // ─────────────────────────────────────────────────────────────

  /// True while user-mic audio should be suppressed.
  ///
  /// Returns `true` if EITHER the agent-speaking gate OR the overlay gate
  /// is raised. Both gates are independent — clearing one does not clear
  /// the other.
  bool get isMuted => state || _overlayActive;

  /// Raises or lowers the overlay mic gate.
  ///
  /// Call with `true` when Genesis / Encounter / MiniApp starts —
  /// PCM audio is dropped before reaching LiveKit without any BLE ops.
  /// Call with `false` when the overlay ends to restore normal audio flow.
  ///
  /// Idempotent: multiple `true` calls do not stack; a single `false` clears.
  void setOverlayActive(bool active) {
    if (_overlayActive == active) {
      return;
    }
    _overlayActive = active;
    _log.info(
      '[MIC_GATE] Overlay gate ${active ? "raised" : "lowered"} '
      '(software-only, zero BLE ops)',
    );
  }

  /// Force-clears the overlay gate. Called by LiveKitController on session
  /// reset / disconnect so the gate is never permanently stuck after a crash
  /// or unexpected overlay exit. Idempotent — safe to call unconditionally.
  void resetOverlayGate() {
    if (_overlayActive) {
      _overlayActive = false;
      _log.warning('[MIC_GATE] Overlay gate force-cleared on session reset');
    }
  }

  /// Force-opens BOTH gates when the user needs the mic immediately
  /// (overlay exit, pipeline resume).
  ///
  /// Clears the overlay gate, cancels any pending delayed open (including the
  /// 1 s phone-speaker TTS tail), and opens the agent-speaking gate. Without
  /// this, an agent gate raised during an overlay (or a pending
  /// [_speakerUnmuteDelay]) keeps [isMuted] true after the overlay ends — the
  /// user appears deaf even though the overlay gate was lowered.
  ///
  /// Idempotent — safe to call on every overlay exit.
  void forceOpenForVoiceResume({required String reason}) {
    _openTimer?.cancel();
    _openTimer = null;
    if (_overlayActive) {
      _overlayActive = false;
      _log.info('[MIC_GATE] Overlay gate force-lowered ($reason)');
    }
    if (state) {
      _log.info('[MIC_GATE] Agent gate force-opened ($reason)');
      _setGate(false);
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Internals
  // ─────────────────────────────────────────────────────────────

  /// Gate only when the current audio route warrants it.
  ///
  /// - `bluetooth` (Halo speaker)  → gate (unless realtime interruption).
  /// - `speaker` / `earpiece`      → gate (unless realtime interruption).
  /// - `headphones` / BT earphones → never gate; hardware AEC.
  ///
  /// **On-device interruption bypass**: when [realtimeInterruptionEnabled] is
  /// `true` and VAS is active (iOS + Halo + setting ON), the gate is never
  /// raised. [VoiceActivityService] handles interruption detection via its own
  /// VAD pipeline; blocking the mic here would prevent that from working.
  void _maybeGate() {
    // On-device real-time interruption: let VAS handle detection, skip gate.
    // Halo uses firmware AEC; phone mode uses OS builtin AEC.
    if (realtimeInterruptionEnabled && VasCapability.isSupported()) {
      _log.fine('[MIC_GATE] Skipping gate — realtimeInterruption active (VAS)');
      return;
    }

    final aec = ref.read(aecBridgeServiceProvider.notifier);
    // Halo mic stays open (firmware AEC; cloud RMS barge-in needs the uplink).
    if (aec.isHaloMicSession) {
      _log.fine('[MIC_GATE] Skipping gate — Halo mic (firmware AEC)');
      return;
    }

    // Phone builtin AEC + realtime interruption keep the mic open via the
    // VAS bypass above. Remaining routes gate as before.
    final route = ref.read(audioOutputProvider);
    final shouldGate = switch (route) {
      AudioConstants.bluetooth => true,
      AudioConstants.speaker => true,
      AudioConstants.earpiece => true,
      _ => false, // Headphones / BT earphones — never gate
    };

    if (shouldGate) {
      _setGate(true);
    } else {
      _log.fine('[MIC_GATE] Route=$route – skipping gate (AEC available)');
    }
  }

  void _setGate(bool muted) {
    _openTimer?.cancel();
    _openTimer = null;
    final wasMuted = state;
    if (state != muted) {
      _log.info(
        '[MIC_GATE] ${muted ? "Closing" : "Opening"} gate '
        '(software-only)',
      );
      state = muted;
      if (wasMuted && !muted && VasCapability.isSupported()) {
        try {
          // container.read avoids VAS ↔ micMuting Riverpod cycle when
          // forceOpenForVoiceResume runs during overlay/program exit.
          ref.container
              .read(voiceActivityServiceProvider.notifier)
              .scheduleCapturingListeningGuard(reason: 'mic_gate_open');
        } catch (e) {
          _log.fine('[MIC_GATE] VAS guard after gate open failed: $e');
        }
      }
    }
  }

  void _scheduleOpen() {
    // Only need to open if we actually closed the gate
    if (!state) return;

    final route = ref.read(audioOutputProvider);
    // Give phone speaker a short tail to swallow TTS reverb
    final delay = route == AudioConstants.speaker
        ? _speakerUnmuteDelay
        : Duration.zero;

    if (delay == Duration.zero) {
      _setGate(false);
      return;
    }

    _log.info(
      '[MIC_GATE] Scheduling gate open in ${delay.inMilliseconds} ms '
      '(route=$route)',
    );
    _openTimer?.cancel();
    _openTimer = Timer(delay, () {
      _openTimer = null;
      _setGate(false);
    });
  }
}
