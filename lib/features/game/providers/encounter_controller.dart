import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/utils/quota_api_error.dart';
import 'package:noa/core/utils/signed_url_expiry.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/avatar/services/halo_display_avatar_bytes.dart';
import 'package:noa/features/avatar/post_fight_stat_provider.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/services/encounter_outcome_sound_service.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';
import 'package:noa/features/game/models/pvp_quiz_state.dart';
import 'package:noa/features/game/models/quiz_answer_feedback.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/features/game/support/pvp_turn_signal.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/overlay/support/overlay_session_teardown.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/game_session_mapper.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/game_gateway_service.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/services/voice_activity_service.dart';

part 'encounter/encounter_begin_mixin.dart';
part 'encounter/encounter_chat_mixin.dart';
part 'encounter/encounter_combat_mixin.dart';
part 'encounter/encounter_outcome_mixin.dart';
part 'encounter/encounter_pvp_quiz_mixin.dart';
part 'encounter/encounter_state_mixin.dart';

enum EncounterStatus {
  idle,
  introPrompt, // challenge prompt + VS intro chat phases

  combat, // In combat (rounds)
  victory, // Won
  defeat, // Lost
}

/// Sub-phase within [EncounterStatus.introPrompt] for the cinematic
/// in-place chat overlay (Genesis-style, no navigation).
enum EncounterChatPhase {
  /// NPC challenge bubble shown; waiting for Y/N input.
  challengePrompt,

  /// User accepted — show player's name in large bubble above avatar.
  playerNameReveal,

  /// VS logo animates in between player and opponent.
  vsAnimation,

  /// Opponent avatar swaps in with opponent name; fades before combat.
  opponentReveal,

  /// Player declined — briefly show the NPC's decline response line.
  declined,
}

enum EncounterCombatStep {
  pickingMove, // player is choosing their move
  playerWindup, // player has committed a move; short beat before opponent counter
  opponentAttack, // play opponent attack animation/video
  narrativeTaunt, // NPC taunt typing out in blue before the narrative step
  narrativeReveal, // server narrative typing out cinematically; input hidden
  waitingForOpponent, // async PvP: move submitted, waiting for the other player
  pvpToBeContinued, // async PvP: move sent, "To be continued" for 2s then exit
}

class EncounterState {
  final EncounterStatus status;
  final EncounterPayload? data;
  final String? encounterId; // DB ID
  final int currentRoundIndex; // For tracking rounds
  final List<String> chosenActionTypes; // Player selections so far
  final EncounterCombatStep combatStep;
  final bool showOutcomeOverlay; // Story overlay
  final String? lastPlayerMove; // player's last submitted text for display
  final String?
  lastNarrative; // question text / openening or carryover for this round

  /// Server-side story paragraph for this round (set during narrativeReveal).
  /// Stored separately from [lastNarrative] so the main NPC bubble
  /// keeps showing the frozen opener/carryover text unchanged.
  final String? pvcNarrativeForReveal;

  /// NPC taunt from the server round result — shown in BLUE during narrativeReveal.
  final String? pvcNarrativeTaunt;

  /// PvP-only: the "previous context" blue bubble shown persistently during
  /// [EncounterCombatStep.pickingMove]. Carries the opener (after challenge accept),
  /// the round narrative (after round_resolved), or previous_round_narrative
  /// (on challenge_turn notification resume).
  final String? pvpContextNarrative;

  /// Sub-phase for the in-place chat overlay during [EncounterStatus.introPrompt].
  /// Null when not in the intro chat flow.
  final EncounterChatPhase? chatPhase;

  /// The authenticated user's display name, shown in the playerNameReveal phase.
  final String? playerDisplayName;

  /// True when the backend session is still alive and can accept API calls
  /// (e.g. answer submission). False for scheduler-dispatched encounters where
  /// the session is deleted after payload creation.
  final bool hasLiveSession;

  /// True when this is a PvP (Player vs Player) session.
  final bool isPvp;

  /// True for `/api/game/non_combat_pve/*` sessions (no intro/VS/outcome screens).
  final bool isNonCombatPve;

  /// Tappable answers for the current non-combat question (2–4). Null when
  /// the NPC asked an open question — voice / text input only.
  final List<String>? nonCombatOptions;

