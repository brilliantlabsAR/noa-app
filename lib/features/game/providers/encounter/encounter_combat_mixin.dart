part of 'package:noa/features/game/providers/encounter_controller.dart';

/// Combat moves, non-combat rounds and the advance steps after taunts and narratives.
mixin _EncounterCombatMixin on Notifier<EncounterState>, _EncounterStateMixin {
  @override
  String getOpponentName() => state.data?.opponent.name ?? 'Unknown';

  /// Single entry for typed combat moves (home bar + overlay). Returns true
  /// when [selectMove] advanced to [EncounterCombatStep.playerWindup].
  bool submitCombatMoveFromText(String playerText) {
    final trimmed = playerText.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (state.status != EncounterStatus.combat) {
      return false;
    }
    if (state.combatStep != EncounterCombatStep.pickingMove) {
      return false;
    }
    if (state.isPendingLoad) {
      return false;
    }
    selectMove(playerText: trimmed);
    return state.combatStep == EncounterCombatStep.playerWindup;
  }

  /// Tap on an answer option: a PvP quiz answer goes by index, a non-combat
  /// answer by its text.
  void submitAnswerOption(int index) {
    final options = state.answerOptions;
    if (index < 0 || index >= options.length) {
      return;
    }
    if (state.isPvp && state.pvpQuiz != null) {
      unawaited(_submitPvpQuizAnswer(index));
      return;
    }
    if (state.isNonCombatPve) {
      state = state.copyWith(
        answerFeedback: QuizAnswerFeedback(
          roundNumber: state.currentRoundIndex + 1,
          selectedIndex: index,
        ),
      );
    }
    submitCombatMoveFromText(options[index]);
  }

  /// Non-combat NPC answer (typed or tapped). PvP answers go through the
  /// quiz ([_submitPvpQuizAnswer]).
  void selectMove({String? playerText}) {
    if (state.status != EncounterStatus.combat) {
      _log.info('selectMove ignored: status=${state.status} (expected combat)');
      return;
    }
    if (state.combatStep != EncounterCombatStep.pickingMove) {
      _log.info(
        'selectMove ignored: combatStep=${state.combatStep} '
        '(expected pickingMove)',
      );
      return;
    }

    ref.read(overlayPromptInputProvider.notifier).reset();

    if (!state.isNonCombatPve) {
      _log.info('selectMove ignored: not a non-combat encounter');
      return;
    }
    final text = playerText?.trim() ?? '';
    if (text.isEmpty) {
      return;
    }
    unawaited(_submitNonCombatPveMove(text));
  }

  /// Server accepted the POST but pushed `type: error`.
  ///
  /// Mid-encounter: same friendly exit as an FCM wait timeout (do not keep the
  /// user stuck retrying a failed async job). Outside an encounter, cancel.
  @override
  void handleGameFcmError(GameFcmEvent event) {
    final message = event.userFacingMessage;
    _log.warning('Game FCM error: $message');
    _cancelCombatStepTimer();
    _pipelineActive = false;

    if (state.status == EncounterStatus.combat ||
        state.status == EncounterStatus.introPrompt ||
        state.isPendingLoad) {
      dismissEncounterAfterFcmTimeout();
      return;
    }

    cancelPendingEncounter();
  }

  /// Rolls the combat state back to [pickingMove] after a server action failure.
  ///
  /// - Removes the last entry from [chosenActionTypes] (the failed move).
  /// - Reverts [combatStep] to [pickingMove].
  /// - Sets [moveSubmitError] so the UI can show a toast.
  /// - Sets [moveInputToRestore] so the UI can repopulate the text field.
  /// - Optional [narrativeBubble] shown in the white narrative bubble.
  void _rollBackMoveToPickingMove({
    String? errorMessage,
    String? narrativeBubble,
  }) {
    _moveSubmitFailureCount++;
    _log.warning(
      'Rolling back move to pickingMove. error=$errorMessage '
      'attempt=$_moveSubmitFailureCount',
    );

    // Cap retries: after [_maxMoveSubmitRetries] failures stop re-arming the
    // move input (which otherwise auto-resubmits and fails again in a loop) —
    // show the error in the bubble, then exit the encounter.
    if (_moveSubmitFailureCount > _maxMoveSubmitRetries) {
      _failEncounterAfterRetries(errorMessage: narrativeBubble ?? errorMessage);
      return;
    }

    _cancelCombatStepTimer();
    _pendingBattleOver = false;
    state = state.copyWith(clearQuizAnswerFeedback: true);

    final types = [...state.chosenActionTypes];
    if (types.isNotEmpty) {
      types.removeLast();
    }

    final textToRestore = state.lastPlayerMove;

    final friendlyError = errorMessage?.contains('400') == true
        ? 'Server rejected the move. Please try again.'
        : errorMessage?.contains('500') == true
        ? 'Server error. Please try again in a moment.'
        : errorMessage ?? InteractionConstants.gameFcmServerErrorMessage;

    final bubble = narrativeBubble ?? friendlyError;

    state = state.copyWith(
      combatStep: EncounterCombatStep.pickingMove,
      chosenActionTypes: types,
      moveSubmitError: friendlyError,
      moveInputToRestore: textToRestore,
      pickMoveVoiceEpoch: state.pickMoveVoiceEpoch + 1,
      isPendingLoad: false,
      lastNarrative: bubble,
    );
  }

  /// Move submit failed more than [_maxMoveSubmitRetries] times — present the
  /// error in the narrative bubble once, then exit the encounter.
  ///
  /// Reuses the FCM-timeout dismiss flow ([_fcmTimeoutExitScheduled]): the
  /// overlay reads the bubble (typewriter + TTS when VAS) and then calls
  /// [completeFcmTimeoutDismiss] → [exitEncounter]. This avoids the
  /// fail → auto-resubmit → fail loop by never returning to [pickingMove].
  void _failEncounterAfterRetries({String? errorMessage}) {
    _moveSubmitFailureCount = 0;
    if (_fcmTimeoutExitScheduled) {
      return;
    }
    _fcmTimeoutExitScheduled = true;
    _fcmTimeoutExitTimer?.cancel();
    _fcmTimeoutExitTimer = null;
    _pendingBattleOver = false;
    ref.read(gameAsyncCoordinatorProvider.notifier).cancelAll();
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;

    final message = (errorMessage?.trim().isNotEmpty ?? false)
        ? errorMessage!.trim()
        : InteractionConstants.gameFcmServerErrorMessage;
    _log.warning('Move submit retries exhausted — exiting with: $message');

    if (state.status == EncounterStatus.combat) {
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

  /// Proximity loss mid-encounter — show NPC bubble then exit via timeout path.
  ///
  /// Uses [lastNarrative] + [_fcmTimeoutExitScheduled] so
  /// [UniversalInteractionOverlay] finishes typewriter / TTS then calls
  /// [completeFcmTimeoutDismiss] → [exitEncounter].
  @override
  void dismissEncounterOutOfRange(String message) {
    if (_fcmTimeoutExitScheduled) {
      return;
    }
    _fcmTimeoutExitScheduled = true;
    _fcmTimeoutExitTimer?.cancel();
    _fcmTimeoutExitTimer = null;
    _pendingBattleOver = false;
    ref.read(gameAsyncCoordinatorProvider.notifier).cancelAll();
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;

    final text = message.trim().isNotEmpty
        ? message.trim()
        : "You went out of the NPC's proximity.";
    _log.info('Encounter out of range — presenting exit bubble: $text');

    if (state.status == EncounterStatus.introPrompt || state.isPendingLoad) {
      state = EncounterState(
        status: EncounterStatus.introPrompt,
        data: state.data,
        chatPhase: EncounterChatPhase.declined,
        isPendingLoad: false,
        lastNarrative: text,
      );
    } else if (state.status == EncounterStatus.combat) {
      state = state.copyWith(
        isPendingLoad: false,
        combatStep: EncounterCombatStep.pickingMove,
        clearMoveSubmitError: true,
        lastNarrative: text,
      );
    } else {
      state = state.copyWith(isPendingLoad: false, lastNarrative: text);
    }
  }

  /// Clears the [moveSubmitError] and [moveInputToRestore] flags after the UI
  /// has consumed them (shown the toast + restored the text field).
  void clearMoveSubmitError() {
    state = state.copyWith(
      clearMoveSubmitError: true,
      clearMoveInputToRestore: true,
    );
  }

  Future<void> _submitNonCombatPveMove(String playerText) async {
    final sessionId = state.encounterId;
    if (sessionId == null) {
      return;
    }

    ref.read(overlayPromptInputProvider.notifier).reset();
    _cancelCombatStepTimer();

    state = state.copyWith(
      combatStep: EncounterCombatStep.playerWindup,
      lastPlayerMove: playerText,
      moveSubmitError: null,
      clearMoveSubmitError: true,
    );

    try {
      final coordinator = ref.read(gameAsyncCoordinatorProvider.notifier);
      final fcmFuture = coordinator.waitFor(
        expectedTypes: const {
          GameFcmTypes.nonCombatPveRoundResult,
          GameFcmTypes.encounterConflict,
          GameFcmTypes.error,
        },
        sessionId: sessionId,
        timeout: gameFcmWaitDuration,
      );

      final enqueue = await ref
          .read(gameGatewayServiceProvider)
          .submitNonCombatPveAction(
            sessionId: sessionId,
            playerResponse: playerText,
            inAppNotificationId: _parsedInboxIdForGamePost(),
          );

      if (!ref.mounted) {
        coordinator.cancelPendingWait(fcmFuture);
        return;
      }

      if (enqueue['success'] != true) {
        coordinator.cancelPendingWait(fcmFuture);
        final err =
            (enqueue['message'] as String?)?.trim() ??
            'Non-combat action was not accepted.';
        _rollBackMoveToPickingMove(errorMessage: err);
        return;
      }

      final event = await fcmFuture;

      if (!ref.mounted) {
        return;
      }

      if (event.type == GameFcmTypes.error) {
        handleGameFcmError(event);
        return;
      }
      // Refused answer (`not_your_encounter`): final, not retryable — leave
      // with the server's message instead of waiting out the timeout.
      if (event.type == GameFcmTypes.encounterConflict) {
        final body = pveString(event.flat, 'body');
        dismissEncounterOutOfRange(
          body != null && body.isNotEmpty
              ? body
              : InteractionConstants.encounterAnswerRefused,
        );
        return;
      }

      stageInboxFromFcmFlat(event.flat);
      await applyNonCombatRoundResultFromFlat(event.flat);
    } catch (e) {
      _log.warning('submitNonCombatPveAction failed: $e');
      if (!ref.mounted) {
        return;
      }
      if (handleGameFcmTimeout(e)) {
        return;
      }
      showGameQuotaErrorIfNeeded(e, ref);
      _rollBackMoveToPickingMove(errorMessage: e.toString());
    }
  }

  /// Apply a late or waiter-consumed [non_combat_pve_round_result] into the
  /// active non-combat encounter (GET fallback when flat lacks outcome fields).
  Future<void> applyNonCombatRoundResultFromFlat(
    Map<String, dynamic> flat,
  ) async {
    final sessionId = state.encounterId;
    if (sessionId == null || sessionId.isEmpty) {
      return;
    }
    if (!state.isNonCombatPve || state.status != EncounterStatus.combat) {
      return;
    }

    Map<String, dynamic> result;
    if (nonCombatFlatHasRoundResult(flat)) {
      result = nonCombatRoundResultFromFlat(flat);
    } else {
      final session = await ref
          .read(gameRepositoryProvider)
          .getNonCombatPveSession(sessionId);
      if (!ref.mounted) {
        return;
      }
      result = nonCombatSessionToActionResult(session);
    }

    if (!ref.mounted) {
      return;
    }

    if (result['success'] == false) {
      final err =
          (result['error'] as String?)?.trim() ??
          (result['message'] as String?)?.trim() ??
          'Non-combat action was not accepted.';
      _rollBackMoveToPickingMove(errorMessage: err);
      return;
    }

    _moveSubmitFailureCount = 0;
    ref.invalidate(profileProvider);

    final npcMove = (result['npcMove'] as String?)?.trim() ?? '';
    final encounterSummary = (result['summary'] as String?)?.trim();
    final summary = encounterSummary?.isNotEmpty == true
        ? encounterSummary!
        : npcMove;

    _pendingNonCombatComplete = true;
    _pendingNonCombatPostFightSummary = summary.isNotEmpty ? summary : null;
    ref.read(xpBurstProvider.notifier).markOwed(XpBurstSource.npc);

    if (npcMove.isEmpty) {
      _completeNonCombatAndShowXp(
        summaryNarrative: _pendingNonCombatPostFightSummary,
      );
      return;
    }

    final revealText = npcMove;

    final isCorrect = result['isCorrect'] as bool?;
    final correctOption = (result['correctOption'] as String?)?.trim();
    final verdict = _nonCombatVerdict(
      isCorrect: isCorrect,
      correctOption: correctOption,
    );
    if (verdict != null && verdict.revealed) {
      // Tapped pick: the question and its coloured options hold first; the
      // NPC reply then replaces them exactly as before.
      final sessionId = state.encounterId;
      state = state.copyWith(answerFeedback: verdict);
      await Future<void>.delayed(_answerFeedbackHold);
      if (!ref.mounted ||
          state.encounterId != sessionId ||
          state.combatStep != EncounterCombatStep.playerWindup ||
          state.answerFeedback != verdict) {
        return;
      }
    }
    state = state.copyWith(
      combatStep: EncounterCombatStep.narrativeReveal,
      pvcNarrativeForReveal: revealText,
      clearPvcNarrativeTaunt: true,
      nonCombatIsCorrect: isCorrect,
      nonCombatCorrectOption: correctOption,
      answerFeedback: verdict,
    );
  }

  /// The pick with its verdict: a right answer paints the pick, a wrong one
  /// paints the pick red and the server's correct option green. Null when
  /// there was no tapped pick (typed or spoken answer) or no verdict.
  QuizAnswerFeedback? _nonCombatVerdict({
    required bool? isCorrect,
    required String? correctOption,
  }) {
    final pick = state.answerFeedback;
    if (pick == null || isCorrect == null) {
      return pick;
    }
    final options = state.nonCombatOptions ?? const <String>[];
    var correctIndex = isCorrect ? pick.selectedIndex : -1;
    if (!isCorrect && correctOption != null) {
      correctIndex = options.indexWhere(
        (o) => o.trim().toLowerCase() == correctOption.toLowerCase(),
      );
    }
    if (correctIndex < 0) {
      return pick;
    }
    return QuizAnswerFeedback(
      roundNumber: pick.roundNumber,
      selectedIndex: pick.selectedIndex,
      correctIndex: correctIndex,
    );
  }

  /// Ends non-combat session with Growth HUD/stat card path (no victory/defeat UI).
  @override
  void _completeNonCombatAndShowXp({String? summaryNarrative}) {
    final notifId = state.pendingEncounterNotificationId;

    _pendingNonCombatComplete = false;
    _pendingNonCombatPostFightSummary = null;

    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;

    if (VasCapability.isSupported()) {
      ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    }

    resetOverlayPromptInput(ref.container, reason: 'non_combat_complete');
    ref.read(voiceInteractionCoordinatorProvider.notifier).releaseAll();

    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlayAnimated();
    _clearGlassesEncounter();

    state = EncounterState();
    _refreshNpcPinsAfterEncounter();

    ref.read(growthHudOpenProvider.notifier).open();
    ref.read(xpBurstProvider.notifier).trigger(source: XpBurstSource.npc);
    ref.invalidate(profileProvider);

    final summary = summaryNarrative?.trim();
    if (summary != null && summary.isNotEmpty) {
      ref.read(postFightStatProvider.notifier).setNarrative(summary);
    }

    if (notifId != null && notifId.isNotEmpty) {
      unawaited(acknowledgeInboxById(ref, notifId));
    }
  }

  /// After a non-combat encounter with an NPC ends, the server hides that
  /// NPC's `!` for a cooldown (a new start is refused as `cooldown`). Re-read
  /// the Local pins once so the `!` drops now instead of on the next move.
  /// Debounced and deferred while backgrounded by the presence provider.
  @override
  void _refreshNpcPinsAfterEncounter() {
    _log.info('[NPC_COOLDOWN] encounter ended — refreshing Local NPC pins');
    unawaited(ref.read(mapPresenceProvider.notifier).refreshAfterPvpEvent());
  }

  /// Called by the UI after the taunt bubble finishes typing and holds.
  ///
  /// For **PvP** (non-battle_over): `round_resolved` → pickingMove with
  /// [lastNarrative] = carryover prompt (round narrative was already shown in
  /// the taunt step; not re-merged).
  ///
  /// For **PvC** / PvP battle_over: transitions [narrativeTaunt] → [narrativeReveal].
  void advanceAfterTaunt() {
    if (state.status != EncounterStatus.combat) {
      return;
    }
    if (state.combatStep != EncounterCombatStep.narrativeTaunt) {
      return;
    }

    // PvP: handle both non-battle_over phases without going through narrativeReveal.
    if (state.isPvp && !_pendingBattleOver) {
      // round_resolved → pickingMove.
      // The round narrative was already shown cinematically in the taunt step.
      // Show only the carryover/action prompt — do NOT re-merge the narrative.
      final carryover = _pendingCarryoverText?.trim() ?? '';
      _pendingCarryoverText = null;
      state = state.copyWith(
        combatStep: EncounterCombatStep.pickingMove,
        clearPvpContextNarrative: true,
        lastNarrative: carryover,
        clearLastNarrative: false,
        lastPlayerMove: '',
        clearPvcNarrativeTaunt: true,
        clearPvcNarrativeForReveal: true,
      );
      _log.info('PvP round_resolved → pickingMove; carryover=$carryover');
      return;
    }

    // PvC (or PvP battle_over which falls through to _endCombat via narrativeReveal).
    state = state.copyWith(combatStep: EncounterCombatStep.narrativeReveal);
    _log.info('advanceAfterTaunt → narrativeReveal');

    // Fallback timer if there's no narrative to type.
    final hasNarrative =
        state.pvcNarrativeForReveal?.trim().isNotEmpty ?? false;
    if (!hasNarrative) {
      _startCombatStepTimer(InteractionConstants.combatStepBriefHold, () {
        _log.info('narrativeReveal: no narrative — timer fallback advance.');
        advanceAfterNarrative();
      });
    }
  }

  /// Called after [pvpToBeContinued] bubble finishes (typewriter + hold, or TTS).
  void advanceAfterPvpToBeContinued() {
    if (state.status != EncounterStatus.combat) {
      return;
    }
    if (state.combatStep != EncounterCombatStep.pvpToBeContinued) {
      return;
    }
    _cancelCombatStepTimer();
    _log.info('PvP initiator_submitted: closing overlay after cinematic/TTS');
    exitEncounter();
  }

  /// Called by [EncounterCinematicText.onTypingComplete] in the HUD after the
  /// server narrative finishes typing during [narrativeReveal].
  /// Advances to next round (pickingMove) or ends combat.
  @override
  void advanceAfterNarrative() {
    if (state.status != EncounterStatus.combat) return;
    if (state.combatStep != EncounterCombatStep.narrativeReveal) return;

    if (_pendingNonCombatComplete && state.isNonCombatPve) {
      final summary = _pendingNonCombatPostFightSummary;
      _completeNonCombatAndShowXp(summaryNarrative: summary);
      return;
    }

    _log.info('advanceAfterNarrative: pendingBattleOver=$_pendingBattleOver');

    // narrativeReveal now only follows a finished non-combat answer (handled
    // above) or a PvP battle_over.
    if (_pendingBattleOver) {
      _endCombat();
    }
  }

  @override
  void _maybeAutoPickMove() {
    _applyPendingPvpQuiz();
  }
}
