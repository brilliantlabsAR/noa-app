import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/game/npc_challenge_activity_reporter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

part 'conversation_coordinator.g.dart';

/// Last known `lk.agent.state` value used for follow-up timeout gating.
enum AgentLifecycleState { unknown, listening, thinking, speaking }

// ─────────────────────────────────────────────────────────────────────────────
// ConversationPhase
// ─────────────────────────────────────────────────────────────────────────────

/// The authoritative phase of the post-wake-word conversation lifecycle.
///
/// State machine:
/// ```
/// idle              → notifyConversationEntered() → awaitingUserSpeech  [10 s timer]
/// awaitingUserSpeech → agent starts speaking        → agentSpeaking      (cancel 10 s)
/// awaitingUserSpeech → notifyUserSpeechDetected()   → userSpeaking
/// awaitingUserSpeech → 10 s no-speech               → timedOut
/// agentSpeaking     → agent stops speaking           → postResponse      [transcription-idle timer]
/// postResponse      → notifyUserSpeechDetected()    → userSpeaking       [10 s fallback]
/// postResponse      → (cloud) agent listening + no user STT → timedOut
/// postResponse      → (full on-device VAS) 15 s silence   → timedOut  [VAS handles reset]
/// userSpeaking      → agent starts speaking          → agentSpeaking     (cancel fallback)
/// userSpeaking      → 10 s no-TTS fallback (re-armed while speaking) → postResponse
/// userSpeaking      → hybrid commit_turn             → awaitingAgent     [4 s unanswered]
/// awaitingAgent     → lk.agent.state=thinking        → awaitingAgent     [60 s reply]
/// awaitingAgent     → 4 s, agent still listening     → awaitingUserSpeech
/// awaitingAgent     → 4 s, no lk.agent.state yet     → awaitingAgent [60 s reply]
/// postResponse      → (cloud) agent thinking         → awaitingAgent
/// timedOut          → reset()                        → idle
/// ```
enum ConversationPhase {
  /// Not in an active LK session.
  idle,

  /// Voice STT text was sent; waiting for agent reply (TTS / transcription).
  /// UI must not show wake-word idle during this phase.
  awaitingAgent,

  /// Entered conversing mode (WW fired OR button pressed).
  /// 10 s no-speech guard — returns to WW if user never speaks.
  awaitingUserSpeech,

  /// Agent TTS / PCM audio is flowing.
  /// Mic must be muted to prevent feedback.
  agentSpeaking,

  /// Agent finished speaking — follow-up window while agent is `listening`.
  /// Times out only after [_transcriptionIdleTimeout] with no user STT activity.
  postResponse,

  /// User spoke — 10 s no-TTS fallback, refreshed while speech continues.
  userSpeaking,

  /// A silence or fallback timer expired.
  /// VoiceActivityService should call _transitionToListening() then reset().
  timedOut,
}

// ─────────────────────────────────────────────────────────────────────────────
// ConversationCoordinator
// ─────────────────────────────────────────────────────────────────────────────

/// Central coordinator for all post-wake-word audio lifecycle events.
///
/// Owns all three timers (no-speech guard, silence, fallback) and exposes a
/// single [ConversationPhase] state that [VoiceActivityService] and
/// [MicMutingService] react to via `ref.listen`.
///
/// Nothing outside this class manages conversation timers.
@Riverpod(keepAlive: true)
class ConversationCoordinator extends _$ConversationCoordinator {
  static final _log = Logger('ConversationCoordinator');

  // ── Silence timeout durations ─────────────────────────────────
  /// Guard for entering conversing with no agent response (WW misfire or user say wake word and then silent / button tap).
  static const _noSpeechTimeout = Duration(seconds: 10);

  /// Silence window after agent finishes speaking while `lk.agent.state` is
  /// `listening` and no user `lk.transcription` activity arrives.
  static const _transcriptionIdleTimeout = Duration(seconds: 15);

  /// [userSpeaking] no-TTS fallback; re-armed via [refreshUserSpeakingFallback].
  static const userSpeakingFallbackTimeout = Duration(seconds: 10);

  /// Guard when lk.chat never arrives (photo/VLM stalls, RPC failure, etc.).
  static const _awaitingAgentTimeout = Duration(seconds: 60);

  /// Hybrid `commit_turn` with no `lk.agent.state=thinking` — re-open listen
  /// instead of freezing in [awaitingAgent] (uplink + Smart Turn are gated).
  /// The agent stays `listening` while it waits for the final transcript (up
  /// to 2.0 s) plus its 0.2 s endpointing delay, so this must be well above
  /// 2.2 s + network, or listen re-opens while the reply is still coming.
  static const hybridCommitUnansweredTimeout = Duration(milliseconds: 4000);