  /// A player-made NPC's message (`interaction_type: "message"`): its creator's
  /// text, shown as is with a close button. Nothing to answer, no input.
  final bool nonCombatIsMessage;

  /// Trivia verdict for the answered non-combat question. Null when the
  /// question had no right answer — no verdict is ever shown then.
  final bool? nonCombatIsCorrect;

  /// The right option, shown with a wrong answer.
  final String? nonCombatCorrectOption;

  /// PvP quiz match only: this player's view (null for a free-text match).
  final PvpQuizState? pvpQuiz;

  /// PvP ended level (quiz draw): the outcome flow runs as a non-win, but the
  /// badge, sound and glasses show a draw instead of "You Lose".
  final bool pvpDraw;

  /// The viewer's answer clock reached zero: the buttons are dead and the
  /// result push (or the settle read) decides the match.
  final bool pvpClockExpired;

  /// PvP is always a quiz. True when the match read never produced a quiz
  /// block (questions not generated): the HUD shows "couldn't set up" with
  /// Close instead of any move input.
  final bool pvpQuizSetupFailed;

  /// The tapped option, then its verdict, while the buttons stay up
  /// (PvP quiz and NPC non-combat).
  final QuizAnswerFeedback? answerFeedback;

  /// Tappable answers for the current question (non-combat or PvP quiz).
  List<String> get answerOptions {
    final quiz = pvpQuiz;
    if (isPvp && quiz != null && quiz.hasQuestion) {
      return quiz.options;
    }
    if (isNonCombatPve) {
      return nonCombatOptions ?? const [];
    }
    return const [];
  }

  /// True when the player answers by tapping an option — no text input / mic.
  /// A player NPC's message has no answer at all, so it never opens the input.
  /// PvP is quiz-only: the free-text move input never arms for it, even
  /// while the questions are still on their way.
  bool get answersByOptions =>
      isPvp ||
      answerOptions.isNotEmpty ||
      (isNonCombatPve && nonCombatIsMessage);

  /// Notification row to mark read after XP completion.
  final String? pendingEncounterNotificationId;

  /// True when the encounter screen is shown but server data hasn't arrived yet.
  /// The encounter chat overlay shows loading dots in this state.
  final bool isPendingLoad;

  /// NPC one-liner in the outcome overlay (PvC battle-over [taunt]).
  final String? npcEndingLine;

  /// The opponent player's userId — required for PvP action calls.
  final String? pvpOpponentId;

  /// NPC `profile_slug` for PvE / non-combat — hides that pin on the map.
  final String? pveProfileSlug;

  /// The API challenge document ID — passed to the /challenge/pvp/action endpoint.
  final String? pvpChallengeId;

  /// The active game session ID for this PvP match.
  /// Set by [showPvpResult] so the outcome screen can reference the session
  /// (e.g. for deep-linking to match history or server calls).
  final String? pvpSessionId;

  /// Current user's API userId — cached at beginEncounter time for PvP action calls.
  final String? pvpCurrentUserId;

  /// Set when a server action call fails — the UI shows this as a toast
  /// and restores [moveInputToRestore] into the text input field.
  final String? moveSubmitError;

  /// The player's typed text from the failed move, restored to the input
  /// field after [moveSubmitError] is shown so they can retry.
  final String? moveInputToRestore;

  /// Incremented when a failed move rolls back to [pickingMove] so the NPC
  /// [PixelBubble] remounts and TTS can replay the prompt (fresh State).
  /// Also keeps VAS move STT from arming while TTS is still speaking.
  final int pickMoveVoiceEpoch;

  /// Current turn cue for the move input placeholder (server or Sam fallback).
  final String? currentMovePrompt;

