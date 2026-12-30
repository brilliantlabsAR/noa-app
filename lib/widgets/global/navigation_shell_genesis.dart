part of 'package:noa/widgets/global/navigation_shell.dart';

// The Noa tutorial start, the Genesis questionnaire autostart and the
// queued Genesis hatch.
extension on _NavigationShellState {
  void _tryActivateNoaTutorialIfNeeded() {
    if (!mounted) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.hydrated) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (appState.userId == null || appState.userId!.isEmpty) {
      return;
    }
    if (!appState.isLoggedIn) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    // Wait for restoreSession/login to hydrate profile — never start coach mark
    // from stale MMKV while GET /users/me/ is still in flight.
    if (profile == null) {
      return;
    }
    if (tutorial.isFullyDone || !profile.shouldShowTutorialOnboarding) {
      _maybeStartQueuedGenesisHatchIfReady();
      _maybeAutostartGenesisQuestionnaire();
      _maybeStartNamePrompt();
      return;
    }

    final consent = ref.read(permissionConsentNotifierProvider);
    if (!OnboardingConsentGates.isReady(consent)) {
      return;
    }

    final chat = ref.read(chatOverlayNotifierProvider);
    final notifier = ref.read(noaTutorialProvider.notifier);

    // Page tour + Attributes tour first, then Genesis Q1–Q4, then Halo /
    // phone setup.
    if (OnboardingFlowGates.canActivateHaloCoach(
      profile: profile,
      tutorial: tutorial,
      chat: chat,
      walkthrough: ref.read(postTabWalkthroughProvider),
    )) {
      if (tutorial.currentStep != null && !tutorial.isActive) {
        notifier.resumeInProgressTutorial();
      } else if (!tutorial.isActive) {
        notifier.activateHaloCoach();
      }
      return;
    }

    // Hatch waits for setup + the first-run guide (queued separately).
    if (OnboardingFlowGates.isWaitingForHatchCeremony(
      profile: profile,
      chat: chat,
    )) {
      _maybeStartQueuedGenesisHatchIfReady();
      // Still start Genesis Q if not past Q4 yet.
    }

    _maybeAutostartGenesisQuestionnaire();
  }

  /// A player whose name was cleared: the avatar asks for a new one, once per
  /// app run, only when nothing else is on screen.
  void _maybeStartNamePrompt() {
    if (!mounted) {
      return;
    }
    if (ref.read(activeOverlayKindProvider) != ActiveOverlayKind.none) {
      return;
    }
    if (ref.read(settingsOverlayOpenProvider)) {
      return;
    }
    if (ref.read(chatOverlayNotifierProvider).state !=
        ChatOverlayState.hidden) {
      return;
    }
    ref.read(namePromptNotifierProvider.notifier).maybeStart();
  }

  /// Q1–Q4 for first-run and legacy onboarded accounts that never finished Genesis.
  void _maybeAutostartGenesisQuestionnaire() {
    if (!mounted) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    final chat = ref.read(chatOverlayNotifierProvider);
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    if (!OnboardingFlowGates.canAutostartGenesisQuestionnaire(
      profile: profile,
      tutorial: tutorial,
      chat: chat,
      hasCompletedGenesisNamingThisSession:
          overlay.hasCompletedGenesisNamingThisSession,
      walkthrough: ref.read(postTabWalkthroughProvider),
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
    )) {
      return;
    }
    if (_genesisAutostartInFlight) {
      return;
    }
    _genesisAutostartInFlight = true;
    // Say what is coming before Q1 opens; the tap starts it.
    unawaited(
      HomeCoachMarkService.showGenesisIntroCoach(
        context: context,
        keys: ref.read(coachMarkKeysProvider),
        resuming: profile.resolvedGenesisOnboardingStep >= 1,
        onContinue: _startGenesisAfterIntro,
        onInterrupted: () {
          _genesisAutostartInFlight = false;
          // Closed by something else — offer it again once the screen is free.
          Future<void>.delayed(
            kTourUiSettle,
            _maybeAutostartGenesisQuestionnaire,
          );
        },
      ),
    );
  }

  /// Genesis intro tapped: start (or resume) Q1–Q4 if nothing changed.
  void _startGenesisAfterIntro() {
    if (!mounted) {
      _genesisAutostartInFlight = false;
      return;
    }
    final profile = ref.read(profileProvider).value;
    final stillAllowed =
        profile != null &&
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: profile,
          tutorial: ref.read(noaTutorialProvider),
          chat: ref.read(chatOverlayNotifierProvider),
          hasCompletedGenesisNamingThisSession: ref
              .read(chatOverlayNotifierProvider.notifier)
              .hasCompletedGenesisNamingThisSession,
          walkthrough: ref.read(postTabWalkthroughProvider),
          settingsOpen: ref.read(settingsOverlayOpenProvider),
          tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
        );
    if (!stillAllowed) {
      _genesisAutostartInFlight = false;
      return;
    }
    Future<void>(() async {
      try {
        await ref
            .read(chatOverlayNotifierProvider.notifier)
            .startOrResumeGenesis();
      } finally {
        _genesisAutostartInFlight = false;
      }
    });
  }

  void _maybeStartQueuedGenesisHatchIfReady() {
    if (!mounted) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (!appState.isLoggedIn) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      return;
    }
    final consent = ref.read(permissionConsentNotifierProvider);
    final tutorial = ref.read(noaTutorialProvider);
    final chat = ref.read(chatOverlayNotifierProvider);
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    if (overlay.hasCompletedGenesisNamingThisSession) {
      ref.read(genesisHatchNudgeProvider.notifier).hide();
      return;
    }
    if (!OnboardingFlowGates.canStartQueuedHatch(
      profile: profile,
      consent: consent,
      tutorial: tutorial,
      chat: chat,
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      firstRunGuideAllowsHatch: ref
          .read(firstRunGuideProvider)
          .step
          .allowsHatch,
      hasStagedHatchPayload: ref
          .read(chatOverlayNotifierProvider.notifier)
          .hasStagedGenesisHatch,
    )) {
      ref.read(genesisHatchNudgeProvider.notifier).hide();
      return;
    }
    // Fallback tap target if auto-start cannot open the overlay this frame.
    ref.read(genesisHatchNudgeProvider.notifier).show();
    if (overlay.genesisNameAutoRetryExhausted) {
      // Name prompt failed twice — wait for a tap on the embryo nudge.
      return;
    }
    if (overlay.genesisNameRetryCoolingDown) {
      // Name prompt failed and was closed — retry once the cooldown ends.
      _hatchRetryTimer?.cancel();
      _hatchRetryTimer = Timer(
        ChatOverlayNotifier.genesisNameRetryCooldown,
        _maybeStartQueuedGenesisHatchIfReady,
      );
      return;
    }
    if (_hatchAutostartInFlight) {
      return;
    }
    _hatchAutostartInFlight = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(() async {
        try {
          if (!mounted) {
            return;
          }
          final started = await ref
              .read(chatOverlayNotifierProvider.notifier)
              .startQueuedGenesisHatchIfReady();
          if (started && mounted) {
            ref.read(genesisHatchNudgeProvider.notifier).hide();
          }
        } finally {
          _hatchAutostartInFlight = false;
        }
      }());
    });
  }
}