  /// After thinking → listening with no `speaking`, LLM often returned empty
  /// (`FinishReason.STOP`). Re-open listen instead of the 60 s freeze.
  static const emptyReplyAfterThinkingTimeout = Duration(milliseconds: 2000);

  /// Non-VAS: brief defer before idle after [timedOut]. Primary recovery is
  /// [notifyCloudUserSpeechDetected] on the first lk.transcription partial;
  /// this only covers the gap if timedOut still fires mid-utterance.
  static const _timedOutIdleResetDelay = Duration(seconds: 20);

  // ── Timers (keyed by the phase they guard) ────────────────────
  Timer? _noSpeechTimer;
  Timer? _transcriptionIdleTimer;
  Timer? _fallbackTimer;
  Timer? _awaitingAgentTimer;
  Timer? _timedOutResetTimer;

  /// The user said goodbye (`session_ended`): end the conversation as soon
  /// as Noa's goodbye has played, the same way as the post-reply silence
  /// timeout, instead of waiting out [_transcriptionIdleTimeout].
  bool _endAfterGoodbye = false;

  /// Ends the conversation if the goodbye never plays (outside
  /// [_cancelAllTimers], which every phase change runs).
  Timer? _goodbyeFallbackTimer;
  static const _goodbyeFallbackTimeout = Duration(seconds: 10);

  /// The last conversation was closed by a goodbye and no new one has started.
  bool _endedByGoodbye = false;

  /// Bumped on every [_cancelAllTimers] so stale timer callbacks no-op.
  int _timerGeneration = 0;

  AgentLifecycleState _agentLifecycle = AgentLifecycleState.unknown;

  /// Agent transcript painted this turn — treat as answered even if TTS fails.
  bool _agentTextReplyReceived = false;

  /// At least one turn in this conversation got an agent reply — gates the
  /// "+XP" burst so an empty session (no exchange) does not celebrate.
  bool _hadAnsweredTurn = false;

  /// Last Soniox text growth (hybrid transcript-stale EOT).
  DateTime? _cloudUserTranscriptChangedAt;
  int _cloudUserTranscriptChars = 0;

  DateTime? get cloudUserTranscriptChangedAt => _cloudUserTranscriptChangedAt;
  int get cloudUserTranscriptChars => _cloudUserTranscriptChars;

  /// Bound at LiveKit join — avoid reading voiceSessionModeProvider from LK callbacks.
  VoiceSessionMode _voiceSessionMode = VoiceSessionMode.hybridListening;

  /// fullOnDevice: VAS owns follow-up. Hybrid/cloud: gate via cloud STT + agent state.
  bool get _onDeviceVasGovernsFollowUp =>
      _voiceSessionMode == VoiceSessionMode.fullOnDevice;

  void bindVoiceSessionMode(VoiceSessionMode mode) {
    _voiceSessionMode = mode;
  }

  @override
  ConversationPhase build() {
    // Watch agentSpeakingProvider — coordinator is the single consumer of
    // isSpeaking transitions for timer/phase management.
    ref.listen<bool>(agentSpeakingProvider, _onAgentSpeakingChanged);
    ref.onDispose(_cancelAllTimers);
    ref.onDispose(_clearGoodbye);
    // A new turn that did open (wake word, or speech when the goodbye never
    // came) gets the normal follow-up window again.
    listenSelf((_, next) {
      if (next == ConversationPhase.userSpeaking && _endAfterGoodbye) {
        _log.info('[COORD] New turn after goodbye — conversation continues');
        _clearGoodbye();
      }
      if (next != ConversationPhase.idle &&
          next != ConversationPhase.timedOut) {
        _endedByGoodbye = false;
      }
    });
    return ConversationPhase.idle;
  }

  // ─────────────────────────────────────────────────────────────
  // Public API
  // ─────────────────────────────────────────────────────────────

  /// Call when the user sends chat (typed or voice STT) and lk.chat was delivered.
  ///
  /// Cancels the 10 s no-speech / re-arm guard so a dispatched turn is not
  /// treated as silence. Agent reply is tracked via [agentSpeakingProvider]
  /// (idle → [agentSpeaking] → [postResponse]).
  void notifyTextMessageSent() {
    if (state == ConversationPhase.awaitingUserSpeech ||
        state == ConversationPhase.userSpeaking ||
        state == ConversationPhase.timedOut) {
      _log.info('[COORD] Text sent — cancelled speech guard → awaitingAgent');
      _cancelAllTimers();
      state = ConversationPhase.awaitingAgent;
      _showAwaitingAgentLatencyMask();
      _armAwaitingAgentTimeout();
    }
  }

