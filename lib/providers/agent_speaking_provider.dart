import 'dart:async';

import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'agent_speaking_provider.g.dart';

/// Provider that tracks whether the LiveKit agent is currently speaking.
///
/// Detection method:
/// 1. Attribute-based: Monitors 'lk.agent.state' (listening, thinking, speaking)
/// 2. PCM-based: Monitors audio data flow (for Halo/speaker mode where attributes might lag/fail)
///
/// [ConversationCoordinator] subscribes to this provider and owns all timer logic.
/// This notifier is a pure isSpeaking bool — no side-effects.
@Riverpod(keepAlive: true)
class AgentSpeaking extends _$AgentSpeaking {
  static final _log = Logger('AgentSpeaking');

  Timer? _drainTimer;

  // Track which mode we're using to prevent conflicts
  bool _isPcmMode = false;
  bool _isLocalTtsMode = false;

  /// When true, ignore cloud [lk.agent.state=speaking] until local TTS starts.
  bool _deferCloudSpeaking = false;

  /// Last cloud lk.agent.state speaking bit — PCM tail must not clear mid-reply.
  bool _cloudAttrSpeaking = false;

  /// True when local TTS owns the speaking state — either actively streaming
  /// (_isLocalTtsMode) or waiting for local TTS to start (_deferCloudSpeaking).
  /// External code (display controller) should not reset to "Listening" while
  /// this is true.
  bool get isLocalTtsLocked => _isLocalTtsMode || _deferCloudSpeaking;

  @override
  bool build() => false;

  /// Set the speaking state based on agent state attribute.
  /// Called when agent state changes (listening, thinking, speaking).
  /// This is used for Speaker/Headphones mode where the agent sends normal audio tracks.
  /// Suppress cloud agent-speaking until local TTS or chat text is ready.
  void beginDeferCloudSpeaking() {
    _deferCloudSpeaking = true;
    _log.info('[AGENT_SPEAKING] Deferring cloud speaking attribute');
  }

  void endDeferCloudSpeaking() {
    if (!_deferCloudSpeaking) {
      return;
    }
    _deferCloudSpeaking = false;
    _log.info('[AGENT_SPEAKING] Cloud speaking deferral cleared');
  }

  void setState(
    bool isSpeaking, {
    bool tailOnEnd = false,
    Duration tail = const Duration(milliseconds: 600),
  }) {
    _log.info(
      '[AGENT_SPEAKING] setState called: $isSpeaking (current: $state)',
    );
    // Track cloud attr even when PCM owns the drain — prevents mid-TTS flicker.
    if (isSpeaking) {
      _cloudAttrSpeaking = true;
    } else {
      _cloudAttrSpeaking = false;
    }
    if (_deferCloudSpeaking && isSpeaking) {
      _log.info(
        '[AGENT_SPEAKING] Ignoring cloud speaking — deferred for local TTS',
      );
      return;
    }
    if (_isLocalTtsMode) {
      _log.info(
        '[AGENT_SPEAKING] Ignoring setState - locked by Local TTS playback',
      );
      return;
    }
    if (_isPcmMode && _drainTimer?.isActive == true && !isSpeaking) {
      // Halo LC3 / comfort PCM can keep arriving after lk.agent.state=listening.
      // Extending the latch here held "speaking" for tens of seconds.
      _log.info(
        '[AGENT_SPEAKING] Cloud listening — draining PCM latch '
        '(${tailOnEnd ? "${tail.inMilliseconds}ms" : "now"})',
      );
      if (tailOnEnd && state) {
        _drainTimer?.cancel();
        _isPcmMode = true;
        _drainTimer = Timer(tail, () {
          _log.info('[AGENT_SPEAKING] Speaking stopped (listening drain)');
          state = false;
          _isPcmMode = false;
        });
        return;
      }
      _drainTimer?.cancel();
      _isPcmMode = false;
    }

    if (!isSpeaking && state && tailOnEnd) {
      _isPcmMode = true;
      _drainTimer?.cancel();
      _drainTimer = Timer(tail, () {
        _log.info('[AGENT_SPEAKING] Speaking stopped (cloud attr tail)');
        state = false;
        _isPcmMode = false;
      });
      return;
    }

    final previousState = state;

    // Cancel any pending PCM timer since we have explicit state
    _drainTimer?.cancel();
    _isPcmMode = false;
    state = isSpeaking;
    if (previousState != isSpeaking) {
      _log.info(
        '[AGENT_SPEAKING] State changed: $previousState -> $isSpeaking',
      );
    }
  }

  /// Called when PCM audio data is received from the agent.
  /// [chunkDuration] is the calculated duration of the audio chunk.
  /// This is used for Halo/PCM mode where the agent sends raw audio over a custom channel.
  /// [tail] — how long to stay "speaking" after the last speech-level PCM chunk.
  /// RTC renderer playout is real-time; use a short tail (not utterance length).
  /// Callers pass [LiveKitConfig.rtcPcmSpeakingTail]; this default is only a
  /// fallback and is kept short to avoid post-speech dead time.
  Future<void> onPcmReceived({
    Duration tail = const Duration(milliseconds: 600),
  }) async {
    if (!_cloudAttrSpeaking) {
      // Leftover Halo TX after listening must not re-arm agentSpeaking.
      return;
    }
    // Audible cloud PCM means the agent is speaking — clear local TTS deferral.
    endDeferCloudSpeaking();
    _isPcmMode = true;

    if (!state) {
      _log.info('[PCM] Speaking started');
      state = true;
    }

    _drainTimer?.cancel();
    _armPcmDrainTimer(tail);
  }

  void _armPcmDrainTimer(Duration tail) {
    _drainTimer = Timer(tail, () {
      if (_cloudAttrSpeaking) {
        _log.fine('[PCM] Tail expired but cloud still speaking — holding');
        _armPcmDrainTimer(tail);
        return;
      }
      _log.info('[PCM] Speaking stopped (timer expired)');
      state = false;
      _isPcmMode = false;
    });
  }

  /// Lock the speaking state for local on-device TTS.
  /// This bypasses PCM timers and ignores LiveKit attribute changes until released.
  void setLocalTtsState(bool isSpeaking) {
    // Called per TTS chunk — change-only info log below keeps this hot path
    // out of the log pipe while audio is streaming.
    if (isSpeaking) {
      endDeferCloudSpeaking();
    }
    _isLocalTtsMode = isSpeaking;

    // Clear PCM state just in case
    _drainTimer?.cancel();
    _isPcmMode = false;

    final previousState = state;
    state = isSpeaking;
    if (previousState != isSpeaking) {
      _log.info(
        '[AGENT_SPEAKING] State changed (local TTS): $previousState -> $isSpeaking',
      );
    }
  }

  /// Reset the speaking state (called on disconnect, etc.)
  void reset() {
    _drainTimer?.cancel();
    _drainTimer = null;
    _isPcmMode = false;
    _isLocalTtsMode = false;
    _deferCloudSpeaking = false;
    _cloudAttrSpeaking = false;
    state = false;
  }
}
