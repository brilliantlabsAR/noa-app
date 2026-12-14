part of 'package:noa/features/game/providers/encounter_controller.dart';

/// PvP quiz polling, answer clock, answer submit and the PvP result.
mixin _EncounterPvpQuizMixin on Notifier<EncounterState>, _EncounterStateMixin {
  /// Not this player's turn: wait bubble (optional lead text first), no
  /// composer, then exit via [advanceAfterPvpToBeContinued] like a submitted
  /// initiator move.
  // ---------------------------------------------------------------------------
  // PvP quiz. The server makes a match a quiz at accept, and no turn push says
  // so — every PvP turn reads the match once; a free-text match is untouched.
  // ---------------------------------------------------------------------------

  ({String challengeId, PvpQuizState quiz})? _pendingPvpQuiz;

  bool _pvpQuizAnswerInFlight = false;

  // The 30 s answer window (PvpAnswerClock). Two moments matter on the
  // phone: zero (the viewer's own buttons go dead) and ~4 s later, when the
  // server has settled the match and the result push may not have landed —
  // one GET then shows the result. A few reads at most, in case the server
  // is slower than its 5 s sweep.
  Timer? _pvpClockExpireTimer;

  Timer? _pvpClockSettleTimer;

  /// On a question with no clock running, the push that starts the clock
  /// (the other player finished) may never land: re-read the match every
  /// [_pvpQuizPollEvery] so the card appears within seconds anyway.
  Timer? _pvpQuizPollTimer;

  static const Duration _pvpQuizPollEvery = Duration(seconds: 10);

  DateTime? _pvpClockSettleDeadline;

  int _pvpClockSettleReads = 0;

  static const Duration _pvpClockSettleGrace = Duration(seconds: 4);

  static const int _pvpClockSettleMaxReads = 3;

  @override
  void _cancelPvpClockTimers() {
    _pvpClockExpireTimer?.cancel();
    _pvpClockExpireTimer = null;
    _pvpClockSettleTimer?.cancel();
    _pvpClockSettleTimer = null;
    _pvpQuizPollTimer?.cancel();
    _pvpQuizPollTimer = null;
    _cancelMissingQuizReads();
  }

  /// Polls while the viewer is on a question and no clock is known. Applies
  /// a read only when something changed (clock started, round moved on,
  /// match decided) so the question never re-types on a quiet poll.
  void _armPvpQuizPoll(String challengeId) {
    if (_pvpQuizPollTimer != null) {
      return;
    }
    _pvpQuizPollTimer = Timer.periodic(_pvpQuizPollEvery, (timer) {
      final quiz = state.pvpQuiz;
      if (!state.isPvp ||
          state.pvpChallengeId != challengeId ||
          quiz == null ||
          !quiz.hasQuestion ||
          quiz.clock != null) {
        timer.cancel();
        _pvpQuizPollTimer = null;
        return;
      }
      if (_pvpQuizAnswerInFlight || state.isPendingLoad) {
        return;
      }
      unawaited(() async {
        final fresh = await _fetchPvpQuiz(challengeId);
        if (fresh == null ||
            !state.isPvp ||
            state.pvpChallengeId != challengeId ||
            _pvpQuizAnswerInFlight) {
          return;
        }
        final current = state.pvpQuiz;
        final changed =
            fresh.outcome != null ||
            fresh.clock != null ||
            fresh.currentRound != current?.currentRound ||
            !fresh.hasQuestion;
        if (!changed) {
          return;
        }
        _log.info('[PVP_QUIZ] poll saw a change for $challengeId');
        _showPvpQuiz(fresh);
      }());
    });
  }

  void _armPvpClockTimers(PvpQuizState quiz) {
    _cancelPvpClockTimers();
    final clock = quiz.clock;
    final challengeId = state.pvpChallengeId;
    if (clock == null || challengeId == null) {
      _pvpClockSettleDeadline = null;
      _pvpClockSettleReads = 0;
      return;
    }
    if (_pvpClockSettleDeadline != clock.deadline) {
      _pvpClockSettleDeadline = clock.deadline;
      _pvpClockSettleReads = 0;
    }
    final left = clock.remaining();
    if (left > Duration.zero) {
      _pvpClockExpireTimer = Timer(left, () => onPvpClockExpired());
    }
    if (_pvpClockSettleReads >= _pvpClockSettleMaxReads) {
      _log.info('[PVP_QUIZ] clock settle reads exhausted for $challengeId');
      return;
    }
    final settleIn = left + _pvpClockSettleGrace;
    final wait = settleIn < _pvpClockSettleGrace
        ? _pvpClockSettleGrace
        : settleIn;
    _pvpClockSettleTimer = Timer(wait, () {
      _pvpClockSettleTimer = null;
      if (!state.isPvp ||
          state.pvpChallengeId != challengeId ||
          state.pvpQuiz?.outcome != null) {
        return;
      }
      _pvpClockSettleReads++;
      _log.info(
        '[PVP_QUIZ] clock ran out, no result yet — read '
        '$_pvpClockSettleReads/$_pvpClockSettleMaxReads',
      );
      unawaited(checkPvpQuiz(challengeId));
    });
  }

  /// The viewer's answer clock hit zero (controller timer or the clock
  /// view): no more answers; the result follows.
  void onPvpClockExpired() {
    final clock = state.pvpQuiz?.clock;
    if (!state.isPvp ||
        clock == null ||
        !clock.isFor(state.pvpCurrentUserId) ||
        state.pvpClockExpired) {
      return;
    }
    _log.info('[PVP_QUIZ] answer clock expired for the viewer');
    state = state.copyWith(pvpClockExpired: true);
  }

  /// Reads the match; a quiz match swaps the typed move for answer options.
  @override
  Future<void> checkPvpQuiz(String? challengeId) async {
    if (challengeId == null || challengeId.isEmpty) {
      return;
    }
    final read = await _readPvpQuiz(challengeId);
    if (!state.isPvp || state.pvpChallengeId != challengeId) {
      return;
    }
    final quiz = read.quiz;
    if (quiz == null) {
      if (read.ok && state.pvpQuiz == null) {
        // The challenge exists but carries no quiz block yet: the questions
        // are generated at accept, so a read that beats them sees a bare
        // match. Re-read for a bounded while, then declare the match broken
        // (a quiz invite without questions used to drop into "Type your
        // reply" silently, 10-11).
        _scheduleMissingQuizRead(challengeId);
      }
      return;
    }
    _cancelMissingQuizReads();
    _log.info(
      '[PVP_QUIZ] quiz match $challengeId round=${quiz.currentRound} '
      'decided=${quiz.outcome != null}',
    );
    _pendingPvpQuiz = (challengeId: challengeId, quiz: quiz);
    _applyPendingPvpQuiz();
  }

  Timer? _missingQuizTimer;

  int _missingQuizReads = 0;

  static const int _missingQuizMaxReads = 4;

  static const Duration _missingQuizRetryEvery = Duration(seconds: 3);

  void _scheduleMissingQuizRead(String challengeId) {
    if (_missingQuizTimer != null) {
      return;
    }
    if (_missingQuizReads >= _missingQuizMaxReads) {
      // PvP is always a quiz: a match that never gets its questions is
      // broken, not a different game. Say so; never show a move input.
      _log.warning(
        '[PVP_QUIZ] no quiz block for challenge=$challengeId '
        'session=${state.pvpSessionId ?? state.encounterId} after '
        '$_missingQuizReads reads — match could not be set up',
      );
      _cancelCombatStepTimer();
      state = state.copyWith(pvpQuizSetupFailed: true, isPendingLoad: false);
      return;
    }
    _missingQuizReads++;
    _log.info(
      '[PVP_QUIZ] no quiz block for $challengeId yet — read '
      '$_missingQuizReads/$_missingQuizMaxReads in '
      '${_missingQuizRetryEvery.inSeconds} s',
    );
    _missingQuizTimer = Timer(_missingQuizRetryEvery, () {
      _missingQuizTimer = null;
      if (!state.isPvp ||
          state.pvpChallengeId != challengeId ||
          state.pvpQuiz != null) {
        return;
      }
      unawaited(checkPvpQuiz(challengeId));
    });
  }

  void _cancelMissingQuizReads() {
    _missingQuizTimer?.cancel();
    _missingQuizTimer = null;
    _missingQuizReads = 0;
  }

  Future<PvpQuizState?> _fetchPvpQuiz(String challengeId) async =>
      (await _readPvpQuiz(challengeId)).quiz;

  /// One challenge read: `ok` is false when the request itself failed;
  /// `quiz` is null when the match carries no quiz block (free-text match,
  /// or questions not written yet).
  Future<({bool ok, PvpQuizState? quiz})> _readPvpQuiz(
    String challengeId,
  ) async {
    try {
      final data = await ref
          .read(gameGatewayServiceProvider)
          .getPvpChallengeById(challengeId: challengeId);
      final quiz = PvpQuizState.fromChallengeState(data);
      if (quiz == null) {
        _log.info(
          '[PVP_QUIZ] GET $challengeId has no quiz block '
          '(format=${data['format']} keys=${data.keys.join(',')})',
        );
      }
      return (ok: true, quiz: quiz);
    } catch (e) {
      _log.warning('[PVP_QUIZ] GET $challengeId failed: $e');
      return (ok: false, quiz: null);
    }
  }

  /// A quiz read during the intro waits until combat is on screen.
  @override
  bool _applyPendingPvpQuiz() {
    final pending = _pendingPvpQuiz;
    if (pending == null) {
      return false;
    }
    if (!state.isPvp || state.pvpChallengeId != pending.challengeId) {
      _pendingPvpQuiz = null;
      return false;
    }
    if (state.status != EncounterStatus.combat) {
      return false;
    }
    _pendingPvpQuiz = null;
    _showPvpQuiz(pending.quiz);
    return true;
  }

  void _showPvpQuiz(PvpQuizState quiz) {
    _cancelCombatStepTimer();
    final outcome = quiz.outcome;
    final clock = quiz.clock;
    final viewerExpired =
        clock != null &&
        clock.isFor(state.pvpCurrentUserId) &&
        clock.isExpired();
    if (outcome != null) {
      _cancelPvpClockTimers();
      final challengeId = state.pvpChallengeId;
      state = state.copyWith(
        pvpQuiz: quiz,
        isPendingLoad: false,
        clearQuizAnswerFeedback: true,
      );
      if (challengeId != null) {
        unawaited(
          showPvpResult(
            challengeId: challengeId,
            isVictory: outcome.youWon && !outcome.draw,
            isDraw: outcome.draw,
            sessionId: state.pvpSessionId ?? state.encounterId,
            timedOut: outcome.timedOut,
          ),
        );
      }
      return;
    }
    if (!quiz.hasQuestion) {
      // Answered everything; the other player still owes theirs (and may be
      // on the clock — the waiting card shows it).
      state = state.copyWith(
        pvpQuiz: quiz,
        isPendingLoad: false,
        pvpClockExpired: false,
        clearQuizAnswerFeedback: true,
      );
      _showPvpWaitingForTurn();
      _armPvpClockTimers(quiz);
      return;
    }
    final prompt = quiz.prompt ?? '';
    _armPvpClockTimers(quiz);
    if (quiz.clock == null) {
      _armPvpQuizPoll(state.pvpChallengeId ?? '');
    }
    state = state.copyWith(
      pvpQuiz: quiz,
      isPendingLoad: false,
      pvpClockExpired: viewerExpired,
      clearQuizAnswerFeedback: true,
      combatStep: EncounterCombatStep.pickingMove,
      // New round index + epoch: the options wait for this question's bubble.
      currentRoundIndex: quiz.currentRound! - 1,
      pickMoveVoiceEpoch: state.pickMoveVoiceEpoch + 1,
      lastNarrative: prompt,
      lastPlayerMove: '',
      clearPvcNarrativeTaunt: true,
      clearPvcNarrativeForReveal: true,
    );
  }

  @override
  Future<void> _submitPvpQuizAnswer(int index) async {
    final quiz = state.pvpQuiz;
    final round = quiz?.currentRound;
    final challengeId = state.pvpChallengeId;
    final sessionId = state.pvpSessionId ?? state.encounterId;
    if (quiz == null ||
        round == null ||
        challengeId == null ||
        sessionId == null ||
        _pvpQuizAnswerInFlight ||
        state.isPendingLoad ||
        state.pvpClockExpired) {
      return;
    }
    // This round already has a pick on screen (verdict hold): one answer per
    // round, whatever the buttons' enabled state at the time of the tap.
    if (state.answerFeedback?.roundNumber == round) {
      return;
    }
    _pvpQuizAnswerInFlight = true;
    final feedback = QuizAnswerFeedback(
      roundNumber: round,
      selectedIndex: index,
    );
    state = state.copyWith(answerFeedback: feedback);
    PvpQuizState? next;
    var refused = false;
    try {
      final data = await ref
          .read(gameGatewayServiceProvider)
          .submitPvpQuizAnswer(
            challengeId: challengeId,
            sessionId: sessionId,
            roundNumber: round,
            optionIndex: index,
            // One id per round: a resend is the same answer.
            clientMoveId: '${state.pvpCurrentUserId ?? ''}-$sessionId-$round',
          );
      next = PvpQuizState.fromJson(data);
    } catch (e) {
      // Refused (already answered, match over, …) or dropped: the server's
      // copy of the match is the answer either way.
      _log.warning('[PVP_QUIZ] answer round $round failed: $e — re-reading');
      showGameQuotaErrorIfNeeded(e, ref);
      refused = _isPvpAnswerRefusal(e);
    }
    next ??= await _fetchPvpQuiz(challengeId);
    _pvpQuizAnswerInFlight = false;
    if (!state.isPvp || state.pvpChallengeId != challengeId) {
      return;
    }
    if (next == null) {
      // Could not reach the server at all: put the options back.
      state = state.copyWith(clearQuizAnswerFeedback: true);
      return;
    }
    if (refused &&
        next.hasQuestion &&
        next.currentRound == round &&
        !(next.clock?.isFor(state.pvpCurrentUserId) ?? false)) {
      // The server would not take the answer and still shows the same
      // question: the window closed and the sweep has not settled the match
      // yet. Show "Time's up" now (the dead tap used to put the options
      // back) and read the result the same way the clock does.
      _log.info('[PVP_QUIZ] answer round $round refused — time is up');
      final me = state.pvpCurrentUserId ?? '';
      _showPvpQuiz(next.withClock(PvpAnswerClock.expiredFor(me)));
      return;
    }
    _log.info(
      '[PVP_QUIZ] answered round $round → next=${next.currentRound} '
      'decided=${next.outcome != null}',
    );
    final judged = next.answerFor(round);
    var correctIndex = judged?.correctIndex;
    // A server without `correct_index` still says right / wrong: colour the
    // pick (green, or red with nothing revealed) rather than skip the verdict.
    final correct = judged?.correct;
    if (correctIndex == null && correct != null) {
      correctIndex = correct ? index : -1;
    }
    if (correctIndex == null || state.answerFeedback != feedback) {
      _showPvpQuiz(next);
      return;
    }
    final revealed = QuizAnswerFeedback(
      roundNumber: round,
      selectedIndex: index,
      correctIndex: correctIndex,
    );
    state = state.copyWith(answerFeedback: revealed);
    await Future<void>.delayed(_answerFeedbackHold);
    // A result push, the clock, or a newer read may have moved on meanwhile.
    if (!ref.mounted || state.answerFeedback != revealed) {
      return;
    }
    _showPvpQuiz(next);
  }

  /// The server read the answer and said no (window closed, already
  /// answered, match over): a 4xx that is not auth, quota or rate limiting.
  /// Transport failures are not refusals.
  static bool _isPvpAnswerRefusal(Object error) {
    if (error is! ApiException) {
      return false;
    }
    final status = error.statusCode;
    if (status == null) {
      return false;
    }
    return status >= 400 &&
        status < 500 &&
        status != 401 &&
        status != 402 &&
        status != 408 &&
        status != 429;
  }

  @override
  void _showPvpWaitingForTurn({String? awaitingName, String? leadText}) {
    _notePvpRelation(PvpRelationState.waiting, awaitingName: awaitingName);
    _cancelCombatStepTimer();
    _pendingBattleOver = false;
    final name = awaitingName?.trim().isNotEmpty == true
        ? awaitingName!.trim()
        : getOpponentName();
    final bubble = pvpNarrativeAfterInitiatorSubmit(
      opponentName: name,
      carryoverText: leadText,
    );
    state = state.copyWith(
      combatStep: EncounterCombatStep.pvpToBeContinued,
      lastNarrative: bubble,
      lastPlayerMove: '',
      clearPvcNarrativeTaunt: true,
      clearPvcNarrativeForReveal: true,
      clearMoveSubmitError: true,
      clearMoveInputToRestore: true,
    );
  }

  Future<void> showPvpResult({
    required String challengeId,
    required bool isVictory,
    bool isDraw = false,
    String? sessionId,
    String? narrative,
    String? carryoverText,
    String? endingNarrative,
    String? opponentName,
    EncounterPayload? fallbackPayload,
    bool timedOut = false,
  }) async {
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();
    _pipelineActive = true;

    _dismissSiblings();

    final outcome = isVictory
        ? EncounterStatus.victory
        : EncounterStatus.defeat;

    // Prefer on-screen payload if already watching this challenge.
    final currentState = state;
    final existingPayload = currentState.pvpChallengeId == challengeId
        ? currentState.data
        : null;
    final resolvedPayload = existingPayload ?? fallbackPayload;

    _log.info(
      'showPvpResult: challenge=$challengeId isVictory=$isVictory '
      'existingPayload=${existingPayload != null}',
    );

    String? displayName;
    String? resolvedUserId;
    try {
      displayName = await _resolveDisplayName();
      resolvedUserId = ref.read(userIdProvider);
    } catch (_) {}

    // Collapse chat overlay so it never covers the cinematic / outcome screen.
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();

    // Stage the pre-determined outcome so _endCombat uses it without
    _pendingPvpOutcome = outcome;
    _pendingBattleOver = true;
    _clearPvpRelationForChallenge(challengeId);

    // PvP battle-over copy contract (matches PvC):
    //   narrative      → pre-badge white cinematic (narrativeReveal)
    //   carryover_text → Growth HUD summary only
    final resolvedCarryover = carryoverText ?? endingNarrative;
    _stagePvpPostFightSynopsis(resolvedCarryover);
    // No bubble under the WIN / LOSE / TIE badge: the badge, art and sound
    // already say it. The server's `taunt` on a quiz match is the invite
    // line ("X challenges you to a trivia battle!"), which used to show here.
    // The one exception is a match the answer clock ended: without a line
    // the loser never learns why. The server now words
    // that itself ("X ran out of time. You win the trivia battle"); ours is
    // only the fallback when it sent nothing, or the two stack.
    _pendingNpcEndingLine = null;
    final serverSaysWhy =
        narrative?.trim().isNotEmpty == true ||
        endingNarrative?.trim().isNotEmpty == true;
    if (timedOut && !isDraw && !serverSaysWhy) {
      final name = opponentName?.trim().isNotEmpty == true
          ? opponentName!.trim()
          : (resolvedPayload?.opponent.name ?? getOpponentName());
      _pendingNpcEndingLine =
          (isVictory
                  ? InteractionConstants.pvpResultTimeoutWin
                  : InteractionConstants.pvpResultTimeoutLoss)
              .replaceFirst('%1', name);
    }
    _pendingCarryoverText = null;

    // narrativeReveal → _endCombat → outcome badge.
    state = state.copyWith(
      status: EncounterStatus.combat,
      data: resolvedPayload,
      isPvp: true,
      showOutcomeOverlay: false,
      pvpChallengeId: challengeId,
      pvpSessionId: sessionId,
      clearPvpSessionId: sessionId == null,
      pvpCurrentUserId: resolvedUserId ?? state.pvpCurrentUserId,
      playerDisplayName: displayName ?? state.playerDisplayName,
      combatStep: EncounterCombatStep.narrativeReveal,
      clearPvcNarrativeTaunt: true,
      pvcNarrativeForReveal: narrative?.trim().isNotEmpty == true
          ? narrative
          : null,
      clearPvcNarrativeForReveal: narrative == null || narrative.trim().isEmpty,
      clearLastNarrative: true,
      clearNpcEndingLine: true,
      pvpDraw: isDraw,
    );

    final hasReveal = narrative?.trim().isNotEmpty ?? false;
    if (!hasReveal) {
      _startCombatStepTimer(
        InteractionConstants.combatStepBriefHold,
        advanceAfterNarrative,
      );
    }

    // TTS for [narrative] is driven by the combat HUD (same as PvC).

    ref.invalidate(profileProvider);
    ref.invalidate(friendsListProvider);
  }
}