  /// Hybrid Smart Turn sealed the cloud turn. Wait briefly for thinking;
  /// if the agent stays `listening`, re-arm so the user is not stuck silent.
  void notifyHybridTurnCommitted() {
    if (state == ConversationPhase.awaitingUserSpeech ||
        state == ConversationPhase.userSpeaking ||
        state == ConversationPhase.timedOut) {
      _cancelAllTimers();
      state = ConversationPhase.awaitingAgent;
      _showAwaitingAgentLatencyMask();
      if (_agentLifecycle == AgentLifecycleState.listening) {
        _log.info(
          '[COORD] Hybrid turn committed → awaitingAgent '
          '(${hybridCommitUnansweredTimeout.inMilliseconds}ms unanswered watchdog)',
        );
        _armHybridCommitUnansweredWatchdog();
      } else {
        _log.info(
          '[COORD] Hybrid turn committed → awaitingAgent '
          '(${_awaitingAgentTimeout.inSeconds}s reply wait, '
          'agent=$_agentLifecycle)',
        );
        _armAwaitingAgentTimeout();
      }
    }
  }

  void _showAwaitingAgentLatencyMask() {
    if (!ref.mounted) {
      return;
    }
    try {
      ref.read(agentToolActivityProvider.notifier).reportAwaitingReply();
    } catch (_) {}
  }

  /// Call when conversing mode is entered — either by wake word detection or
  /// button tap. Starts the 10 s no-user-speech guard.
  void notifyConversationEntered() {
    if (_isStaleAgentSpeaking()) {
      _log.warning(
        '[COORD] Conversation entered while agentSpeaking with no agent '
        'audio — clearing stale phase',
      );
    } else if (state != ConversationPhase.idle &&
        state != ConversationPhase.timedOut &&
        state != ConversationPhase.awaitingAgent) {
      return;
    }
    _clearGoodbye();
    _transitionTo(
      ConversationPhase.awaitingUserSpeech,
      '[COORD] Conversation entered → awaitingUserSpeech (10 s guard)',
      () =>
          _noSpeechTimer = _scheduleTimer(_noSpeechTimeout, _onNoSpeechTimeout),
    );
  }

  /// Re-arm for the next utterance after STT completes with no result while
  /// in [userSpeaking], or after a hybrid commit the agent never picks up.
  /// Transitions directly to [awaitingUserSpeech] so the device keeps
  /// listening without needing a new wake word.
  void rearmForNextUtterance() {
    if (state != ConversationPhase.userSpeaking &&
        state != ConversationPhase.postResponse &&
        state != ConversationPhase.awaitingAgent) {
      _log.fine('[COORD] rearmForNextUtterance ignored (state=$state)');
      return;
    }
    _transitionTo(
      ConversationPhase.awaitingUserSpeech,
      '[COORD] Re-arming for next utterance → awaitingUserSpeech (10 s guard)',
      () =>
          _noSpeechTimer = _scheduleTimer(_noSpeechTimeout, _onNoSpeechTimeout),
    );
  }

  /// Enter [userSpeaking] from VAD (or barge); arms [userSpeakingFallbackTimeout].
  void notifyUserSpeechDetected() {
    if (state != ConversationPhase.postResponse &&
        state != ConversationPhase.awaitingUserSpeech &&
        state != ConversationPhase.agentSpeaking) {
      return;
    }
    if (ignoresSpeechForGoodbye) {
      _log.info('[COORD] Speech over the goodbye ignored — still ending');
      return;
    }
    _transitionTo(
      ConversationPhase.userSpeaking,
      '[COORD] User spoke → userSpeaking '
      '(${userSpeakingFallbackTimeout.inSeconds} s fallback)',
      _armUserSpeakingFallback,
    );
  }

  /// Stamp Soniox text growth (hybrid EOT). Safe no-op path for fullOnDevice.
  void noteCloudUserTranscriptProgress({required int chars}) {
    _cloudUserTranscriptChangedAt = DateTime.now();
    _cloudUserTranscriptChars = chars < 0 ? 0 : chars;
  }

  /// Clear hybrid transcript-stale stamps (new turn / leave conversing).
  void clearCloudUserTranscriptProgress() {
    _cloudUserTranscriptChangedAt = null;
    _cloudUserTranscriptChars = 0;
  }

