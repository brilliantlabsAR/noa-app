part of 'package:noa/features/game/providers/encounter_controller.dart';

/// Encounter chat phase, accept and decline, and the start of combat.
mixin _EncounterChatMixin on Notifier<EncounterState>, _EncounterStateMixin {
  // ---------------------------------------------------------------------------
  // In-place chat phase transitions
  // ---------------------------------------------------------------------------

  @override
  void _cancelChatPhaseTimer() {
    _chatPhaseTimer?.cancel();
    _chatPhaseTimer = null;
  }

  /// Called when the user types Y/y to accept the challenge.
  void acceptEncounterChat() {
    if (state.status != EncounterStatus.introPrompt) return;
    if (state.chatPhase != EncounterChatPhase.challengePrompt) return;
    if (state.isPendingLoad) return;

    ref.read(overlayPromptInputProvider.notifier).reset();

    // Only PvP asks Y/N with the challenge loaded; an NPC invite opens
    // straight into the non-combat session.
    if (state.isPvp) {
      _acceptPvpChallengeAsync();
    }
  }

  void _acceptPvpChallengeAsync() {
    final challengeId = state.pvpChallengeId ?? '';
    final existingPayload = state.data;
    if (challengeId.isEmpty || existingPayload == null) {
      _log.warning('_acceptPvpChallengeAsync: missing challengeId or payload');
      return;
    }

    // Show loading dots while we wait for the server.
    state = state.copyWith(isPendingLoad: true);

    unawaited(() async {
      final coordinator = ref.read(gameAsyncCoordinatorProvider.notifier);
      final fcmFuture = coordinator.waitFor(
        // A block (or the challenger cancelling) ends the challenge while
        // the accept is on its way: the server answers with a conflict or a
        // cancel instead of the accept, and the dots must stop.
        expectedTypes: const {
          GameFcmTypes.pvpChallengeAccepted,
          GameFcmTypes.challengeTurnConflict,
          GameFcmTypes.challengeCancelled,
          'error',
        },
        timeout: gameFcmWaitDuration,
      );
      try {
        final enqueue = await ref
            .read(gameGatewayServiceProvider)
            .respondPvpChallenge(
              challengeId: challengeId,
              response: 'accept',
              inAppNotificationId: _parsedInboxIdForGamePost(),
            );

        if (enqueue['success'] != true && enqueue['ok'] != true) {
          _log.warning('PvP accept enqueue failed: $enqueue');
          coordinator.cancelPendingWait(fcmFuture);
          cancelPendingEncounter();
          return;
        }

        final event = await fcmFuture;

        if (event.type == GameFcmTypes.error) {
          handleGameFcmError(event);
          return;
        }
        if (event.type == GameFcmTypes.challengeTurnConflict ||
            event.type == GameFcmTypes.challengeCancelled) {
          final endedId = pvpString(event.flat, 'challenge_id');
          if (endedId == null || endedId == challengeId) {
            _log.info('PvP accept: challenge ended (${event.type})');
            _endPvpMatchWithMessage(
              pvpString(event.flat, 'body') ??
                  InteractionConstants.pvpChallengeCancelledMessage,
            );
          } else {
            cancelPendingEncounter();
          }
          return;
        }

        stageInboxFromFcmFlat(event.flat);

        final sessionId = event.sessionId;
        if (sessionId == null || sessionId.isEmpty) {
          _log.warning('PvP accept FCM: no sessionId');
          cancelPendingEncounter();
          return;
        }

        final resolvedSessionId = sessionId;
        final flat = normalizePvpInboxPayload(event.flat);
        final openerFromFcm = pvpString(flat, 'opener');
        final carryoverFromFcm = pvpString(flat, 'carryover_text')?.trim();
        final openerParts = <String>[
          if (openerFromFcm != null && openerFromFcm.isNotEmpty) openerFromFcm,
          if (carryoverFromFcm != null && carryoverFromFcm.isNotEmpty)
            carryoverFromFcm,
        ];
        final op = existingPayload.opponent;
        // Accept result carries no opener/carryover (backend respond_to_challenge
        // returns turn fields + `prompt` only). Without a fallback the defender's
        // first round showed the "Pick your move." placeholder instead of the
        // scenario, so seed it from the challenge scenario + turn prompt.
        final acceptPrompt = pvpString(flat, 'prompt')?.trim();
        final scenario = op.challengeDescription?.trim();
        final fallbackParts = <String>[
          if (scenario != null &&
              scenario.isNotEmpty &&
              scenario != op.introDialogue?.trim())
            scenario,
          if (acceptPrompt != null && acceptPrompt.isNotEmpty) acceptPrompt,
        ];
        final existingOpener = op.openerDialogue?.trim();
        final openerDialogue = openerParts.isNotEmpty
            ? openerParts.join('\n\n')
            : (existingOpener != null && existingOpener.isNotEmpty)
            ? existingOpener
            : fallbackParts.isNotEmpty
            ? fallbackParts.join('\n\n')
            : null;

        final updatedOpponent = EncounterOpponent(
          name: op.name,
          animal: op.animal,
          emoji: op.emoji,
          challengeName: op.challengeName,
          introDialogue: op.introDialogue,
          openerDialogue: openerDialogue,
          challengeDescription: op.challengeDescription,
          imageUrl: op.imageUrl,
          poses: op.poses,
        );
        final updatedPayload = EncounterPayload(
          userId: existingPayload.userId,
          opponent: updatedOpponent,
        );

        _log.info(
          'PvP accepted: session=$resolvedSessionId '
          'openerDialogue=${openerDialogue != null}',
        );

        final introAlreadyRunning =
            state.chatPhase != null &&
            state.chatPhase != EncounterChatPhase.challengePrompt;
        final alreadyInCombat = state.status == EncounterStatus.combat;

        _pipelineActive = true;
        state = state.copyWith(
          data: updatedPayload,
          encounterId: resolvedSessionId,
          hasLiveSession: true,
          isPendingLoad: false,
          // The accept event carries the defender's turn (round 1,
          // responder_turn); without it the first move POSTs phase="" → 422.
          chatPhase: introAlreadyRunning || alreadyInCombat
              ? state.chatPhase
              : EncounterChatPhase.playerNameReveal,
        );
        if (!introAlreadyRunning && !alreadyInCombat) {
          _runChatPhaseSequence();
        } else {
          _log.info(
            'PvP accepted: skipping duplicate intro pipeline '
            '(intro=$introAlreadyRunning combat=$alreadyInCombat)',
          );
        }
        unawaited(checkPvpQuiz(challengeId));
      } catch (e) {
        _log.warning('PvP accept failed: $e');
        showGameQuotaErrorIfNeeded(e, ref);
        if (!handleGameFcmTimeout(e)) {
          cancelPendingEncounter();
        }
      }
    }());
  }

  /// Runs the timed phase sequence after the user accepts.
  /// Uses sequential timers stored in _chatPhaseTimer so they can be cancelled.
  @override
  void _runChatPhaseSequence() {
    if (_introChatSequenceStarted) {
      _log.info(
        'Chat phase sequence already started — skipping duplicate pipeline',
      );
      return;
    }
    _introChatSequenceStarted = true;

    // Start the full glasses pipeline once at accept time.
    // All three sends (name text → VS → opponent image) run sequentially
    // in one async chain inside _pipelineGlassesIntro. The timers below
    // only advance the mobile UI state — glass content is pre-delivered.
    _pipelineGlassesIntro();

    // Phase 2 → 3: playerNameReveal → vsAnimation
    _chatPhaseTimer = Timer(InteractionConstants.encounterIntroPlayerHold, () {
      if (state.chatPhase != EncounterChatPhase.playerNameReveal) {
        return;
      }
      state = state.copyWith(chatPhase: EncounterChatPhase.vsAnimation);
      // VS is already being transmitted by the pipeline — no resend needed.

      // Phase 3 → 4: vsAnimation → opponentReveal
      _chatPhaseTimer = Timer(InteractionConstants.encounterIntroVsHold, () {
        if (state.chatPhase != EncounterChatPhase.vsAnimation) {
          return;
        }
        state = state.copyWith(chatPhase: EncounterChatPhase.opponentReveal);
        // Opponent image+name already delivered (or arriving) via pipeline.

        // Phase 4 → combat: opponentReveal → combat
        _chatPhaseTimer = Timer(
          InteractionConstants.encounterIntroOpponentHold,
          () {
            if (state.chatPhase != EncounterChatPhase.opponentReveal) return;
            _chatPhaseTimer = null;
            unawaited(_finishIntroAndStartCombat());
          },
        );
      });
    });
  }

  /// Transitions from the opponent-reveal intro phase into combat.
  Future<void> _finishIntroAndStartCombat() async {
    if (state.status != EncounterStatus.introPrompt ||
        state.chatPhase != EncounterChatPhase.opponentReveal) {
      return;
    }

    _log.info('Chat intro complete. Starting combat.');

    if (state.isPvp &&
        state.hasLiveSession &&
        state.combatStep != EncounterCombatStep.pickingMove) {
      // PvP resume path: beginPvpTurnState already set combat fields.
      state = state.copyWith(
        status: EncounterStatus.combat,
        clearChatPhase: true,
      );
      _maybeAutoPickMove();
    } else {
      state = state.copyWith(clearChatPhase: true);
      _startCombat();
    }
  }

  /// Called when the user types N/n to decline the challenge.
  void declineEncounterChat() {
    if (state.status != EncounterStatus.introPrompt) {
      return;
    }
    if (state.chatPhase != EncounterChatPhase.challengePrompt) {
      return;
    }
    if (state.isPendingLoad ||
        state.chatPhase == EncounterChatPhase.declined ||
        _userDeclineApiSent) {
      return;
    }

    _userDeclineApiSent = true;
    ref.read(overlayPromptInputProvider.notifier).reset();

    if (state.isPvp) {
      // PvP: await decline response, show decline_narrative bubble, then exit.
      final challengeId = state.pvpChallengeId ?? '';
      state = state.copyWith(isPendingLoad: true);
      unawaited(() async {
        try {
          String declineNarrative = 'Challenge declined.';
          if (challengeId.isNotEmpty) {
            final enqueue = await ref
                .read(gameGatewayServiceProvider)
                .respondPvpChallenge(
                  challengeId: challengeId,
                  response: 'decline',
                  inAppNotificationId: _parsedInboxIdForGamePost(),
                );
            if (enqueue['success'] == true || enqueue['ok'] == true) {
              try {
                final event = await ref
                    .read(gameAsyncCoordinatorProvider.notifier)
                    .waitFor(
                      expectedTypes: const {
                        GameFcmTypes.pvpChallengeDecline,
                        'error',
                      },
                      timeout: gameFcmWaitDuration,
                    );
                final declineFlat = normalizePvpInboxPayload(event.flat);
                final line =
                    event.declineText?.trim() ??
                    pvpString(declineFlat, 'decline_narrative')?.trim();
                if (line != null && line.isNotEmpty) {
                  declineNarrative = line;
                }
              } catch (e) {
                _log.warning('PvP decline FCM wait: $e');
              }
            }
          }
          if (!ref.mounted) {
            return;
          }
          state = state.copyWith(
            chatPhase: EncounterChatPhase.declined,
            isPendingLoad: false,
            lastNarrative: declineNarrative,
          );
          await Future<void>.delayed(InteractionConstants.combatStepBriefHold);
          if (ref.mounted && state.chatPhase == EncounterChatPhase.declined) {
            declineEncounter();
          }
        } catch (e) {
          _log.warning('PvP decline failed: $e');
          if (ref.mounted) {
            declineEncounter();
          }
        }
      }());
      return;
    }

    // Only PvP reaches the loaded Y/N prompt; anything else just closes.
    declineEncounter();
  }

  void declineEncounter() {
    final stagedInboxId = state.pendingEncounterNotificationId;
    _userDeclineApiSent = false;
    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;
    _glassesPipelineInFlight = false;
    _introChatSequenceStarted = false;
    _cancelPvpClockTimers();

    if (VasCapability.isSupported()) {
      ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    }
    resetOverlayPromptInput(ref.container, reason: 'decline_encounter');
    ref.read(voiceInteractionCoordinatorProvider.notifier).releaseAll();

    // Collapse chat overlay with animation so it fades rather than snapping off.
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlayAnimated();

    // Clear glasses display
    _clearGlassesEncounter();

    // Reset encounter state — AnimatedSwitcher in the overlay widget handles
    // the 280 ms fade so content is still visible while state becomes idle.
    state = EncounterState(status: EncounterStatus.idle);

    if (stagedInboxId != null && stagedInboxId.isNotEmpty) {
      unawaited(acknowledgeInboxById(ref, stagedInboxId));
    }
  }

  void _startCombat() {
    _cancelCombatStepTimer();
    _moveSubmitFailureCount = 0;
    // Collapse the global chat overlay so it doesn't cover combat/outcome UI.
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();

    // Seed pickingMove from openerDialogue; cue already on currentMovePrompt.
    final scene = state.data?.opponent.openerDialogue?.trim() ?? '';
    final opener = state.hasLiveSession && scene.isNotEmpty ? scene : null;
    final introPipelineRan =
        _introChatSequenceStarted ||
        _pipelineActive ||
        _glassesPipelineInFlight;

    state = state.copyWith(
      status: EncounterStatus.combat,
      currentRoundIndex: 0,
      chosenActionTypes: const [],
      combatStep: EncounterCombatStep.pickingMove,
      lastNarrative: opener,
      clearLastNarrative: opener == null,
    );

    if (!introPipelineRan && state.data != null) {
      _log.info('[COMBAT] Sending encounter to glasses (auto-accept path)');
      _sendEncounterToGlasses(state.data!);
    } else {
      _log.info(
        '[COMBAT] Skipping _sendEncounterToGlasses '
        '(introPipelineRan=$introPipelineRan inFlight=$_glassesPipelineInFlight)',
      );
    }

    _maybeAutoPickMove();
  }
}
