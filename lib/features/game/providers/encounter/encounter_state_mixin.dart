part of 'package:noa/features/game/providers/encounter_controller.dart';

/// Max automatic retries after a failed move submit (PvE / PvP / non-combat)
/// before we give up: 1 retry → at most 2 attempts, then show the error and
/// exit. Prevents the fail → auto-resubmit → fail loop.
const int _maxMoveSubmitRetries = 1;

/// How long the red / green verdict stays before the next question.
const Duration _answerFeedbackHold = Duration(seconds: 2);

/// Fields shared by [EncounterController] and its part mixins.
mixin _EncounterStateMixin on Notifier<EncounterState> {
  final _log = Logger('EncounterController');

  Timer? _outcomeOverlayTimer;

  Timer? _chatPhaseTimer;

  Timer? _fcmTimeoutExitTimer;

  bool _fcmTimeoutExitScheduled = false;

  /// Consecutive failed move submits in the current round. Reset to 0 whenever a
  /// submit succeeds (server result applied) or a fresh encounter/round starts.
  int _moveSubmitFailureCount = 0;

  /// Set to false when [exitEncounter] is called so [_pipelineGlassesIntro]
  /// bails out mid-stream and doesn't write to a cleared display.
  bool _pipelineActive = false;

  /// True while the async player → VS → opponent glasses chain is running.
  bool _glassesPipelineInFlight = false;

  /// Bumped by every portrait send and by the glasses clear. The portrait
  /// fetch can outlive the encounter (or a newer send), so a send whose
  /// generation is stale when its bytes arrive is dropped.
  int _glassesSendGen = 0;

  /// The win/lose image send started by [_sendOutcomeToGlasses]. The outcome
  /// sting waits on it: an image sent while the sting plays is skipped by the
  /// bus, and the outcome closes right after the sting, so it never showed.
  Future<void>? _outcomeGlassesSend;

  /// Guards duplicate [_runChatPhaseSequence] / pipeline starts from FCM races.
  bool _introChatSequenceStarted = false;

  /// In-flight opponent avatar fetches keyed by [EncounterOpponent.imageUrl].
  final Map<String, Future<Uint8List?>> _opponentImageBytesCache = {};

  /// True after the user-initiated decline API was sent ([declineEncounterChat]).
  bool _userDeclineApiSent = false;

  /// State captured when server round result arrives; consumed by
  /// [advanceAfterNarrative] once the HUD cinematic finishes typing.
  bool _pendingBattleOver = false;

  String? _pendingCarryoverText; // mid-fight: next-round white bubble text

  String?
  _pendingPostFightSynopsis; // battle-over: carryover_text → XP stat card

  String? _pendingNpcEndingLine; // battle-over taunt → outcome white bubble

  /// Pre-determined PvP push-notification outcome.
  /// Set by [showPvpResult] before the cinematic step chain starts;
  /// consumed by [_endCombat] so the correct victory/defeat status is used
  /// for the push path.
  EncounterStatus? _pendingPvpOutcome;

  /// After non-combat action API returns, narrativeReveal shows [npc_move]; then we exit to XP.
  bool _pendingNonCombatComplete = false;

  String? _pendingNonCombatPostFightSummary;

  // Implemented in this class or its other part mixins.
  void _stagePvpPostFightSynopsis(String? carryoverText);
  void _markPvpResultSeen(String? challengeId);
  void _stagePvpBattleOverFromResult(Map<String, dynamic> result);
  void _cancelCombatStepTimer();
  void _dismissSiblings();
  Future<String> _resolveDisplayName();
  void _startCombatStepTimer(Duration duration, void Function() callback);
  void cancelPendingEncounter();
  void stageInboxFromFcmFlat(Map<String, dynamic> flat);
  // ignore: unused_element_parameter
  int? _parsedInboxIdForGamePost({Map<String, dynamic>? fcmFlat});
  void dismissEncounterAfterFcmTimeout();
  bool handleGameFcmTimeout(Object error);
  void _endPvpMatchWithMessage(String? message);
  void _clearPvpRelationForChallenge(String challengeId);
  void _notePvpRelation(PvpRelationState relationState, {String? awaitingName});
  void _cancelPvpClockTimers();
  Future<void> checkPvpQuiz(String? challengeId);
  bool _applyPendingPvpQuiz();
  Future<void> _submitPvpQuizAnswer(int index);
  void _showPvpWaitingForTurn({String? awaitingName, String? leadText});
  void _cancelChatPhaseTimer();
  void _runChatPhaseSequence();
  String getOpponentName();
  void handleGameFcmError(GameFcmEvent event);
  void dismissEncounterOutOfRange(String message);
  void _completeNonCombatAndShowXp({String? summaryNarrative});
  void _refreshNpcPinsAfterEncounter();
  void advanceAfterNarrative();
  void _maybeAutoPickMove();
  void _endCombat();
  void exitEncounter();
  void _pipelineGlassesIntro();
  void _preloadOpponentPoses(EncounterOpponent opponent);
  void _sendEncounterToGlasses(EncounterPayload encounter, {String? text});
  Future<Uint8List?> _opponentImageBytes(String imageUrl);
  void _clearGlassesEncounter();
}