  /// Cloud STT follow-up path (non-VAS / hybrid). Ignored during
  /// [agentSpeaking] (speaker→mic echo); real barge uses [notifyUserSpeechDetected].
  void notifyCloudUserSpeechDetected() {
    if (_onDeviceVasGovernsFollowUp) {
      return;
    }
    touchCloudUserTranscription();
    switch (state) {
      case ConversationPhase.postResponse:
      case ConversationPhase.awaitingUserSpeech:
        notifyUserSpeechDetected();
      case ConversationPhase.agentSpeaking:
        // Speaker bleed / TTS echo — do not flip to userSpeaking.
        break;
      case ConversationPhase.idle:
      case ConversationPhase.timedOut:
        if (_endedByGoodbye) {
          _log.info('[COORD] Late cloud STT after a goodbye ignored');
          return;
        }
        _enterUserSpeakingFromCloud(
          state == ConversationPhase.timedOut
              ? '[COORD] Cloud STT during timedOut → userSpeaking'
              : '[COORD] Cloud STT during idle → userSpeaking',
        );
      case ConversationPhase.userSpeaking:
        refreshUserSpeakingFallback();
      case ConversationPhase.awaitingAgent:
        break;
    }
  }

  /// Re-arm [userSpeakingFallbackTimeout]; callers should throttle (~1 s).
  void refreshUserSpeakingFallback() {
    if (state != ConversationPhase.userSpeaking) {
      return;
    }
    _armUserSpeakingFallback();
  }

  void _armUserSpeakingFallback() {
    _timedOutResetTimer?.cancel();
    _timedOutResetTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = _scheduleTimer(
      userSpeakingFallbackTimeout,
      _onFallbackTimeout,
    );
  }

  /// Call on every user `lk.transcription` chunk while in [postResponse] to
  /// reset the agent-listening / no-STT idle timer (including interim repeats).
  void touchCloudUserTranscription() {
    if (_onDeviceVasGovernsFollowUp) {
      return;
    }
    if (state == ConversationPhase.postResponse && !_endAfterGoodbye) {
      _armTranscriptionIdleTimer();
    }
  }

  /// Mirrors `lk.agent.state` for cloud follow-up timeout gating only.
  void notifyAgentLifecycleState(String? agentState) {
    if (_onDeviceVasGovernsFollowUp) {
      return;
    }
    final next = switch (agentState) {
      'speaking' => AgentLifecycleState.speaking,
      'listening' => AgentLifecycleState.listening,
      'thinking' => AgentLifecycleState.thinking,
      _ => AgentLifecycleState.unknown,
    };
    if (_agentLifecycle == next) {
      return;
    }
    final previous = _agentLifecycle;
    _agentLifecycle = next;
    if (next == AgentLifecycleState.thinking) {
      _agentTextReplyReceived = false;
      _onAgentThinking();
    } else if (next == AgentLifecycleState.speaking) {
      _agentTextReplyReceived = true;
      _hadAnsweredTurn = true;
    } else if (next == AgentLifecycleState.listening &&
        previous == AgentLifecycleState.thinking) {
      _onAgentListeningAfterThinking();
    }
  }

  /// Agent reply text landed — skip empty-reply re-arm if TTS later fails.
  void notifyAgentTextReplyReceived() {
    // Counts for the end-of-conversation XP in every mode — full on-device
    // replies are text, so this is the only "Noa answered" signal there.
    _hadAnsweredTurn = true;
    if (_onDeviceVasGovernsFollowUp) {
      return;
    }
    _agentTextReplyReceived = true;
    if (state == ConversationPhase.awaitingAgent &&
        _agentLifecycle == AgentLifecycleState.listening) {
      _completeAwaitingAgentWithTextReply();
    }
  }

  /// lk.chat final reply text landed — counts for the end-of-conversation XP.
  /// Full on-device never reaches [notifyAgentTextReplyReceived] (that is the
  /// hybrid transcription path), so this is its "Noa answered" signal.
  void markConversationAnswered() {
    _hadAnsweredTurn = true;
  }

  /// Glassless-only fallback: arm the follow-up window when the agent
  /// finished a voice turn but [agentSpeakingProvider] never transitioned
  /// (transcription-only reply where local TTS failed or was skipped).
  void armPostResponseForVoiceFollowUp() {
    if (_overlayOwnsVoiceLifecycle()) {
      return;
    }
    if (state != ConversationPhase.idle &&
        state != ConversationPhase.awaitingAgent) {
      return;
    }
    _transitionTo(
      ConversationPhase.postResponse,
      _onDeviceVasGovernsFollowUp
          ? '[COORD] Agent reply complete → postResponse (VAS silence)'
          : '[COORD] Agent reply complete → postResponse (transcription-idle)',
      _armPostResponseFollowUpTimer,
    );
  }

