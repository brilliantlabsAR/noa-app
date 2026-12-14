part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Genesis hatch naming and the finish after the hatch.
mixin _ChatOverlayGenesisHatchMixin
    on _$ChatOverlayNotifier, _ChatOverlayStateMixin {
  /// True when backend hatched the avatar but step 5 (name) is not finished.
  bool _profileNeedsGenesisHatchNaming(UserProfileDetail profile) {
    return !profileGenesisNamingComplete(profile) &&
        profile.resolvedGenesisStateString == 'hatched';
  }

  /// Meet copy from the latest unread [genesis_hatch_completed] inbox row.
  String? _pendingGenesisHatchMeetFromInbox() {
    String? latest;
    for (final n in ref.read(notificationsListProvider).items) {
      if (n.read || n.dismissed) {
        continue;
      }
      final variant = NotificationVariant.parse(n);
      if (variant is GenesisHatchVariant &&
          variant.meetSystemResponse.trim().isNotEmpty) {
        latest = variant.meetSystemResponse.trim();
      }
    }
    return latest;
  }

  /// Hatch meet copy (`system_response` on [genesis_hatch_completed] FCM / profile).
  String? _resolveMeetScenario({String? fallback}) {
    final fromFallback = fallback?.trim();
    if (fromFallback != null && fromFallback.isNotEmpty) {
      return fromFallback;
    }
    final staged = _stagedGenesisHatchMeetSystemResponse?.trim();
    if (staged != null && staged.isNotEmpty) {
      return staged;
    }
    final inbox = _pendingGenesisHatchMeetFromInbox();
    if (inbox != null && inbox.isNotEmpty) {
      return inbox;
    }
    final profile = ref.read(profileProvider).value;
    final fromProfile = profile?.genesisSystemResponse?.trim();
    if (fromProfile != null && fromProfile.isNotEmpty) {
      return fromProfile;
    }
    return null;
  }

  /// In-app entry (home genesis card) when hatch is done but naming is pending.
  @override
  Future<bool> _tryBeginGenesisHatchNamingFromInApp() async {
    final cached = ref.read(profileProvider).value;
    UserProfileDetail? profile = cached;
    if (profile == null) {
      try {
        profile = await ref.read(profileProvider.notifier).reload();
      } catch (_) {
        return false;
      }
    }
    if (!_profileNeedsGenesisHatchNaming(profile)) {
      return false;
    }

    final meetScenario = _resolveMeetScenario(
      fallback: profile.genesisSystemResponse,
    );
    await beginGenesisHatchNamingFromNotification(
      meetSystemResponse: meetScenario ?? '',
    );
    return true;
  }

  /// Starts any queued hatch reveal once onboarding no longer needs the screen.
  @override
  Future<bool> startQueuedGenesisHatchIfReady() async {
    if (state.showingQuestionnaire || state.genesisHatchRevealPending) {
      return false;
    }
    if (_genesisNamingSucceeded || isNameFarewellPending) {
      return false;
    }
    _restorePendingGenesisHatchNaming();
    final profile = ref.read(profileProvider).value;
    if (profileGenesisNamingComplete(profile)) {
      _pendingGenesisInboxNotificationId = null;
      _clearPendingGenesisHatchNaming(clearPersisted: true);
      return false;
    }
    await navigateToHomeForGenesisEntry(ref);
    if (hasStagedGenesisHatch) {
      final meet = _resolveMeetScenario();
      await beginGenesisHatchNamingFromNotification(
        meetSystemResponse: meet ?? '',
        inboxNotificationId: _pendingGenesisInboxNotificationId,
      );
      return true;
    }
    return _tryBeginGenesisHatchNamingFromInApp();
  }

  /// Stashes hatch FCM / inbox payload for naming (no FCM after interact(nameStep)).
  void stageGenesisHatchPayload({
    required String meetSystemResponse,
    String? nameScenario,
    String? inboxNotificationId,
  }) {
    // A late or replayed hatch push after naming has nothing to start, and a
    // staged payload would block the Attributes tour for the session.
    if (_genesisNamingSucceeded ||
        profileGenesisNamingComplete(ref.read(profileProvider).value)) {
      _log.info('Hatch payload not staged — avatar already named');
      return;
    }
    final meet = meetSystemResponse.trim();
    if (meet.isNotEmpty) {
      _stagedGenesisHatchMeetSystemResponse = meet;
    }
    final scenario = nameScenario?.trim();
    if (scenario != null && scenario.isNotEmpty) {
      _stagedGenesisHatchNameScenario = scenario;
    }
    if (inboxNotificationId != null && inboxNotificationId.isNotEmpty) {
      _pendingGenesisInboxNotificationId = inboxNotificationId;
    }
    final uid = ref.read(userIdProvider)?.trim() ?? '';
    unawaited(
      PendingGenesisHatchNamingStore.save(
        PendingGenesisHatchNaming(
          userId: uid,
          inboxNotificationId: _pendingGenesisInboxNotificationId,
          nameScenario: _stagedGenesisHatchNameScenario,
          meetSystemResponse: _stagedGenesisHatchMeetSystemResponse,
        ),
      ),
    );
  }

  /// Hydrate staged hatch naming after cold start / process death.
  @override
  void _restorePendingGenesisHatchNaming() {
    final uid = ref.read(userIdProvider)?.trim() ?? '';
    if (uid.isEmpty) {
      return;
    }
    final pending = PendingGenesisHatchNamingStore.loadForUser(uid);
    if (pending == null) {
      return;
    }
    if (_pendingGenesisInboxNotificationId == null &&
        (pending.inboxNotificationId?.isNotEmpty ?? false)) {
      _pendingGenesisInboxNotificationId = pending.inboxNotificationId;
    }
    if ((_stagedGenesisHatchNameScenario == null ||
            _stagedGenesisHatchNameScenario!.isEmpty) &&
        (pending.nameScenario?.isNotEmpty ?? false)) {
      _stagedGenesisHatchNameScenario = pending.nameScenario;
    }
    if ((_stagedGenesisHatchMeetSystemResponse == null ||
            _stagedGenesisHatchMeetSystemResponse!.isEmpty) &&
        (pending.meetSystemResponse?.isNotEmpty ?? false)) {
      _stagedGenesisHatchMeetSystemResponse = pending.meetSystemResponse;
    }
    _log.info('Restored pending hatch naming payload for cold start');
  }

  /// Last-story narrator line finished — show forge copy, then dismiss until hatch push.
  void onGenesisLastStoryForgeWindDownComplete() {
    _genesisLastStoryForgeWindDownActive = false;
    unawaited(_showAvatarGeneratingMessageAndClose());
  }

  /// Phase 1 complete — queue avatar blast before the name prompt.
  void onGenesisHatchMeetBubbleComplete() {
    state = state.copyWith(
      genesisHatchRevealPending: true,
      genesisHatchMeetPrompt: null,
      v3SystemResponse: null,
      v3Scenario: null,
      v3CurrentStep: GenesisV3Steps.lastStoryStep,
      v3State: GenesisV3State.hatched,
      pendingGenesisCheck: false,
      displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
    );
    _triggerOverlayUpdate();
  }

  /// Opens hatch flow: meet bubble (system_response) → blast → name step.
  Future<void> beginGenesisHatchNamingFromNotification({
    required String meetSystemResponse,
    String? nameScenario,
    String? inboxNotificationId,
  }) async {
    _stagedGenesisStepInboxNotificationId = null;
    stageGenesisHatchPayload(
      meetSystemResponse: meetSystemResponse,
      nameScenario: nameScenario,
      inboxNotificationId: inboxNotificationId,
    );
    if (inboxNotificationId != null && inboxNotificationId.isNotEmpty) {
      unawaited(_sweepStaleGenesisInboxRows(keepId: inboxNotificationId));
    }
    ref.read(challengeWizardProvider.notifier).dismiss();

    final userId = ref.read(userIdProvider);
    if (userId == null) {
      return;
    }

    _cancelGenesisAnswerWindup();

    final meet = _resolveMeetScenario(fallback: meetSystemResponse);
    if (meet == null || meet.isEmpty) {
      state = state.copyWith(
        showingQuestionnaire: true,
        pendingGenesisCheck: false,
        v3State: GenesisV3State.hatched,
        v3CurrentStep: GenesisV3Steps.lastStoryStep,
        genesisHatchRevealPending: true,
        displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
      );
      showOverlayExpanded();
      _triggerOverlayUpdate();
      return;
    }

    state = state.copyWith(
      showingQuestionnaire: true,
      genesisHatchRevealPending: false,
      genesisHatchMeetPrompt: meet,
      v3Scenario: null,
      v3CurrentStep: GenesisV3Steps.lastStoryStep,
      v3State: GenesisV3State.hatched,
      v3SystemResponse: meet,
      displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
      pendingGenesisCheck: false,
      cinematicText: null,
      genesisSubmitError: null,
      lastPlayerAnswer: null,
      genesisAnswerInputReady: false,
    );
    showOverlayExpanded();
    _triggerOverlayUpdate();
  }

  /// After avatar blast — show name prompt from hatch payload / profile.
  ///
  /// Never POST step 5 without [user_response] — backend 422s that.
  Future<void> applyGenesisHatchNamePrompt() async {
    _adoptUnreadGenesisHatchRowIfUnstaged();
    final scenario = firstNonEmptyGenesisNameScenario(
      stagedFcm: _stagedGenesisHatchNameScenario,
      inbox: _hatchNameScenarioFromInbox(),
      profile: ref.read(profileProvider).value?.genesisScenario,
    );

    state = state.copyWith(
      showingQuestionnaire: true,
      genesisHatchRevealPending: false,
      genesisHatchMeetPrompt: null,
      v3SystemResponse: null,
      pendingGenesisCheck: true,
      displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
      v3CurrentStep: GenesisV3Steps.nameStep,
      v3State: GenesisV3State.hatched,
      v3Scenario: scenario,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
    );
    showOverlayExpanded();
    _triggerOverlayUpdate();

    var resolvedScenario = scenario;
    if (resolvedScenario == null || resolvedScenario.isEmpty) {
      try {
        final profile = await ref.read(profileProvider.notifier).reload();
        resolvedScenario = firstNonEmptyGenesisNameScenario(
          stagedFcm: _stagedGenesisHatchNameScenario,
          inbox: _hatchNameScenarioFromInbox(),
          profile: profile.genesisScenario,
        );
      } catch (_) {
        resolvedScenario = firstNonEmptyGenesisNameScenario(
          stagedFcm: _stagedGenesisHatchNameScenario,
          inbox: _hatchNameScenarioFromInbox(),
          profile: ref.read(profileProvider).value?.genesisScenario,
        );
      }
    }

    if (resolvedScenario == null || resolvedScenario.isEmpty) {
      // The question only travels on the hatch push (profile never carries
      // it). A missed push — app opened from the icon, socket down — used to
      // strand the user on a load error that Retry could never clear.
      _log.warning(
        'applyGenesisHatchNamePrompt: no name scenario in payload — '
        'using the fixed server question',
      );
      resolvedScenario = InteractionConstants.genesisNameScenarioFallback;
    }

    state = state.copyWith(
      pendingGenesisCheck: false,
      v3Scenario: resolvedScenario,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
    );
    _clearStagedHatchNameScenario();
    _triggerOverlayUpdate();
  }

  /// Re-run name prompt load after [genesisNamePromptLoadError].
  Future<void> retryGenesisHatchNamePrompt() async {
    await applyGenesisHatchNamePrompt();
  }

  /// Close naming-error overlay without wiping hatch inbox / staged payload.
  @override
  Future<void> dismissGenesisNameLoadError() async {
    _genesisNameLoadErrorDismissedAt = DateTime.now();
    _genesisNameLoadErrorDismissals++;
    _cancelTts();
    state = state.copyWith(
      showingQuestionnaire: false,
      pendingGenesisCheck: false,
      genesisSubmitError: null,
      genesisAnswerInputReady: false,
      v3Scenario: null,
      genesisHatchRevealPending: false,
      genesisHatchMeetPrompt: null,
    );
    await collapseOverlayAnimated();
    _triggerOverlayUpdate();
  }

  /// Hatch push never reached this session (e.g. opened from the app icon):
  /// adopt the latest unread [genesis_hatch_completed] row so its question
  /// is used and the step-5 answer acks that row.
  void _adoptUnreadGenesisHatchRowIfUnstaged() {
    final staged = _pendingGenesisInboxNotificationId?.trim();
    if (staged != null && staged.isNotEmpty) {
      return;
    }
    String? latestId;
    for (final n in ref.read(notificationsListProvider).items) {
      if (n.read || n.dismissed) {
        continue;
      }
      if (NotificationVariant.parse(n) is GenesisHatchVariant) {
        latestId = n.id;
      }
    }
    if (latestId != null && latestId.isNotEmpty) {
      _log.info('Adopted unread hatch inbox row $latestId for naming');
      _pendingGenesisInboxNotificationId = latestId;
    }
  }

  String? _hatchNameScenarioFromInbox() {
    final hatchId = _pendingGenesisInboxNotificationId;
    if (hatchId == null || hatchId.isEmpty) {
      return null;
    }
    for (final n in ref.read(notificationsListProvider).items) {
      if (n.id != hatchId) {
        continue;
      }
      final variant = NotificationVariant.parse(n);
      if (variant is GenesisHatchVariant) {
        return variant.nameScenario?.trim();
      }
    }
    return null;
  }

  /// After last story: forge message, then close until hatch notification.
  @override
  Future<void> _showAvatarGeneratingMessageAndClose({
    String? systemResponse,
  }) async {
    if (_genesisDismissInProgress) {
      return;
    }
    _genesisDismissInProgress = true;

    try {
      state = state.copyWith(
        showingQuestionnaire: false,
        pendingGenesisCheck: false,
        v3State: GenesisV3State.readyToHatch,
        v3CurrentStep: GenesisV3Steps.lastStoryStep,
        displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
        v3Scenario: null,
        v3SystemResponse: null,
        lastPlayerAnswer: null,
        cinematicText: InteractionConstants.genesisAvatarGeneratingMessage,
        genesisSubmitError: null,
        genesisHatchRevealPending: false,
        genesisHatchMeetPrompt: null,
      );
      showOverlayExpanded();
      _triggerOverlayUpdate();
      unawaited(
        sendGenesisEmbryoStageToHalo(
          ref.read(displayControllerProvider.notifier),
          GenesisV3Steps.embryoStageForPostStory(),
        ),
      );

      await Future.delayed(const Duration(seconds: 5));
      await collapseOverlayAnimated();
      state = state.copyWith(
        cinematicText: null,
        v3State: GenesisV3State.readyToHatch,
        v3CurrentStep: GenesisV3Steps.lastStoryStep,
        displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
      );
    } finally {
      _genesisDismissInProgress = false;
    }
  }

  /// Called after name-step [system_response] cinematic (same windup as story steps).
  Future<void> onGenesisNameFarewellComplete() async {
    final userId = _pendingNameCompleteUserId;
    final parsed = _pendingNameCompleteParsed;
    _pendingNameCompleteUserId = null;
    _pendingNameCompleteParsed = null;
    if (userId == null || parsed == null) {
      return;
    }
    await _completeGenesisNaming(userId, parsed);
  }

  Future<void> _completeGenesisNaming(
    String userId,
    GenesisV3InteractResponse parsed,
  ) async {
    final hatchId = _pendingGenesisInboxNotificationId;
    final stepId = _stagedGenesisStepInboxNotificationId;
    _pendingGenesisInboxNotificationId = null;
    _stagedGenesisStepInboxNotificationId = null;
    _clearPendingGenesisHatchNaming(clearPersisted: true);
    for (final id in <String?>{hatchId, stepId, parsed.inboxNotificationId}) {
      if (id != null && id.isNotEmpty) {
        unawaited(acknowledgeInboxById(ref, id));
      }
    }
    await _sweepStaleGenesisInboxRows();

    try {
      await ref.read(profileProvider.notifier).reload();
    } catch (_) {}
    await _finishAfterHatch(userId);
    invalidateHatchedAvatarCachesDeferred(
      isMounted: () => ref.mounted,
      // Container, not ref: both watch this notifier, and a notifier may not
      // invalidate its own dependents through ref (CircularDependencyError).
      invalidate: () {
        ref.container.invalidate(cachedAvatarBytesProvider);
        ref.container.invalidate(cachedHappyBurstAvatarBytesProvider);
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Genesis complete (backend hatches avatar)
  // ─────────────────────────────────────────────────────────────────────────

  /// Refreshes profile and dismisses — backend hatches the avatar automatically.
  Future<void> checkAndHatchIfReady() async {
    final userId = ref.read(userIdProvider);
    if (userId == null) {
      return;
    }

    if (!_skipLoadingSpinnerForGenesisDismiss()) {
      state = state.copyWith(pendingGenesisCheck: true);
    }

    try {
      final statusResponse = await ref
          .read(genesisServiceProvider)
          .fetchStatus();
      final currentState = statusResponse.genesisState;

      state = state.copyWith(v3State: currentState, pendingGenesisCheck: false);

      if (currentState == GenesisV3State.hatched) {
        if (await _tryBeginGenesisHatchNamingFromInApp()) {
          return;
        }
        await _finishAfterHatch(userId);
      } else if (currentState == GenesisV3State.readyToHatch) {
        await _dismissAfterGenesisComplete(userId);
      }
    } catch (e) {
      _log.warning('Error checking genesis status: $e');
      state = state.copyWith(pendingGenesisCheck: false);

      if (state.v3State == GenesisV3State.readyToHatch ||
          state.v3State.isComplete) {
        await _dismissAfterGenesisComplete(userId);
      }
    }
  }

  bool _skipLoadingSpinnerForGenesisDismiss() {
    return state.showingQuestionnaire &&
        (state.v3State == GenesisV3State.readyToHatch ||
            state.v3State.isComplete);
  }

  Future<void> _dismissAfterGenesisComplete(String userId) async {
    if (_genesisDismissInProgress) {
      return;
    }

    if (state.v3State == GenesisV3State.hatched) {
      await _finishAfterHatch(userId);
      return;
    }

    _genesisDismissInProgress = true;

    state = state.copyWith(
      showingQuestionnaire: true,
      pendingGenesisCheck: false,
      cinematicText: InteractionConstants.genesisAvatarGeneratingMessage,
      v3State: GenesisV3State.readyToHatch,
      displayedEmbryoStage: GenesisV3Steps.embryoStageForPostStory(),
    );
    showOverlayExpanded();
    _triggerOverlayUpdate();

    try {
      try {
        await ref.read(currentUserAvatarNotifierProvider.notifier).refresh();
      } catch (_) {}

      await Future.delayed(const Duration(seconds: 5));
      await collapseOverlayAnimated();
      _resetGenesisState();
    } finally {
      _genesisDismissInProgress = false;
    }
  }

  @override
  Future<void> _finishAfterHatch(String userId) async {
    try {
      await ref.read(currentUserAvatarNotifierProvider.notifier).refresh();
    } catch (_) {}
    await collapseOverlayAnimated();
    _resetGenesisState();
    state = state.copyWith(
      showingQuestionnaire: false,
      v3State: GenesisV3State.hatched,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Cinematic typing helpers (called by GlobalChatOverlay)
  // ─────────────────────────────────────────────────────────────────────────

  void setNarrativeTyping(bool isTyping) {
    if (state.isNarrativeTyping != isTyping) {
      state = state.copyWith(isNarrativeTyping: isTyping);
    }
  }

  void clearCinematicText() {
    state = state.copyWith(cinematicText: null);
  }

  void updateDisplayedEmbryoStage(int stage) {
    if (state.displayedEmbryoStage != stage) {
      state = state.copyWith(displayedEmbryoStage: stage);
    }
  }
}