  EncounterState({
    this.status = EncounterStatus.idle,
    this.data,
    this.encounterId,
    this.currentRoundIndex = -1,
    this.chosenActionTypes = const [],
    this.combatStep = EncounterCombatStep.pickingMove,
    this.showOutcomeOverlay = false,
    this.lastPlayerMove,
    this.lastNarrative,
    this.pvcNarrativeForReveal,
    this.pvcNarrativeTaunt,
    this.chatPhase,
    this.playerDisplayName,
    this.hasLiveSession = false,
    this.isPvp = false,
    this.isNonCombatPve = false,
    this.nonCombatOptions,
    this.nonCombatIsMessage = false,
    this.nonCombatIsCorrect,
    this.nonCombatCorrectOption,
    this.pvpQuiz,
    this.pvpDraw = false,
    this.pvpClockExpired = false,
    this.pvpQuizSetupFailed = false,
    this.answerFeedback,
    this.pendingEncounterNotificationId,
    this.pvpOpponentId,
    this.pveProfileSlug,
    this.pvpChallengeId,
    this.pvpSessionId,
    this.pvpCurrentUserId,
    this.isPendingLoad = false,
    this.npcEndingLine,
    this.pvpContextNarrative,
    this.moveSubmitError,
    this.moveInputToRestore,
    this.pickMoveVoiceEpoch = 0,
    this.currentMovePrompt,
  });

  EncounterState copyWith({
    EncounterStatus? status,
    EncounterPayload? data,
    String? encounterId,
    int? currentRoundIndex,
    List<String>? chosenActionTypes,
    EncounterCombatStep? combatStep,
    bool? showOutcomeOverlay,
    String? lastPlayerMove,
    String? lastNarrative,
    bool clearLastNarrative = false,
    String? pvcNarrativeForReveal,
    bool clearPvcNarrativeForReveal = false,
    String? pvcNarrativeTaunt,
    bool clearPvcNarrativeTaunt = false,
    EncounterChatPhase? chatPhase,
    bool clearChatPhase = false,
    String? playerDisplayName,
    bool? hasLiveSession,
    bool? isPvp,
    bool? isNonCombatPve,
    List<String>? nonCombatOptions,
    bool? nonCombatIsMessage,
    bool? nonCombatIsCorrect,
    String? nonCombatCorrectOption,
    PvpQuizState? pvpQuiz,
    bool? pvpDraw,
    bool? pvpClockExpired,
    bool? pvpQuizSetupFailed,
    bool clearPvpQuiz = false,
    QuizAnswerFeedback? answerFeedback,
    bool clearQuizAnswerFeedback = false,
    String? pendingEncounterNotificationId,
    bool clearPendingEncounterNotificationId = false,
    String? pvpOpponentId,
    String? pveProfileSlug,
    String? pvpChallengeId,
    String? pvpSessionId,
    bool clearPvpSessionId = false,
    String? pvpCurrentUserId,
    bool? isPendingLoad,
    String? npcEndingLine,
    bool clearNpcEndingLine = false,
    String? pvpContextNarrative,
    bool clearPvpContextNarrative = false,
    String? moveSubmitError,
    bool clearMoveSubmitError = false,
    String? moveInputToRestore,
    bool clearMoveInputToRestore = false,
    int? pickMoveVoiceEpoch,
    String? currentMovePrompt,
    bool clearCurrentMovePrompt = false,
  }) {
    return EncounterState(
      status: status ?? this.status,
      data: data ?? this.data,
      encounterId: encounterId ?? this.encounterId,
      currentRoundIndex: currentRoundIndex ?? this.currentRoundIndex,
      chosenActionTypes: chosenActionTypes ?? this.chosenActionTypes,
      combatStep: combatStep ?? this.combatStep,
      showOutcomeOverlay: showOutcomeOverlay ?? this.showOutcomeOverlay,
      lastPlayerMove: lastPlayerMove ?? this.lastPlayerMove,
      lastNarrative: clearLastNarrative
          ? null
          : (lastNarrative ?? this.lastNarrative),
      pvcNarrativeForReveal: clearPvcNarrativeForReveal
          ? null
          : (pvcNarrativeForReveal ?? this.pvcNarrativeForReveal),
      pvcNarrativeTaunt: clearPvcNarrativeTaunt
          ? null
          : (pvcNarrativeTaunt ?? this.pvcNarrativeTaunt),
      chatPhase: clearChatPhase ? null : (chatPhase ?? this.chatPhase),
      playerDisplayName: playerDisplayName ?? this.playerDisplayName,
      hasLiveSession: hasLiveSession ?? this.hasLiveSession,
      isPvp: isPvp ?? this.isPvp,
      isNonCombatPve: isNonCombatPve ?? this.isNonCombatPve,
      nonCombatOptions: nonCombatOptions ?? this.nonCombatOptions,
      nonCombatIsMessage: nonCombatIsMessage ?? this.nonCombatIsMessage,
      nonCombatIsCorrect: nonCombatIsCorrect ?? this.nonCombatIsCorrect,
      nonCombatCorrectOption:
          nonCombatCorrectOption ?? this.nonCombatCorrectOption,
      pvpQuiz: clearPvpQuiz ? null : (pvpQuiz ?? this.pvpQuiz),
      pvpDraw: pvpDraw ?? this.pvpDraw,
      pvpClockExpired: pvpClockExpired ?? this.pvpClockExpired,
      pvpQuizSetupFailed: pvpQuizSetupFailed ?? this.pvpQuizSetupFailed,
      answerFeedback: clearQuizAnswerFeedback
          ? null
          : (answerFeedback ?? this.answerFeedback),
      pendingEncounterNotificationId: clearPendingEncounterNotificationId
          ? null
          : (pendingEncounterNotificationId ??
                this.pendingEncounterNotificationId),
      pvpOpponentId: pvpOpponentId ?? this.pvpOpponentId,
      pveProfileSlug: pveProfileSlug ?? this.pveProfileSlug,
      pvpChallengeId: pvpChallengeId ?? this.pvpChallengeId,
      pvpSessionId: clearPvpSessionId
          ? null
          : (pvpSessionId ?? this.pvpSessionId),
      pvpCurrentUserId: pvpCurrentUserId ?? this.pvpCurrentUserId,
      isPendingLoad: isPendingLoad ?? this.isPendingLoad,
      npcEndingLine: clearNpcEndingLine
          ? null
          : (npcEndingLine ?? this.npcEndingLine),
      pvpContextNarrative: clearPvpContextNarrative
          ? null
          : (pvpContextNarrative ?? this.pvpContextNarrative),
      moveSubmitError: clearMoveSubmitError
          ? null
          : (moveSubmitError ?? this.moveSubmitError),
      moveInputToRestore: clearMoveInputToRestore
          ? null
          : (moveInputToRestore ?? this.moveInputToRestore),
      pickMoveVoiceEpoch: pickMoveVoiceEpoch ?? this.pickMoveVoiceEpoch,
      currentMovePrompt: clearCurrentMovePrompt
          ? null
          : (currentMovePrompt ?? this.currentMovePrompt),
    );
  }
}