  /// The agent ended the conversation on the user's goodbye. Its goodbye
  /// reply still plays; the conversation ends right after it, exactly like
  /// the post-reply silence timeout (back to wake word, capture keeps going).
  void endAfterGoodbye({String? reason}) {
    if (state == ConversationPhase.idle ||
        state == ConversationPhase.timedOut) {
      _log.info('[COORD] Goodbye ($reason) — no conversation open');
      return;
    }
    _log.info('[COORD] Goodbye ($reason) — ending after the reply plays');
    _endAfterGoodbye = true;
    _goodbyeFallbackTimer?.cancel();
    _goodbyeFallbackTimer = Timer(_goodbyeFallbackTimeout, () {
      _goodbyeFallbackTimer = null;
      if (!_endAfterGoodbye) {
        return;
      }
      // Already ended some other way: drop the flag so it cannot give the
      // next conversation's first reply the short goodbye window.
      if (state == ConversationPhase.idle ||
          state == ConversationPhase.timedOut) {
        _clearGoodbye();
        return;
      }
      if (state == ConversationPhase.agentSpeaking) {
        return;
      }
      _log.info('[COORD] Goodbye reply never finished → timedOut');
      _endGoodbyeConversation();
    });
    if (state == ConversationPhase.postResponse) {
      _armPostResponseFollowUpTimer();
    }
  }

  void _clearGoodbye() {
    _endAfterGoodbye = false;
    _goodbyeFallbackTimer?.cancel();
    _goodbyeFallbackTimer = null;
  }

  void _endGoodbyeConversation() {
    _clearGoodbye();
    _cancelAllTimers();
    _endedByGoodbye = true;
    state = ConversationPhase.timedOut;
    if (!_onDeviceVasGovernsFollowUp) {
      _scheduleTimedOutIdleResetIfNeeded();
    }
  }

  /// Call when the conversation ends: conversing → capturing (wake word
  /// needed again), or the LK session ends. Resets everything to idle.
  void notifyConversationEnded() {
    _clearGoodbye();
    // The silence timeout may already have reset the phase to idle — the
    // end-of-conversation XP must still fire.
    if (state == ConversationPhase.idle) {
      _celebrateAnsweredConversation();
      return;
    }
    _log.info('[COORD] Conversation ended → idle');
    _cancelAllTimers();
    _agentLifecycle = AgentLifecycleState.unknown;
    _agentTextReplyReceived = false;
    state = ConversationPhase.idle;
    _celebrateAnsweredConversation();
  }

  /// "+XP" when a conversation that got at least one Noa reply ends and the
  /// app is back to capturing (wake word needed again).
  void _celebrateAnsweredConversation() {
    if (!_hadAnsweredTurn) {
      return;
    }
    _hadAnsweredTurn = false;
    ref
        .read(xpBurstProvider.notifier)
        .trigger(source: XpBurstSource.conversation);
    // Same once-per-answered-conversation edge. Not while an overlay owns
    // voice: mini apps never trigger, story is raised server-side, and an
    // encounter/genesis/evolution turn is not a Noa conversation.
    if (!_overlayOwnsVoiceLifecycle()) {
      ref
          .read(npcChallengeActivityReporterProvider)
          .reportFinished(NpcChallengeTrigger.conversation);
    }
  }

  /// [agentSpeaking] has no timer; it only leaves on the agent-speaking
  /// false edge, which is dropped while an overlay owns voice.
  bool _isStaleAgentSpeaking() =>
      state == ConversationPhase.agentSpeaking &&
      !ref.read(agentSpeakingProvider);

  /// Call on overlay exit, before the agent-speaking gate is reset.
  void clearStaleAgentSpeaking() {
    if (!_isStaleAgentSpeaking()) {
      return;
    }
    _clearGoodbye();
    _transitionTo(
      ConversationPhase.idle,
      '[COORD] Stale agentSpeaking after overlay → idle',
    );
  }

  /// Call after [VoiceActivityService] has handled the [timedOut] phase
  /// (i.e. after `_transitionToListening()` completes). Resets to idle.
  void reset() {
    if (state != ConversationPhase.timedOut) {
      return;
    }
    _clearGoodbye();
    _log.info('[COORD] Reset after timedOut → idle');
    state = ConversationPhase.idle;
  }

  // ─────────────────────────────────────────────────────────────
  // agentSpeakingProvider listener
  // ─────────────────────────────────────────────────────────────

  bool _overlayOwnsVoiceLifecycle() {
    try {
      // container.read: the overlay manager depends on the chat overlay, which
      // listens to this coordinator — a ref.read would close that loop.
      return ref.container.read(appOverlayManagerProvider);
    } catch (_) {
      return false;
    }
  }

