part of 'package:noa/features/game/providers/encounter_controller.dart';

/// Starting PvE, non-combat and PvP encounters, and applying PvP turn, round and close signals.
mixin _EncounterBeginMixin on Notifier<EncounterState>, _EncounterStateMixin {
  /// Start an encounter.
  /// Returns false if another encounter is already active (unless forced).
  Future<bool> beginEncounter(
    EncounterPayload encounter, {
    String? encounterId,
    bool force = false,
    bool autoAccept = false,
    bool isPvp = false,
    String? pvpOpponentId,
    String? pvpChallengeId,
  }) async {
    // Allow starting if truly idle, OR if we're in the pending-load placeholder
    // state (beginPendingEncounter was called to show dots while waiting for data).
    final isEffectivelyIdle =
        state.status == EncounterStatus.idle || state.isPendingLoad;
    if (!force && !isEffectivelyIdle) {
      _log.fine(
        'Ignoring beginEncounter: encounter already active (${state.status}).',
      );
      return false;
    }

    if (kDebugMode && force && state.status != EncounterStatus.idle) {
      _log.info(
        'Force-starting encounter; replacing existing encounter state.',
      );
    }

    _dismissSiblings();
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();

    final EncounterStatus initialStatus;
    final EncounterChatPhase? initialChatPhase;
    if (autoAccept) {
      // Skip challenge prompt — player avatar+name → VS → opponent avatar+name.
      initialStatus = EncounterStatus.introPrompt;
      initialChatPhase = EncounterChatPhase.playerNameReveal;
    } else {
      initialStatus = EncounterStatus.introPrompt;
      initialChatPhase = EncounterChatPhase.challengePrompt;
    }

    // Resolve the player's display name and ID for PvP.
    String? displayName;
    String? resolvedUserId;
    try {
      displayName = await _resolveDisplayName();
      resolvedUserId = ref.read(userIdProvider);
    } catch (_) {}

    // hasLiveSession = true when encounterId is a backend session_id (manually
    // triggered). For scheduler-dispatched encounters the session is deleted
    // server-side after payload creation, so answer submission would 404.
    final liveSession = encounterId != null;
    final preservedPveSlug = state.pveProfileSlug;
    final preservedMovePrompt = state.currentMovePrompt;

    state = EncounterState(
      status: initialStatus,
      data: encounter,
      encounterId: encounterId,
      currentRoundIndex: -1,
      chosenActionTypes: const [],
      combatStep: EncounterCombatStep.pickingMove,
      showOutcomeOverlay: false,
      chatPhase: initialChatPhase,
      playerDisplayName: displayName,
      hasLiveSession: liveSession,
      isPvp: isPvp,
      pvpOpponentId: pvpOpponentId,
      pveProfileSlug: preservedPveSlug,
      currentMovePrompt: preservedMovePrompt,
      pvpChallengeId: pvpChallengeId,
      pvpCurrentUserId: resolvedUserId,
      pendingEncounterNotificationId: effectiveInboxRowIdForGamePost(
        stagedRowId: state.pendingEncounterNotificationId,
      ),
    );

    // Halo: opponent portrait under the same intro line as the phone bubble.
    // Accept / decline is on the phone; the glasses hold this card until the
    // VS intro (accept) or the clear (decline).
    final displayText = InteractionConstants.challengeIntroLine(
      opponentName: encounter.opponent.name,
      challengeDescription: encounter.opponent.challengeDescription,
      challengeName: encounter.opponent.challengeName,
    );
    _log.info(
      '[DISPLAY] introPrompt text: "${displayText.substring(0, displayText.length.clamp(0, 60))}"',
    );
    _sendEncounterToGlasses(
      encounter,
      text: displayText.isNotEmpty ? displayText : null,
    );
    _preloadOpponentPoses(encounter.opponent);

    // 3. Pre-warm own avatar bytes so they're ready when playerNameReveal fires.
    //    Without this the cachedAvatarBytesProvider await in _sendPhaseToGlasses
    //    can take several seconds on a cold start, causing the name to be skipped.
    unawaited(resolveHaloDisplayAvatarBytes(ref));

    if (autoAccept) {
      _pipelineActive = true;
      _runChatPhaseSequence();
    }
    return true;
  }

  /// Non-combat PvE: skips intro/VS; first bubble is [opener] only (then text input).
  Future<bool> beginNonCombatPveSession(
    EncounterPayload encounter, {
    required String sessionId,
    required String opener,
    String? movePrompt,
    List<String>? options,
    bool isMessage = false,
    String? pendingNotificationId,
  }) async {
    final isEffectivelyIdle =
        state.status == EncounterStatus.idle || state.isPendingLoad;
    if (!isEffectivelyIdle) {
      _log.fine(
        'Ignoring beginNonCombatPveSession: encounter already active (${state.status}).',
      );
      return false;
    }

    _dismissSiblings();
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();
    _pendingNonCombatComplete = false;
    _pendingNonCombatPostFightSummary = null;

    final trimmedOpener = opener.trim();
    if (trimmedOpener.isEmpty) {
      _log.warning('beginNonCombatPveSession: empty opener');
      return false;
    }
    String? displayName;
    String? resolvedUserId;
    try {
      displayName = await _resolveDisplayName();
      resolvedUserId = ref.read(userIdProvider);
    } catch (_) {}

    final preservedPveSlug = state.pveProfileSlug;
    state = EncounterState(
      status: EncounterStatus.combat,
      data: encounter,
      encounterId: sessionId,
      currentRoundIndex: 0,
      chosenActionTypes: const [],
      combatStep: EncounterCombatStep.pickingMove,
      hasLiveSession: true,
      lastNarrative: trimmedOpener,
      currentMovePrompt: movePrompt?.trim().isNotEmpty == true
          ? movePrompt!.trim()
          : null,
      playerDisplayName: displayName,
      isNonCombatPve: true,
      nonCombatOptions: isMessage ? null : options,
      nonCombatIsMessage: isMessage,
      pveProfileSlug: preservedPveSlug,
      pendingEncounterNotificationId: effectiveInboxRowIdForGamePost(
        fallbackRowId: pendingNotificationId,
        stagedRowId: state.pendingEncounterNotificationId,
      ),
      pvpCurrentUserId: resolvedUserId,
    );

    _sendEncounterToGlasses(encounter);

    final imageUrl = encounter.opponent.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      _opponentImageBytes(imageUrl).ignore();
    }
    unawaited(resolveHaloDisplayAvatarBytes(ref));

    return true;
  }

  /// Start a PvP session directly in [EncounterCombatStep.waitingForOpponent].
  ///
  /// Used when the challenger receives [challenge_accepted] — the DEFENDER
  /// always plays first, so the challenger's initial state is "waiting".
  /// Skips the intro-chat flow entirely.
  Future<void> beginPvpWaitingState({
    required EncounterPayload payload,
    required String sessionId,
    required String opponentId,
    String? challengeId,
    String? openerNarrative,
  }) async {
    _dismissSiblings();
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();

    String? displayName;
    String? resolvedUserId;
    try {
      displayName = await _resolveDisplayName();
      resolvedUserId = ref.read(userIdProvider);
    } catch (_) {}

    state = EncounterState(
      status: EncounterStatus.combat,
      data: payload,
      encounterId: sessionId,
      currentRoundIndex: 0,
      combatStep: EncounterCombatStep.waitingForOpponent,
      isPvp: true,
      pvpOpponentId: opponentId,
      pvpChallengeId: challengeId,
      pvpCurrentUserId: resolvedUserId,
      playerDisplayName: displayName,
      hasLiveSession: true,
      lastNarrative: openerNarrative,
    );
    _log.info('beginPvpWaitingState: challenger waits, session=$sessionId');
    // The accept usually lands after the challenge card closed, so this is
    // reached from the "Challenge Accepted!" banner — by then it may already
    // be the challenger's move. The match decides, not the entry point.
    unawaited(checkPvpQuiz(challengeId));

    //  Opponent portrait holds the glasses while waiting.
    _sendEncounterToGlasses(payload);
  }

  /// Start a PvP session directly in [EncounterCombatStep.pickingMove].
  ///
  /// Used when the player taps a [challenge_turn] notification and it IS their
  /// turn. When [showIntroScreen] is true, shows a brief sequence:
  /// animation first (player avatar → VS → opponent avatar); otherwise goes
  /// straight to [combat] (used by realtime auto-advance between rounds).
  ///
  /// [opponentNarrative] — white prompt bubble (server/Sam turn cue + carryover).
  /// [pvpContextNarrative] — blue context bubble (opener / round narrative / previous_round_narrative).
  Future<void> beginPvpTurnState({
    required EncounterPayload payload,
    required String sessionId,
    required String opponentId,
    String? challengeId,
    String? opponentNarrative,
    String? pvpContextNarrative,

    /// Backend turn cue only — never derived by parsing the bubble.
    String? movePrompt,
    int roundIndex = 0,
    bool showIntroScreen = false,

    /// `round` / `phase` exactly as the server sent them for this turn —
    /// echoed back with the move so a stale screen is refused, never played.
    int? serverRound,
    String? serverPhase,
  }) async {
    _dismissSiblings();
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();
    _pipelineActive = true;

    String? displayName;
    String? resolvedUserId;
    try {
      displayName = await _resolveDisplayName();
      resolvedUserId = ref.read(userIdProvider);
    } catch (_) {}

    // White bubble text (caller already joined carryover + server cue).
    final whitePrompt = opponentNarrative?.trim().isNotEmpty == true
        ? opponentNarrative!.trim()
        : (payload.opponent.openerDialogue?.trim() ?? '');

    // ── Bubble strategy based on spec ─────────────────────────────────────────
    // Step 1 (Defender first move, roundIndex==0):
    //   opener + prompt merged into one white NPC bubble (no prior round shown).
    // Step 4+ (Challenger/subsequent turns, roundIndex>0 with context narrative):
    //   previous_round_narrative shown first as narrativeTaunt (blue cinematic),
    //   then pickingMove shows the action prompt in white — same as in-session flow.
    final hasContextCinematic =
        pvpContextNarrative?.trim().isNotEmpty == true && roundIndex > 0;

    final EncounterCombatStep initialStep;
    final String? initialLastNarrative;

    if (hasContextCinematic) {
      // Sequential cinematic: taunt (blue) → pickingMove (white prompt only).
      // Store whitePrompt so advanceAfterTaunt (round_resolved branch) picks it up.
      _pendingBattleOver = false;
      _pendingCarryoverText = whitePrompt;
      initialStep = EncounterCombatStep.narrativeTaunt;
      initialLastNarrative = null; // set by advanceAfterTaunt
    } else {
      // Single white bubble: carryover_text (+ prompt) only;
      // Start the turn clean so a stale battle-over from a prior encounter can't
      // make the first round_resolved end the game (see advanceAfterTaunt).
      _pendingBattleOver = false;
      initialStep = EncounterCombatStep.pickingMove;
      initialLastNarrative = whitePrompt.trim();
    }

    final targetStatus = showIntroScreen
        ? EncounterStatus.introPrompt
        : EncounterStatus.combat;
    final targetChatPhase = showIntroScreen
        ? EncounterChatPhase.playerNameReveal
        : null;

    state = EncounterState(
      status: targetStatus,
      chatPhase: targetChatPhase,
      data: payload,
      encounterId: sessionId,
      currentRoundIndex: roundIndex,
      combatStep: initialStep,
      isPvp: true,
      pvpOpponentId: opponentId,
      pvpChallengeId: challengeId,
      pvpCurrentUserId: resolvedUserId,
      playerDisplayName: displayName,
      hasLiveSession: true,
      lastNarrative: initialLastNarrative,
      currentMovePrompt: movePrompt?.trim().isNotEmpty == true
          ? movePrompt!.trim()
          : null,
      pvcNarrativeTaunt: hasContextCinematic ? pvpContextNarrative : null,
    );
    _log.info(
      'beginPvpTurnState: $targetStatus — round ${roundIndex + 1}, '
      'session=$sessionId cinematic=$hasContextCinematic '
      'serverRound=$serverRound serverPhase=$serverPhase',
    );
    _notePvpRelation(PvpRelationState.yourTurn);

    // When intro runs, [_pipelineGlassesIntro] owns Halo (player → VS → opponent).
    // Do not pre-send opponent ISB or combat text — same as PvE accept path.
    if (!showIntroScreen) {
      _sendEncounterToGlasses(payload);
    }

    if (showIntroScreen) {
      _runChatPhaseSequence();
    }
    unawaited(checkPvpQuiz(challengeId));
  }

  /// Show the PvP result overlay after a [challenge_result] notification.
  ///
  /// Works both when the player is already in [waitingForOpponent] for this
  /// challenge (in-place, instant) and when they are idle (cold from notification).
  ///
  /// [narrative] — previous-round context; shown as [npcEndingLine] before the
  ///   outcome overlay appears.
  /// [taunt] — one-liner under the WIN/LOSE badge (win or loss).
  /// [carryoverText] — Growth HUD summary only.
  /// Refresh in-combat PvP from silent FCM / inbox payload (no GET).
  Future<bool> refreshPvpCombatFromFlat(Map<String, dynamic> flat) async {
    if (!state.isPvp) {
      return false;
    }
    final normalized = normalizePvpInboxPayload(flat);
    stageInboxFromFcmFlat(normalized);
    if (!pvpFlatHasCombatResult(normalized)) {
      return false;
    }
    final result = pvpCombatResultFromFlat(normalized);
    if (result['battleOver'] == true) {
      _pendingBattleOver = true;
      final isVictory = pvpCombatResultVictory(result);
      if (isVictory != null) {
        _pendingPvpOutcome = isVictory
            ? EncounterStatus.victory
            : EncounterStatus.defeat;
      }
      _stagePvpBattleOverFromResult(result);
      state = state.copyWith(
        lastNarrative: result['narrative'] as String?,
        clearPvcNarrativeTaunt: true,
      );
      return true;
    }
    _pendingCarryoverText = result['carryoverText'] as String?;
    return true;
  }

  /// `challenge_round_resolved`: the opponent's move resolved the round while
  /// this player still had the composer open. Show the round narrative, then
  /// the composer only when it is this player's turn.
  ///
  /// The waiting screen is left to [PvpRealtimeBridge], which resumes it from
  /// the mirrored inbox row (mapped to `challenge_turn`) — handling it here
  /// too would begin the turn twice.
  Future<bool> applyPvpRoundResolvedFromFlat(Map<String, dynamic> flat) async {
    final signal = PvpTurnSignal.fromFlat(flat);
    if (!_isLivePvpFor(signal)) {
      _log.fine('challenge_round_resolved ignored — no matching live PvP');
      return false;
    }
    final step = state.combatStep;
    if (step != EncounterCombatStep.pickingMove) {
      _log.info('challenge_round_resolved ignored — step=$step');
      return false;
    }
    final payload = state.data;
    final sessionId = state.encounterId;
    if (payload == null || sessionId == null || sessionId.isEmpty) {
      return false;
    }
    stageInboxFromFcmFlat(normalizePvpInboxPayload(flat));

    if (!signal.yourTurn) {
      _log.info(
        'challenge_round_resolved: not your turn — waiting for '
        '${signal.awaitingName ?? getOpponentName()}',
      );
      _showPvpWaitingForTurn(
        awaitingName: signal.awaitingName,
        leadText: signal.narrative ?? signal.carryoverText,
      );
      return true;
    }

    _log.info('challenge_round_resolved: your turn — next round');
    final bubble = pvpBubbleText(carryover: signal.carryoverText);
    await beginPvpTurnState(
      payload: payload,
      sessionId: sessionId,
      opponentId: state.pvpOpponentId ?? '',
      challengeId: state.pvpChallengeId,
      pvpContextNarrative: signal.narrative,
      opponentNarrative: bubble.isEmpty ? null : bubble,
      movePrompt: signal.prompt,
      roundIndex: state.currentRoundIndex + 1,
      serverRound: signal.round,
      serverPhase: signal.phase,
    );
    return true;
  }

  /// `challenge_turn_conflict` (`not_your_turn`, `stale_round`, …): hide the
  /// composer and show who the game is waiting on. Never rolls back to
  /// [pickingMove].
  bool applyPvpTurnConflictFromFlat(Map<String, dynamic> flat) {
    final signal = PvpTurnSignal.fromFlat(flat);
    if (!_isLivePvpFor(signal)) {
      _log.fine('challenge_turn_conflict ignored — no matching live PvP');
      return false;
    }
    if (signal.closesMatch) {
      _log.info('challenge_turn_conflict: ${signal.code} — ending match');
      _endPvpMatchWithMessage(signal.body);
      return true;
    }
    if (state.combatStep == EncounterCombatStep.pvpToBeContinued) {
      return true;
    }
    // Refused while the viewer is still the awaited actor: showing "waiting
    // for X" would name the viewer themselves, so keep the current screen.
    if (signal.yourTurn) {
      _log.info(
        'challenge_turn_conflict: ${signal.code} — still our turn '
        '(round ${signal.round} phase ${signal.phase})',
      );
      return true;
    }
    _log.info(
      'challenge_turn_conflict: waiting for '
      '${signal.awaitingName ?? getOpponentName()}',
    );
    _showPvpWaitingForTurn(awaitingName: signal.awaitingName);
    return true;
  }

  /// `challenge_cancelled` / `challenge_expired` for the open match: read the
  /// reason, then exit (same bubble flow as leaving NPC range).
  bool applyPvpMatchClosedFromFlat(
    Map<String, dynamic> flat, {
    required String fallbackMessage,
  }) {
    final signal = PvpTurnSignal.fromFlat(flat);
    final open =
        state.isPvp &&
        (state.status == EncounterStatus.combat ||
            state.status == EncounterStatus.introPrompt) &&
        signal.matches(
          activeChallengeId: state.pvpChallengeId,
          activeSessionId: state.encounterId,
        );
    if (!open) {
      return false;
    }
    _endPvpMatchWithMessage(signal.body ?? fallbackMessage);
    return true;
  }

  /// A block (either side) ends PvP with [userId] on this phone: the map
  /// `!` and friend rows drop the match, and an open match with them closes.
  /// The server still holds the match until it ends it itself; open-state
  /// reads and live events skip blocked opponents meanwhile.
  void endPvpWithBlockedUser(String userId) {
    final id = userId.trim();
    if (id.isEmpty) {
      return;
    }
    final relations = ref.read(pvpRelationsProvider.notifier);
    final current = relations.state[id];
    if (current != null && current.state != PvpRelationState.none) {
      applyPvpRelation(
        relations,
        PvpRelation(
          opponentId: id,
          state: PvpRelationState.none,
          challengeId: current.challengeId,
          sessionId: current.sessionId,
        ),
      );
    }
    final open =
        state.isPvp &&
        state.pvpOpponentId?.trim() == id &&
        (state.status == EncounterStatus.combat ||
            state.status == EncounterStatus.introPrompt);
    if (open) {
      _log.info('[SAFETY] blocked opponent — closing the open PvP match');
      _endPvpMatchWithMessage(InteractionConstants.pvpMatchEndedMessage);
    }
  }

  @override
  void _endPvpMatchWithMessage(String? message) {
    _notePvpRelation(PvpRelationState.none);
    final text = message?.trim() ?? '';
    dismissEncounterOutOfRange(
      text.isNotEmpty ? text : InteractionConstants.pvpMatchClosedMessage,
    );
  }

  /// Mirror a local match transition into [pvpRelationsProvider] so the map
  /// `!` and friend card follow the turn before the next server refresh.
  /// The match is over: clear its relation even when it is not on screen
  /// (a result push on the map), and refresh the friends board, whose baked
  /// relation the map nudge falls back to.
  @override
  void _clearPvpRelationForChallenge(String challengeId) {
    if (state.pvpChallengeId == challengeId) {
      _notePvpRelation(PvpRelationState.none);
    }
    final relations = ref.read(pvpRelationsProvider.notifier);
    for (final relation in relations.state.values.toList()) {
      if (relation.challengeId == challengeId &&
          relation.state != PvpRelationState.none) {
        applyPvpRelation(
          relations,
          PvpRelation(
            opponentId: relation.opponentId,
            state: PvpRelationState.none,
            challengeId: challengeId,
          ),
        );
      }
    }
    ref.invalidate(friendsListProvider);
  }

  @override
  void _notePvpRelation(
    PvpRelationState relationState, {
    String? awaitingName,
  }) {
    final opponentId = state.pvpOpponentId?.trim() ?? '';
    if (!state.isPvp || opponentId.isEmpty) {
      return;
    }
    applyPvpRelation(
      ref.read(pvpRelationsProvider.notifier),
      PvpRelation(
        opponentId: opponentId,
        state: relationState,
        challengeId: state.pvpChallengeId,
        sessionId: state.encounterId,
        awaitingName: awaitingName,
        clock: state.pvpQuiz?.clock,
      ),
    );
  }

  bool _isLivePvpFor(PvpTurnSignal signal) {
    return state.isPvp &&
        state.status == EncounterStatus.combat &&
        signal.matches(
          activeChallengeId: state.pvpChallengeId,
          activeSessionId: state.encounterId,
        );
  }
}