class EncounterController extends Notifier<EncounterState>
    with
        _EncounterStateMixin,
        _EncounterBeginMixin,
        _EncounterPvpQuizMixin,
        _EncounterChatMixin,
        _EncounterCombatMixin,
        _EncounterOutcomeMixin {
  Timer? _combatStepTimer;

  /// Completes once the outcome image is on Halo (or failed / not needed).
  Future<void> get outcomeGlassesSettled =>
      _outcomeGlassesSend ?? Future<void>.value();

  void notePveProfileSlug(String slug) {
    final trimmed = slug.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state = state.copyWith(pveProfileSlug: trimmed);
  }

  /// Stores the backend turn cue for the move placeholder (never parsed from bubble).
  void noteCurrentMovePrompt(String? prompt) {
    final trimmed = prompt?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      state = state.copyWith(clearCurrentMovePrompt: true);
      return;
    }
    state = state.copyWith(currentMovePrompt: trimmed);
  }

  /// Hides this user on the map for the duration of the active PvP match.
  void notePvpOpponentId(String opponentId) {
    final trimmed = opponentId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state = state.copyWith(pvpOpponentId: trimmed);
  }

  /// Inbox / FCM decline without local gimmick fallback.
  void showPvcDeclineFromPayload({required String declineText}) {
    if (state.chatPhase == EncounterChatPhase.declined) {
      return;
    }
    if (state.isPendingLoad &&
        state.status == EncounterStatus.introPrompt &&
        _userDeclineApiSent) {
      return;
    }

    beginPendingEncounter();
    state = state.copyWith(
      chatPhase: EncounterChatPhase.declined,
      isPendingLoad: false,
      lastNarrative: declineText,
    );
    unawaited(() async {
      await Future<void>.delayed(InteractionConstants.combatStepBriefHold);
      if (ref.mounted && state.chatPhase == EncounterChatPhase.declined) {
        declineEncounter();
      }
    }());
  }

  /// PvP / inbox `carryover_text` → XP stat card summary after [exitEncounter].
  @override
  void _stagePvpPostFightSynopsis(String? carryoverText) {
    final synopsis = carryoverText?.trim();
    if (synopsis != null && synopsis.isNotEmpty) {
      _pendingPostFightSynopsis = synopsis;
    }
  }

  /// Challenge ids whose result this app already marked seen (one POST each).
  final Set<String> _pvpResultSeenMarked = {};

  /// This player already opened the result of [challengeId] in this session.
  bool isPvpResultSeenMarked(String? challengeId) {
    final id = challengeId?.trim();
    return id != null && id.isNotEmpty && _pvpResultSeenMarked.contains(id);
  }

  /// Fire-and-forget `POST …/challenge/{id}/seen/` once the result is shown,
  /// so the `result_unseen` badge clears for this player only.
  @override
  void _markPvpResultSeen(String? challengeId) {
    final id = challengeId?.trim();
    if (id == null || id.isEmpty || !_pvpResultSeenMarked.add(id)) {
      return;
    }
    unawaited(() async {
      try {
        await ref.read(gameRepositoryProvider).markPvpChallengeSeen(id);
        _log.info('PvP result marked seen: challenge=$id');
      } catch (e) {
        _pvpResultSeenMarked.remove(id);
        _log.warning('PvP result seen POST failed: challenge=$id error=$e');
      }
    }());
  }

  /// PvP battle-over: [carryover_text] → Growth HUD only. No line under the
  /// badge (the server `taunt` used to go there); only a timeout draws one,
  /// from [showPvpResult].
  @override
  void _stagePvpBattleOverFromResult(Map<String, dynamic> result) {
    _markPvpResultSeen(state.pvpChallengeId);
    _stagePvpPostFightSynopsis(result['carryoverText'] as String?);
  }

  @override
  EncounterState build() {
    ref.onDispose(() {
      _outcomeOverlayTimer?.cancel();
      _outcomeOverlayTimer = null;
      _combatStepTimer?.cancel();
      _combatStepTimer = null;
      _chatPhaseTimer?.cancel();
      _chatPhaseTimer = null;
      _fcmTimeoutExitTimer?.cancel();
      _fcmTimeoutExitTimer = null;
      // PvP quiz poll, answer clock and missing-quiz retries.
      _cancelPvpClockTimers();
    });
    listenSelf(_logBubbleChanges);
    return EncounterState();
  }

  /// One `[BUBBLE]` line per bubble text that actually changed (never per
  /// rebuild), clipped, so a log shows what the player was reading.
  void _logBubbleChanges(EncounterState? prev, EncounterState next) {
    void logIfChanged(String field, String? before, String? after) {
      final text = after?.trim() ?? '';
      if (text.isEmpty || text == (before?.trim() ?? '')) {
        return;
      }
      final clipped = text.length > 120 ? '${text.substring(0, 120)}…' : text;
      _log.info(
        '[BUBBLE] $field step=${next.combatStep.name} '
        'len=${text.length} "${clipped.replaceAll('\n', ' ')}"',
      );
    }

    logIfChanged(
      'opener',
      prev?.data?.opponent.openerDialogue,
      next.data?.opponent.openerDialogue,
    );
    logIfChanged('prompt', prev?.currentMovePrompt, next.currentMovePrompt);
    logIfChanged('taunt', prev?.pvcNarrativeTaunt, next.pvcNarrativeTaunt);
    logIfChanged(
      'reveal',
      prev?.pvcNarrativeForReveal,
      next.pvcNarrativeForReveal,
    );
    if (next.nonCombatIsCorrect != prev?.nonCombatIsCorrect &&
        next.nonCombatIsCorrect != null) {
      _log.info(
        '[BUBBLE] verdict correct=${next.nonCombatIsCorrect} '
        'option=${next.nonCombatCorrectOption ?? '-'}',
      );
    }
  }

  @override
  void _cancelCombatStepTimer() {
    _combatStepTimer?.cancel();
    _combatStepTimer = null;
  }

  /// Dismisses Genesis and the Challenge Wizard before any encounter starts.
  ///
  /// Guarantees only one interactive overlay is active at a time:
  ///   - Genesis: collapseOverlay() resets showingQuestionnaire → false
  ///   - Challenge Wizard: dismiss() resets isActive → false
  ///
  /// Called at the top of every beginXxx / showPvpResult method.
  @override
  void _dismissSiblings() {
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
    ref.read(challengeWizardProvider.notifier).dismiss();
    ref.read(growthHudOpenProvider.notifier).close();
  }

  /// Display name from `GET /api/users/me/` → [UserProfileDetail.name], else Player.
  @override
  Future<String> _resolveDisplayName() async {
    final fromInfo = ref.read(currentUserDisplayNameProvider);
    if (fromInfo != UserProfileDetail.defaultDisplayName) {
      return fromInfo;
    }
    try {
      await ref.read(userInfoProvider.notifier).ensureLoaded();
      final again = ref.read(currentUserDisplayNameProvider);
      if (again != UserProfileDetail.defaultDisplayName) {
        return again;
      }
      final profile =
          ref.read(profileProvider).value ??
          await ref.read(profileProvider.notifier).reload();
      return profile.resolvedDisplayName;
    } catch (_) {}
    return UserProfileDetail.defaultDisplayName;
  }

  @override
  void _startCombatStepTimer(Duration duration, void Function() callback) {
    _cancelCombatStepTimer();
    _combatStepTimer = Timer(duration, callback);
  }

  /// Immediately opens the encounter screen with loading dots, before server
  /// data arrives. Call this synchronously on challenge/notification tap.
  /// The encounter chat overlay shows animated dots while [isPendingLoad] is true.
  void beginPendingEncounter() {
    _dismissSiblings();
    _outcomeOverlayTimer?.cancel();
    _cancelCombatStepTimer();
    // Preserve staged invite id + PvE slug — wiping them here drops mark-read.
    final preservedInboxId = state.pendingEncounterNotificationId;
    final preservedSlug = state.pveProfileSlug;
    state = EncounterState(
      status: EncounterStatus.introPrompt,
      chatPhase: EncounterChatPhase.challengePrompt,
      isPendingLoad: true,
      pendingEncounterNotificationId: preservedInboxId,
      pveProfileSlug: preservedSlug,
    );
  }

  /// Resets to idle — called when the server call fails after
  /// [beginPendingEncounter] was already invoked.
  @override
  void cancelPendingEncounter() {
    if (_fcmTimeoutExitScheduled) {
      return;
    }
    if (state.isPendingLoad) {
      _outcomeOverlayTimer?.cancel();
      _cancelCombatStepTimer();
      if (VasCapability.isSupported()) {
        ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
      }
      resetOverlayPromptInput(
        ref.container,
        reason: 'cancel_pending_encounter',
      );
      ref.read(voiceInteractionCoordinatorProvider.notifier).releaseAll();
      state = EncounterState();
    }
  }

  /// Binds an inbox row for deferred server ack on terminal paths (decline/complete).
  ///
  /// Hides the row from the home stack immediately via [localDismiss]; backend
  /// owns session read state — no PATCH on open/start.
  void stageInboxNotification(String? notificationId) {
    if (notificationId == null || notificationId.isEmpty) {
      return;
    }
    if (!isNumericInboxRowId(notificationId)) {
      return;
    }
    state = state.copyWith(pendingEncounterNotificationId: notificationId);
    ref
        .read(locallyDismissedNotificationsProvider.notifier)
        .localDismiss(notificationId);
  }

  /// Updates staged inbox id from game FCM (`in_app_notification_id` on action/round).
  ///
  /// When FCM omits a replacement id, clears staging so the prior row stays
  /// local-dismissed only (no server PATCH).
  ///
  /// In-session PvE progress ids are not re-staged (the overlay owns the match).
  @override
  void stageInboxFromFcmFlat(Map<String, dynamic> flat) {
    final prior = state.pendingEncounterNotificationId;
    final normalized = flattenGameFcmData(flat);
    final id = inboxNotificationIdFromPayload(normalized);
    final type = normalized['type'] as String? ?? flat['type'] as String?;
    final isProgress = isPveSessionProgressInboxType(type);

    if (id == null || id.isEmpty) {
      if (prior != null && prior.isNotEmpty) {
        _log.fine(
          'Clearing pending in_app_notification_id=$prior — FCM had no replacement',
        );
        state = state.copyWith(clearPendingEncounterNotificationId: true);
      }
      return;
    }

    if (prior != null && prior.isNotEmpty && prior != id) {
      state = state.copyWith(clearPendingEncounterNotificationId: true);
    }

    if (isProgress) {
      if (prior != null && prior.isNotEmpty) {
        state = state.copyWith(clearPendingEncounterNotificationId: true);
      }
      return;
    }

    if (id == prior) {
      return;
    }
    _log.info('Staged in_app_notification_id=$id from game FCM');
    stageInboxNotification(id);
  }

  @override
  int? _parsedInboxIdForGamePost({Map<String, dynamic>? fcmFlat}) {
    return GameRepository.parseInAppNotificationId(
      effectiveInboxRowIdForGamePost(
        fcmFlat: fcmFlat,
        stagedRowId: state.pendingEncounterNotificationId,
      ),
    );
  }

  /// True while the overlay shows the FCM-timeout bubble before [completeFcmTimeoutDismiss].
  bool get isAwaitingFcmTimeoutDismiss => _fcmTimeoutExitScheduled;

  /// Friendly one-shot when async game FCM does not arrive in time — no error UI.
  ///
  /// Shows [lastNarrative] in a scenario-style bubble; the overlay calls
  /// [completeFcmTimeoutDismiss] after typewriter (+ TTS when VAS) finishes.
  @override
  void dismissEncounterAfterFcmTimeout() {
    if (_fcmTimeoutExitScheduled) {
      return;
    }
    _fcmTimeoutExitScheduled = true;

    _fcmTimeoutExitTimer?.cancel();
    _fcmTimeoutExitTimer = null;
    ref.read(gameAsyncCoordinatorProvider.notifier).cancelAll();
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;

    final message = _gameFcmTimeoutMessage();
    _log.info(
      'Game FCM timeout — presenting friendly exit in bubble: $message',
    );

    if (state.status == EncounterStatus.introPrompt || state.isPendingLoad) {
      state = EncounterState(
        status: EncounterStatus.introPrompt,
        data: state.data,
        chatPhase: EncounterChatPhase.declined,
        isPendingLoad: false,
        lastNarrative: message,
      );
    } else if (state.status == EncounterStatus.combat) {
      state = state.copyWith(
        isPendingLoad: false,
        combatStep: EncounterCombatStep.pickingMove,
        clearMoveSubmitError: true,
        lastNarrative: message,
      );
    } else {
      state = state.copyWith(isPendingLoad: false, lastNarrative: message);
    }
  }

  /// Called by [UniversalInteractionOverlay] after the timeout bubble is read aloud.
  void completeFcmTimeoutDismiss() {
    if (!_fcmTimeoutExitScheduled) {
      return;
    }
    _fcmTimeoutExitScheduled = false;
    _fcmTimeoutExitTimer?.cancel();
    _fcmTimeoutExitTimer = null;
    _log.info('Game FCM timeout presentation complete — exiting encounter');
    if (ref.mounted) {
      exitEncounter();
    }
  }

  @override
  bool handleGameFcmTimeout(Object error) {
    if (!isGameFcmWaitTimeout(error)) {
      return false;
    }
    dismissEncounterAfterFcmTimeout();
    return true;
  }

  String _gameFcmTimeoutMessage() {
    final rawName = state.data?.opponent.name;
    final who = rawName != null && rawName.trim().isNotEmpty
        ? rawName.trim()
        : 'They';
    return InteractionConstants.gameFcmTimeoutMessage.replaceFirst('%1', who);
  }
}

final encounterControllerProvider =
    NotifierProvider<EncounterController, EncounterState>(() {
      return EncounterController();
    });