  void _onAgentSpeakingChanged(bool? previous, bool next) {
    if (previous == next) {
      return;
    }
    if (_overlayOwnsVoiceLifecycle()) {
      return;
    }
    // Fix: If the user taps logout while speaking, the app wasn’t returning
    // to idle and could crash. This check ensures a safe transition.
    //
    // Note: We defer state updates to a microtask because this listener can
    // fire during widget build (Riverpod mounts eagerly). Updating state
    // mid-build causes "modify provider while building" errors.
    Future.microtask(() {
      if (!ref.mounted) {
        return;
      }
      if (next) {
        // Agent started speaking — cancel all pending timers.
        _transitionTo(
          ConversationPhase.agentSpeaking,
          '[COORD] Agent started speaking → agentSpeaking',
        );
      } else {
        // Attribute/PCM flicker while the user turn is still open — do not arm
        // a follow-up silence window or cancel the userSpeaking fallback.
        if (state == ConversationPhase.userSpeaking ||
            state == ConversationPhase.awaitingAgent) {
          _log.fine(
            '[COORD] Agent stopped speaking ignored — user turn in flight ($state)',
          );
          return;
        }
        // Agent finished speaking → follow-up while agent listens for user STT.
        _transitionTo(
          ConversationPhase.postResponse,
          _onDeviceVasGovernsFollowUp
              ? '[COORD] Agent stopped speaking → postResponse (VAS silence)'
              : '[COORD] Agent stopped speaking → postResponse (transcription-idle)',
          _armPostResponseFollowUpTimer,
        );
      }
    });
  }

  // ─────────────────────────────────────────────────────────────
  // Timer callbacks
  // ─────────────────────────────────────────────────────────────

  void _onNoSpeechTimeout() {
    _noSpeechTimer = null;
    if (state == ConversationPhase.awaitingUserSpeech) {
      _log.info('[COORD] No user speech after 10 s → timedOut');
      state = ConversationPhase.timedOut;
      // On non-VAS (Android) VoiceActivityService never runs, so missing calls
      // reset() after timedOut.
      if (!VasCapability.isSupported()) {
        _log.info('[COORD] Non-VAS: auto-resetting timedOut → idle');
        state = ConversationPhase.idle;
      }
    }
  }

  void _onTranscriptionIdleTimeout() {
    _transcriptionIdleTimer = null;
    if (state != ConversationPhase.postResponse) {
      return;
    }
    // Before the goodbye check: a reply still in flight plays first, and the
    // goodbye ends the conversation after it (or the goodbye fallback does).
    if (_agentLifecycle == AgentLifecycleState.thinking) {
      _log.fine(
        '[COORD] Transcription idle ignored — agent thinking (turn in flight)',
      );
      return;
    }
    if (_endAfterGoodbye) {
      if (haloStillPlayingSpeech()) {
        _transcriptionIdleTimer = _scheduleTimer(
          _goodbyeDrainPoll,
          _onTranscriptionIdleTimeout,
        );
        return;
      }
      _log.info('[COORD] Goodbye played → timedOut');
      _endGoodbyeConversation();
      return;
    }
    if (_agentLifecycle != AgentLifecycleState.listening) {
      _log.fine('[COORD] Transcription idle ignored — agent $_agentLifecycle');
      _armTranscriptionIdleTimer();
      return;
    }
    _log.info('[COORD] No user transcription while agent listening → timedOut');
    state = ConversationPhase.timedOut;
    _scheduleTimedOutIdleResetIfNeeded();
  }

  void _onVasPostResponseSilenceTimeout() {
    _transcriptionIdleTimer = null;
    if (state != ConversationPhase.postResponse) {
      return;
    }
    // Defense: if agent lifecycle somehow advanced while on the VAS silence
    // path, do not drop the turn (mirrors [_onTranscriptionIdleTimeout]).
    // Checked before the goodbye so a reply still in flight plays first.
    if (_agentLifecycle == AgentLifecycleState.thinking) {
      _log.info(
        '[COORD] VAS post-response silence ignored — agent thinking → awaitingAgent',
      );
      _transitionTo(
        ConversationPhase.awaitingAgent,
        null,
        _armAwaitingAgentTimeout,
      );
      return;
    }
    if (_endAfterGoodbye) {
      if (haloStillPlayingSpeech()) {
        _transcriptionIdleTimer = _scheduleTimer(
          _goodbyeDrainPoll,
          _onVasPostResponseSilenceTimeout,
        );
        return;
      }
      _log.info('[COORD] Goodbye played → timedOut');
      _endGoodbyeConversation();
      return;
    }
    _log.info('[COORD] VAS post-response silence expired → timedOut');
    state = ConversationPhase.timedOut;
  }

  void _onFallbackTimeout() {
    _fallbackTimer = null;
    if (state != ConversationPhase.userSpeaking) {
      return;
    }
    _log.info(
      '[COORD] ${userSpeakingFallbackTimeout.inSeconds} s fallback — '
      'agent never spoke, restarting silence window',
    );
    _transitionTo(
      ConversationPhase.postResponse,
      null, // already logged above
      _armPostResponseFollowUpTimer,
    );
  }

