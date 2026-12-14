import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/vas/vas_public_state.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// What to do when the phone mic pauses/stops without an explicit stop().
enum GlasslessMicFocusAction {
  /// Not streaming — ignore.
  ignore,

  /// Recover WebRTC route/playout, then restart mic for barge-in.
  recoverAndRestartMicForBarge,

  /// Recover route/playout; defer mic restart until TTS ends.
  recoverAndDeferMic,

  /// Idle duck at join — schedule settle-then-restart (Android often never resumes).
  deferMicOnly,

  /// Recover playout, mark stale, let liveness watchdog restart mic.
  recoverAndWatchdog,

  /// Mark stale and let the liveness watchdog restart (no LiveKit recover).
  markStaleAndWatchdog,
}

/// Snapshot of VAS / coordinator state for [GlasslessMicFocusPolicy].
class GlasslessMicFocusContext {
  const GlasslessMicFocusContext({
    required this.glasslessStreaming,
    required this.agentSpeaking,
    required this.expectingAgentSpeech,
    required this.inferSuspendedForTts,
    required this.coordinatorPhase,
    required this.vasPhase,
    required this.realtimeInterruptionEnabled,
    required this.voiceSessionMode,
    required this.reason,
  });

  final bool glasslessStreaming;
  final bool agentSpeaking;
  final bool expectingAgentSpeech;
  final bool inferSuspendedForTts;
  final ConversationPhase coordinatorPhase;
  final VoiceActivityPhase vasPhase;
  final bool realtimeInterruptionEnabled;
  final VoiceSessionMode voiceSessionMode;
  final String reason;

  bool get ttsActive =>
      agentSpeaking || expectingAgentSpeech || inferSuspendedForTts;

  /// Agent may be thinking / streaming text before speaking attr.
  bool get midAgentReply {
    if (ttsActive) {
      return true;
    }
    if (coordinatorPhase == ConversationPhase.agentSpeaking ||
        coordinatorPhase == ConversationPhase.awaitingAgent) {
      return true;
    }
    if (vasPhase == VoiceActivityPhase.conversing &&
        (coordinatorPhase == ConversationPhase.userSpeaking ||
            coordinatorPhase == ConversationPhase.postResponse)) {
      return true;
    }
    return false;
  }

  bool get pauseLikeReason => reason.contains('pause');
}

/// Pure policy for glassless phone-mic focus loss (testable, race-free decide).
abstract final class GlasslessMicFocusPolicy {
  GlasslessMicFocusPolicy._();

  static GlasslessMicFocusAction decide(GlasslessMicFocusContext ctx) {
    if (!ctx.glasslessStreaming) {
      return GlasslessMicFocusAction.ignore;
    }

    if (ctx.ttsActive) {
      final bargeNeedsMic =
          ctx.realtimeInterruptionEnabled &&
          ctx.voiceSessionMode.usesCloudAgentSpeech;
      // Restart mic only once speaking — earlier latch fights WebRTC priming.
      if (bargeNeedsMic && ctx.agentSpeaking) {
        return GlasslessMicFocusAction.recoverAndRestartMicForBarge;
      }
      // Thinking / soft-speak: recover route, defer mic; promote on speaking.
      return GlasslessMicFocusAction.recoverAndDeferMic;
    }

    // Mid-reply before speaking attr — recover playout, defer mic.
    if (ctx.midAgentReply) {
      if (ctx.pauseLikeReason) {
        return GlasslessMicFocusAction.recoverAndDeferMic;
      }
      return GlasslessMicFocusAction.recoverAndWatchdog;
    }

    if (ctx.pauseLikeReason) {
      return GlasslessMicFocusAction.deferMicOnly;
    }
    return GlasslessMicFocusAction.markStaleAndWatchdog;
  }

  /// Whether [decide] implies an immediate LiveKit audio-focus recover.
  static bool shouldRecoverLiveKit(GlasslessMicFocusAction action) {
    return action == GlasslessMicFocusAction.recoverAndRestartMicForBarge ||
        action == GlasslessMicFocusAction.recoverAndDeferMic ||
        action == GlasslessMicFocusAction.recoverAndWatchdog;
  }
}

/// Serialize glassless mic restarts (no stacked stop→start cycles).
class GlasslessMicRestartGate {
  GlasslessMicRestartGate({
    this.settleDelay = const Duration(milliseconds: 400),
  });

  final Duration settleDelay;

  int _generation = 0;
  bool _inFlight = false;

  bool get inFlight => _inFlight;

  void cancel() {
    _generation++;
    _inFlight = false;
  }

  void dispose() {
    cancel();
  }

  /// Runs [restart] after [settleDelay] (or the gate default), skipping if
  /// cancelled or superseded.
  Future<void> scheduleRestart({
    required Future<void> Function() restart,
    required bool Function() stillValid,
    required void Function(Object error) onError,
    Duration? settleDelay,
  }) async {
    final gen = ++_generation;
    if (_inFlight) {
      // Newer schedule wins after the in-flight cycle finishes via generation.
    }
    await Future<void>.delayed(settleDelay ?? this.settleDelay);
    if (gen != _generation || !stillValid()) {
      return;
    }
    _inFlight = true;
    try {
      await restart();
    } catch (e) {
      if (gen == _generation) {
        onError(e);
      }
    } finally {
      if (gen == _generation) {
        _inFlight = false;
      }
    }
  }
}
