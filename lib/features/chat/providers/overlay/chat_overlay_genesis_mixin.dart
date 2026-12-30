part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Genesis status, start or resume, and story answers.
mixin _ChatOverlayGenesisMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  // ─────────────────────────────────────────────────────────────────────────
  // Genesis V3 — questionnaire flow
  // ─────────────────────────────────────────────────────────────────────────

  /// Applies genesis UI state from an already-loaded profile (no extra GET).
  void applyGenesisStatusFromProfile(UserProfileDetail profile) {
    if (state.showingQuestionnaire || state.v3State == GenesisV3State.hatched) {
      return;
    }

    final statusResponse = GenesisV3StatusResponse.fromProfile(profile);
    state = state.copyWith(
      v3State: statusResponse.genesisState,
      displayedEmbryoStage: statusResponse.onboardingStep.clamp(
        0,
        GenesisV3Steps.maxEmbryoDisplayStage,
      ),
      pendingGenesisCheck: false,
    );
    _log.info('Genesis status from profile: ${statusResponse.genesisState}');
  }

  /// Pre-fetch genesis when profile is not loaded yet (uses cached profile provider).
  Future<void> prefetchGenesisStatus() async {
    if (state.showingQuestionnaire || state.v3State == GenesisV3State.hatched) {
      return;
    }
    if (state.pendingGenesisCheck) {
      return;
    }

    state = state.copyWith(pendingGenesisCheck: true);

    try {
      final cached = ref.read(profileProvider).value;
      final profile =
          cached ?? await ref.read(profileProvider.notifier).reload();
      applyGenesisStatusFromProfile(profile);
    } catch (e) {
      state = state.copyWith(pendingGenesisCheck: false);
      _log.warning('prefetchGenesisStatus failed: $e');
    }
  }

  /// Hatch / naming already owns this user — never POST a story-step interact.
  Future<bool> _handleGenesisIfPastStoryQuestions({
    required String userId,
    UserProfileDetail? profile,
  }) async {
    if (genesisAllowsStoryInteract(
      chatState: state.v3State,
      profileStateString: profile?.resolvedGenesisStateString,
      awaitingNaming: profileAwaitingGenesisNaming(profile),
      namingComplete:
          _genesisNamingSucceeded || profileGenesisNamingComplete(profile),
    )) {
      return false;
    }

    if (_genesisNamingSucceeded || profileGenesisNamingComplete(profile)) {
      await navigateToHomeForGenesisEntry(ref);
      await _finishAfterHatch(userId);
      return true;
    }

    final profileState = GenesisV3State.fromString(
      profile?.resolvedGenesisStateString,
    );
    final hatchedOrNaming =
        state.v3State == GenesisV3State.hatched ||
        profileState == GenesisV3State.hatched ||
        profileAwaitingGenesisNaming(profile) ||
        hasStagedGenesisHatch;
    if (hatchedOrNaming) {
      await navigateToHomeForGenesisEntry(ref);
      if (await _tryBeginGenesisHatchNamingFromInApp()) {
        return true;
      }
      await startQueuedGenesisHatchIfReady();
      return true;
    }

    await _showAvatarGeneratingMessageAndClose();
    return true;
  }

  /// Start or resume Genesis V3.
  ///
  /// Routes based on [v3State] which is already known from the pre-fetch
  /// that ran on home stack landing — no extra API call on tap.
  ///   - notStarted / answering → call interact(step:0) to get scenario
  ///   - readyToHatch / hatched → show generating message and dismiss
  Future<void> startOrResumeGenesis({String? inboxNotificationId}) async {
    // Dismiss the challenge wizard if it was open — only one interaction at a time.
    ref.read(challengeWizardProvider.notifier).dismiss();

    if (inboxNotificationId != null && inboxNotificationId.isNotEmpty) {
      stageGenesisStepInboxNotificationId(inboxNotificationId);
    } else if (_stagedGenesisStepInboxNotificationId == null) {
      _tryStageLatestGenesisStepInboxFromList();
    }

    final userId = ref.read(userIdProvider);
    if (userId == null) {
      return;
    }

    _restorePendingGenesisHatchNaming();
    var profile = ref.read(profileProvider).value;
    if (await _handleGenesisIfPastStoryQuestions(
      userId: userId,
      profile: profile,
    )) {
      return;
    }

    if (state.v3State == GenesisV3State.notStarted ||
        state.v3State == GenesisV3State.answering) {
      try {
        profile = await ref.read(profileProvider.notifier).reload();
      } catch (_) {}
      if (await _handleGenesisIfPastStoryQuestions(
        userId: userId,
        profile: profile,
      )) {
        return;
      }
    }

    // ── answering / notStarted: call interact(step:0) to get current prompt ──
    state = state.copyWith(
      showingQuestionnaire: true,
      pendingGenesisCheck: true,
      v3State: GenesisV3State.answering,
      v3Scenario: null,
      v3SystemResponse: null,
      cinematicText: null,
      genesisSubmitError: null,
    );
    showOverlayExpanded();
    try {
      final consumedBeforePost = _stagedGenesisStepInboxNotificationId;
      final resumeStep =
          ref.read(profileProvider).value?.resolvedGenesisOnboardingStep ?? 0;
      final parsed = await ref
          .read(genesisServiceProvider)
          .interact(
            onboardingStep: resumeStep,
            inAppNotificationId: _inboxIdForGenesisPost(
              onboardingStep: resumeStep,
            ),
          );
      _finalizeGenesisInboxAfterInteract(
        consumedStepId: consumedBeforePost,
        consumedHatchId: null,
        parsed: parsed,
      );
      final nextStep = parsed.nextOnboardingStep ?? 1;
      final currentStep = parsed.onboardingStep;
      final backendState = GenesisV3State.fromString(parsed.state);

      if (backendState == GenesisV3State.hatched) {
        await navigateToHomeForGenesisEntry(ref);
        if (await _tryBeginGenesisHatchNamingFromInApp()) {
          return;
        }
        await _finishAfterHatch(userId);
        return;
      }
      if (backendState == GenesisV3State.readyToHatch) {
        state = state.copyWith(pendingGenesisCheck: false);
        await _showAvatarGeneratingMessageAndClose(
          systemResponse: parsed.systemResponse,
        );
        return;
      }

      final embryoStage = currentStep.clamp(
        0,
        GenesisV3Steps.maxEmbryoDisplayStage,
      );
      state = state.copyWith(
        v3CurrentStep: nextStep,
        v3Scenario: parsed.scenario,
        v3SystemResponse: currentStep == 0 ? parsed.systemResponse : null,
        v3State: GenesisV3State.answering,
        displayedEmbryoStage: embryoStage,
        pendingGenesisCheck: false,
      );
      _triggerOverlayUpdate();
    } catch (e) {
      _log.warning('Error starting genesis V3: $e');
      final timeout = isGameFcmWaitTimeout(e);
      state = state.copyWith(
        pendingGenesisCheck: false,
        genesisSubmitError: timeout
            ? InteractionConstants.genesisLoadTimeoutError
            : InteractionConstants.genesisLoadError,
      );
      _triggerOverlayUpdate();
    }
  }

  /// Submit the user's answer for the current step.
  ///
  /// - Shows `system_response` (BLUE bubble) — narrator reaction
  /// - Shows `scenario` (WHITE bubble with cinematic chunks) — next question
  /// - Advances embryo stage
  /// - On name-step complete: shows [system_response] farewell, then exits Genesis
  Future<void> submitV3Answer(String answer) async {
    final userId = ref.read(userIdProvider);
    if (userId == null || !state.showingQuestionnaire) {
      return;
    }

    if (_genesisAnswerSubmitInFlight) {
      _log.fine('Ignoring duplicate Genesis answer — submit already in flight');
      return;
    }

    if (state.pendingGenesisCheck &&
        (state.lastPlayerAnswer?.trim().isNotEmpty ?? false)) {
      _log.fine('Ignoring duplicate Genesis answer while windup is active');
      return;
    }

    _genesisAnswerSubmitInFlight = true;
    final currentStep = state.v3CurrentStep;
    final windupGen = ++_answerWindupGeneration;
    _pendingInteractAfterAnswer = null;
    _answerSubmitStartedAt = DateTime.now();

    // Show the player's answer in a blue bubble (overlay) before advancing.
    state = state.copyWith(
      lastPlayerAnswer: answer,
      pendingGenesisCheck: true,
      genesisSubmitError: null,
      genesisAnswerInputReady: false,
      genesisVasFormFillActive: false,
      v3Scenario: currentStep >= GenesisV3Steps.nameStep
          ? null
          : state.v3Scenario,
    );
    _triggerOverlayUpdate();

    try {
      final consumedBeforePost = currentStep >= GenesisV3Steps.nameStep
          ? _pendingGenesisInboxNotificationId
          : _stagedGenesisStepInboxNotificationId;
      final parsed = await ref
          .read(genesisServiceProvider)
          .interact(
            onboardingStep: currentStep,
            userResponse: answer,
            inAppNotificationId: _inboxIdForGenesisPost(
              onboardingStep: currentStep,
            ),
          );
      _finalizeGenesisInboxAfterInteract(
        consumedStepId: currentStep >= GenesisV3Steps.nameStep
            ? null
            : consumedBeforePost,
        consumedHatchId: currentStep >= GenesisV3Steps.nameStep
            ? consumedBeforePost
            : null,
        parsed: parsed,
      );

      if (windupGen != _answerWindupGeneration) {
        return;
      }

      _pendingInteractAfterAnswer = parsed;
      await _maybeAdvanceAfterGenesisAnswer(
        userId: userId,
        windupGeneration: windupGen,
      );
    } catch (e) {
      if (windupGen != _answerWindupGeneration) {
        return;
      }
      _log.warning('Error submitting V3 answer: $e');
      _cancelGenesisAnswerWindup();
      final timeout = isGameFcmWaitTimeout(e);
      state = state.copyWith(
        pendingGenesisCheck: false,
        lastPlayerAnswer: null,
        genesisSubmitError: timeout
            ? InteractionConstants.genesisAnswerTimeoutError
            : InteractionConstants.genesisAnswerSubmitError,
      );
      _triggerOverlayUpdate();
    } finally {
      _genesisAnswerSubmitInFlight = false;
    }
  }

  /// Waits for interact API + minimum player-bubble display, then advances.
  Future<void> _maybeAdvanceAfterGenesisAnswer({
    required String userId,
    required int windupGeneration,
  }) async {
    final parsed = _pendingInteractAfterAnswer;
    final started = _answerSubmitStartedAt;
    if (parsed == null || started == null) {
      return;
    }
    if (windupGeneration != _answerWindupGeneration) {
      return;
    }

    final elapsed = DateTime.now().difference(started);
    if (elapsed < _playerAnswerWindup) {
      await Future.delayed(_playerAnswerWindup - elapsed);
    }

    if (windupGeneration != _answerWindupGeneration ||
        !state.showingQuestionnaire) {
      return;
    }
    if (_pendingInteractAfterAnswer != parsed) {
      return;
    }

    _pendingInteractAfterAnswer = null;
    _answerSubmitStartedAt = null;

    final currentStep = state.v3CurrentStep;

    final backendState = GenesisV3State.fromString(parsed.state);

    if (currentStep >= GenesisV3Steps.nameStep && parsed.nameNotSaved) {
      // Name refused or not checked: ask again with the creature's line and
      // stay on the naming step.
      final ask = parsed.systemResponse?.trim();
      state = state.copyWith(
        pendingGenesisCheck: false,
        genesisSubmitError: null,
        v3CurrentStep: GenesisV3Steps.nameStep,
        v3SystemResponse: null,
        v3Scenario: (ask != null && ask.isNotEmpty)
            ? ask
            : InteractionConstants.genesisNameScenarioFallback,
        v3State: backendState,
        genesisAnswerInputReady: false,
      );
      _triggerOverlayUpdate();
      return;
    }

    if (currentStep >= GenesisV3Steps.nameStep) {
      final apiFarewell = parsed.systemResponse?.trim();
      final farewell = (apiFarewell != null && apiFarewell.isNotEmpty)
          ? apiFarewell
          : InteractionConstants.genesisNameFarewellFallback;
      _pendingNameCompleteUserId = userId;
      _pendingNameCompleteParsed = parsed;
      _genesisNamingSucceeded = true;
      // Naming succeeded — do not cold-start re-enter hatch from stale store.
      _clearPendingGenesisHatchNaming(clearPersisted: true);
      state = state.copyWith(
        pendingGenesisCheck: false,
        genesisSubmitError: null,
        genesisHatchMeetPrompt: null,
        genesisHatchRevealPending: false,
        v3SystemResponse: farewell,
        v3Scenario: null,
        v3State: backendState,
        genesisAnswerInputReady: false,
      );
      _triggerOverlayUpdate();
      return;
    }

    if (currentStep >= GenesisV3Steps.lastStoryStep &&
        backendState == GenesisV3State.readyToHatch) {
      _genesisLastStoryForgeWindDownActive = true;
      state = state.copyWith(
        v3CurrentStep: GenesisV3Steps.lastStoryStep,
        v3SystemResponse: parsed.systemResponse,
        v3Scenario: null,
        v3State: GenesisV3State.readyToHatch,
        pendingGenesisCheck: false,
        genesisSubmitError: null,
        // Last story answered → stage_4 (final embryo before hatch blast).
        displayedEmbryoStage: GenesisV3Steps.lastStoryStep,
        genesisHatchRevealPending: false,
        genesisHatchMeetPrompt: null,
      );
      _triggerOverlayUpdate();
      return;
    }

    if (parsed.isComplete) {
      state = state.copyWith(
        v3CurrentStep: currentStep,
        v3SystemResponse: parsed.systemResponse,
        v3Scenario: null,
        displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
        v3State: backendState,
        pendingGenesisCheck: false,
        genesisSubmitError: null,
      );
      _triggerOverlayUpdate();
      return;
    }

    final nextStep = parsed.nextOnboardingStep ?? (currentStep + 1);

    state = state.copyWith(
      v3CurrentStep: nextStep,
      v3SystemResponse: parsed.systemResponse,
      v3Scenario: parsed.scenario,
      v3State: GenesisV3State.answering,
      pendingGenesisCheck: false,
      genesisSubmitError: null,
    );
    _triggerOverlayUpdate();
  }

  void setDisplayedEmbryoStage(int stage) {
    state = state.copyWith(
      displayedEmbryoStage: stage.clamp(
        0,
        GenesisV3Steps.maxEmbryoDisplayStage,
      ),
    );
    _triggerOverlayUpdate();
  }
}