  void _onAgentThinking() {
    if (_onDeviceVasGovernsFollowUp) {
      return;
    }
    if (state == ConversationPhase.awaitingAgent) {
      _log.info(
        '[COORD] Agent thinking while awaitingAgent — extending reply wait',
      );
      _armAwaitingAgentTimeout();
      return;
    }
    // Stay in userSpeaking until the turn seals — thinking can precede STT finals.
    if (state != ConversationPhase.postResponse) {
      return;
    }
    _transitionTo(
      ConversationPhase.awaitingAgent,
      '[COORD] Agent thinking → awaitingAgent',
      _armAwaitingAgentTimeout,
    );
  }

  void _onAgentListeningAfterThinking() {
    if (state != ConversationPhase.awaitingAgent) {
      return;
    }
    if (_agentTextReplyReceived) {
      _completeAwaitingAgentWithTextReply();
      return;
    }
    _log.info(
      '[COORD] Agent listening after thinking with no speech — '
      'empty-reply watchdog',
    );
    _armEmptyReplyAfterThinkingWatchdog();
  }

  void _completeAwaitingAgentWithTextReply() {
    _agentTextReplyReceived = false;
    _transitionTo(
      ConversationPhase.postResponse,
      '[COORD] Agent text reply (no speaking / TTS fail) → postResponse',
      _armPostResponseFollowUpTimer,
    );
  }

  // ─────────────────────────────────────────────────────────────
  // Internal helpers
  // ─────────────────────────────────────────────────────────────

  /// Cancel all timers, set [state] to [phase], optionally log, then run
  /// [startTimer] to arm the next timer for that phase.
  void _transitionTo(
    ConversationPhase phase,
    String? logMessage, [
    void Function()? startTimer,
  ]) {
    _cancelAllTimers();
    if (logMessage != null) _log.info(logMessage);
    state = phase;
    startTimer?.call();
  }

  void _cancelAllTimers() {
    _timerGeneration++;
    _noSpeechTimer?.cancel();
    _noSpeechTimer = null;
    _transcriptionIdleTimer?.cancel();
    _transcriptionIdleTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _awaitingAgentTimer?.cancel();
    _awaitingAgentTimer = null;
    _timedOutResetTimer?.cancel();
    _timedOutResetTimer = null;
  }

  void _armHybridCommitUnansweredWatchdog() {
    _awaitingAgentTimer?.cancel();
    if (state != ConversationPhase.awaitingAgent) {
      return;
    }
    _awaitingAgentTimer = _scheduleTimer(hybridCommitUnansweredTimeout, () {
      _awaitingAgentTimer = null;
      if (state != ConversationPhase.awaitingAgent) {
        return;
      }
      if (_agentLifecycle == AgentLifecycleState.thinking ||
          _agentLifecycle == AgentLifecycleState.speaking) {
        _log.info(
          '[COORD] Hybrid commit watchdog — agent already $_agentLifecycle, '
          'extending reply wait',
        );
        _armAwaitingAgentTimeout();
        return;
      }
      if (_agentLifecycle == AgentLifecycleState.unknown) {
        _log.info(
          '[COORD] Hybrid commit watchdog — no lk.agent.state yet, '
          'using full awaitingAgent timeout',
        );
        _armAwaitingAgentTimeout();
        return;
      }
      _log.info(
        '[COORD] Hybrid commit unanswered (agent=listening) — re-arm listen',
      );
      rearmForNextUtterance();
    });
  }

  void _armEmptyReplyAfterThinkingWatchdog() {
    _awaitingAgentTimer?.cancel();
    if (state != ConversationPhase.awaitingAgent) {
      return;
    }
    _awaitingAgentTimer = _scheduleTimer(emptyReplyAfterThinkingTimeout, () {
      _awaitingAgentTimer = null;
      if (state != ConversationPhase.awaitingAgent) {
        return;
      }
      if (_agentLifecycle == AgentLifecycleState.speaking ||
          _agentLifecycle == AgentLifecycleState.thinking) {
        _log.info(
          '[COORD] Empty-reply watchdog — agent already $_agentLifecycle',
        );
        if (_agentLifecycle == AgentLifecycleState.thinking) {
          _armAwaitingAgentTimeout();
        }
        return;
      }
      _log.info(
        '[COORD] Empty agent reply after thinking (agent=$_agentLifecycle) — '
        're-arm listen',
      );
      rearmForNextUtterance();
    });
  }

  void _armAwaitingAgentTimeout() {
    _awaitingAgentTimer?.cancel();
    if (state != ConversationPhase.awaitingAgent) {
      return;
    }
    _awaitingAgentTimer = _scheduleTimer(_awaitingAgentTimeout, () {
      _awaitingAgentTimer = null;
      if (state == ConversationPhase.awaitingAgent) {
        _log.info('[COORD] awaitingAgent timeout — no agent reply → timedOut');
        unawaited(_surfaceAwaitingAgentTimeout());
        state = ConversationPhase.timedOut;
        _scheduleTimedOutIdleResetIfNeeded();
      }
    });
  }

  /// Bubble + optional VAS TTS when chat was sent but no agent reply arrived.
  Future<void> _surfaceAwaitingAgentTimeout() async {
    if (!ref.mounted) {
      return;
    }
    try {
      await ref
          .read(agentRpcClientProvider.notifier)
          .deliverUserFacingMessage(
            InteractionConstants.agentRpcUnavailableTts,
            dedupeKey: 'awaiting_agent_timeout',
          );
    } catch (e, st) {
      _log.warning('[COORD] awaitingAgent timeout UX failed: $e', e, st);
    }
  }

  Timer _scheduleTimer(Duration duration, void Function() onFire) {
    final generation = _timerGeneration;
    return Timer(duration, () {
      if (generation != _timerGeneration) {
        return;
      }
      onFire();
    });
  }

  /// Short pause after the goodbye reply so a second reply in the same turn
  /// can still start (back to [agentSpeaking]). Audio Halo still has queued
  /// is waited for separately ([haloStillPlayingSpeech]), so this stays short.
  static const goodbyeSettle = Duration(milliseconds: 500);

  /// How often the goodbye end re-checks whether Halo finished playing.
  static const _goodbyeDrainPoll = Duration(milliseconds: 250);

  /// True while Halo still has goodbye speech queued; ending then would cut
  /// it (capturing clears the speaker queue).
  @visibleForTesting
  static bool Function() haloStillPlayingSpeech = () =>
      HaloAudioTxBridge.isSpeechTransmitting;

  /// The user said goodbye and the conversation ends once it has played.
  bool get isEndingAfterGoodbye => _endAfterGoodbye;

  /// Noa's goodbye is playing or has just played. The agent goes to standby
  /// with it and stops listening, so speech now must not cut it or open a
  /// turn nobody hears: the next conversation starts with "Hey Noa" or a tap.
  bool get ignoresSpeechForGoodbye =>
      _endAfterGoodbye &&
      (state == ConversationPhase.agentSpeaking ||
          state == ConversationPhase.postResponse);

  /// A goodbye closed the conversation and nothing has reopened it. Speech
  /// still being transcribed must not: that takes a wake word or a tap.
  bool get endedByGoodbye => _endedByGoodbye;

  /// No follow-up window after a goodbye: end shortly after it has played.
  Duration get _postResponseWindow =>
      _endAfterGoodbye ? goodbyeSettle : _transcriptionIdleTimeout;

  void _armPostResponseFollowUpTimer() {
    if (_onDeviceVasGovernsFollowUp) {
      _armVasPostResponseSilenceTimer();
    } else {
      _armTranscriptionIdleTimer();
    }
  }

  void _armVasPostResponseSilenceTimer() {
    _transcriptionIdleTimer?.cancel();
    if (state != ConversationPhase.postResponse) {
      return;
    }
    _transcriptionIdleTimer = _scheduleTimer(
      _postResponseWindow,
      _onVasPostResponseSilenceTimeout,
    );
  }

  void _armTranscriptionIdleTimer() {
    _transcriptionIdleTimer?.cancel();
    if (state != ConversationPhase.postResponse) {
      return;
    }
    _transcriptionIdleTimer = _scheduleTimer(
      _postResponseWindow,
      _onTranscriptionIdleTimeout,
    );
  }

  void _enterUserSpeakingFromCloud(String logMessage) {
    _transitionTo(
      ConversationPhase.userSpeaking,
      logMessage,
      _armUserSpeakingFallback,
    );
  }

  /// Non-VAS has no [VoiceActivityService] to call [reset] after timedOut.
  /// Defer idle so lk.transcription can still promote a follow-up utterance.
  void _scheduleTimedOutIdleResetIfNeeded() {
    if (VasCapability.isSupported()) {
      return;
    }
    _timedOutResetTimer?.cancel();
    _timedOutResetTimer = _scheduleTimer(_timedOutIdleResetDelay, () {
      _timedOutResetTimer = null;
      if (state == ConversationPhase.timedOut) {
        _log.info(
          '[COORD] Non-VAS: timedOut → idle (no cloud follow-up detected)',
        );
        state = ConversationPhase.idle;
      }
    });
  }
}
