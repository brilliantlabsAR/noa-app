part of 'package:noa/widgets/global/navigation_shell.dart';

// Halo coach steps (connect, scan, speaker enrolment, close), the phone
// start-session coach, the download hint and the post-Genesis tours.
extension on _NavigationShellState {
  void _maybeShowConnectInAppLogoCoach(NoaTutorialState tutorial) {
    if (!mounted || !tutorial.isActive) {
      return;
    }
    if (tutorial.currentStep != NoaTutorialStep.connectInApp) {
      return;
    }
    if (!tutorial.typingComplete) {
      return;
    }
    if (_connectInAppLogoCoachShown) {
      return;
    }
    _connectInAppLogoCoachShown = true;
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      final current = ref.read(noaTutorialProvider);
      if (!current.isActive ||
          current.currentStep != NoaTutorialStep.connectInApp) {
        return;
      }
      final keys = ref.read(coachMarkKeysProvider);
      unawaited(
        HomeCoachMarkService.showHaloOpenSettingsCoach(
          context: context,
          keys: keys,
          body:
              'Tap Halo at the bottom to open Settings. '
              'Then we will show you Scan for Devices.',
          onTargetTap: () => HomeHaloTile.openSettings(ref, context),
          // Tile not up yet: the next tutorial change tries again.
          onUnavailable: () => _connectInAppLogoCoachShown = false,
        ),
      );
    });
  }

  void _handleHaloCoachStep(NoaTutorialState tutorial) {
    if (!mounted || !tutorial.isActive) {
      return;
    }
    final step = tutorial.currentStep;
    if (step == null) {
      return;
    }

    if (step == NoaTutorialStep.haloPairMode) {
      // Bubble Yes / I don't have Halo — no logo spotlight until they say yes.
      _lastHaloCoachStepShown = step;
      return;
    }

    if (step == NoaTutorialStep.haloOpenSettings &&
        _lastHaloCoachStepShown != step) {
      _lastHaloCoachStepShown = step;
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!mounted) {
          return;
        }
        final current = ref.read(noaTutorialProvider);
        if (!current.isActive ||
            current.currentStep != NoaTutorialStep.haloOpenSettings) {
          return;
        }
        final keys = ref.read(coachMarkKeysProvider);
        unawaited(
          HomeCoachMarkService.showHaloOpenSettingsCoach(
            context: context,
            keys: keys,
            onTargetTap: () => HomeHaloTile.openSettings(ref, context),
            // Tile not up yet: the next tutorial change tries again.
            onUnavailable: () => _lastHaloCoachStepShown = null,
          ),
        );
      });
      return;
    }

    if (step == NoaTutorialStep.scanConnect) {
      _maybeShowHaloScanCoach();
    }

    if (step == NoaTutorialStep.phoneStartSession && !_phoneStartCoachShown) {
      _phoneStartCoachShown = true;
      unawaited(_showPhoneStartSessionCoach());
    }

    if (step == NoaTutorialStep.haloSpeakerEnroll && !_haloEnrollCoachShown) {
      _haloEnrollCoachShown = true;
      unawaited(_showHaloSpeakerEnrollCoach());
    }

    if (step == NoaTutorialStep.haloCloseSettings && !_haloCloseCoachShown) {
      final journeyStep = ref.read(onboardingJourneyProvider).step;
      if (journeyStep != OnboardingJourneyStep.closeSettings) {
        return;
      }
      // Settings already closed while the vision download finishes: there
      // is nothing to close, the bubble says setup carries on by itself.
      if (!ref.read(settingsOverlayOpenProvider)) {
        return;
      }
      // Opened to watch the vision download: explain the list once and let
      // them stay. The close spotlight follows once the download is done
      // (the bubble copy change re-runs this).
      if (!_visionDownloadWaitCoachSkipped &&
          ref.read(noaTutorialProvider.notifier).waitingOnVisionDownload()) {
        if (!_visionDownloadWaitCoachShown &&
            !HomeCoachMarkService.isAnyCoachShowing) {
          _visionDownloadWaitCoachShown = true;
          unawaited(
            HomeCoachMarkService.showModelDownloadWaitCoach(
              context: context,
              keys: ref.read(coachMarkKeysProvider),
              visionWait: true,
              // No list on screen: fall back to the close spotlight so the
              // user is still told how to leave Settings.
              onSkipped: () {
                if (!mounted) {
                  return;
                }
                _visionDownloadWaitCoachSkipped = true;
                _handleHaloCoachStep(ref.read(noaTutorialProvider));
              },
            ),
          );
        }
        return;
      }
      _haloCloseCoachShown = true;
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (!mounted) {
          return;
        }
        final current = ref.read(noaTutorialProvider);
        if (!current.isActive ||
            current.currentStep != NoaTutorialStep.haloCloseSettings) {
          _haloCloseCoachShown = false;
          return;
        }
        final keys = ref.read(coachMarkKeysProvider);
        HomeCoachMarkService.showHaloCloseSettingsCoach(
          context: context,
          keys: keys,
          onTargetTap: () =>
              unawaited(ref.read(settingsOverlayOpenProvider.notifier).close()),
        );
      });
    }
  }

  Future<void> _showHaloSpeakerEnrollCoach() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) {
      return;
    }
    final current = ref.read(noaTutorialProvider);
    if (!current.isActive ||
        current.currentStep != NoaTutorialStep.haloSpeakerEnroll) {
      _haloEnrollCoachShown = false;
      return;
    }
    if (!ref.read(settingsOverlayOpenProvider)) {
      _haloEnrollCoachShown = false;
      return;
    }
    // The enroll card is not there yet while its models download; the
    // spotlight would find no target. The Home bubble sent the user here to
    // watch the download: explain the list once and let them stay; this
    // runs again when the models are ready.
    final tutorialNotifier = ref.read(noaTutorialProvider.notifier);
    if (!tutorialNotifier.voiceModelsReadyForEnroll() &&
        !tutorialNotifier.voiceModelLoadFailed()) {
      _haloEnrollCoachShown = false;
      if (!_modelDownloadWaitCoachShown &&
          !HomeCoachMarkService.isAnyCoachShowing) {
        _modelDownloadWaitCoachShown = true;
        unawaited(
          HomeCoachMarkService.showModelDownloadWaitCoach(
            context: context,
            keys: ref.read(coachMarkKeysProvider),
          ),
        );
      }
      return;
    }
    final keys = ref.read(coachMarkKeysProvider);
    // Scrolled down in Settings while models loaded: the card is above the
    // viewport and the spotlight lands on empty space (10-05 screenshot).
    // Bring it back first. Capped so the attempt can never hang (the
    // attempt flag would stay set and block every retry).
    final enrollContext = keys.speakerEnrollmentKey.currentContext;
    if (enrollContext != null && enrollContext.mounted) {
      try {
        await Scrollable.ensureVisible(
          enrollContext,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ).timeout(const Duration(seconds: 1));
      } catch (_) {
        // Timeout or detached scrollable — show the spotlight anyway.
      }
      if (!mounted) {
        _haloEnrollCoachShown = false;
        return;
      }
    }
    final ready = await HomeCoachMarkService.waitForTargetLayoutStable(
      keys.speakerEnrollmentKey,
    );
    if (!mounted || !ready) {
      _haloEnrollCoachShown = false;
      return;
    }
    if (!current.isActive ||
        ref.read(noaTutorialProvider).currentStep !=
            NoaTutorialStep.haloSpeakerEnroll) {
      _haloEnrollCoachShown = false;
      return;
    }
    HomeCoachMarkService.showHaloSpeakerEnrollCoach(
      context: context,
      keys: keys,
      onTargetAction: () =>
          ref.read(speakerEnrollStartRequestProvider.notifier).request(),
    );
  }

  /// Settings open, Start Voice / connect done, models still downloading:
  /// one spotlight on the sheet's handle with download copy.
  /// Closing behaves as it already does — the map tour carries on and the
  /// Home bubble keeps saying the download is running. Nothing else moves.
  /// Not shown while waiting to enroll the voice: there the Home bubble asks
  /// the user to open Settings and watch the download.
  void _maybeShowDownloadCloseHint() {
    if (_downloadCloseHintShown || !mounted) {
      return;
    }
    if (!ref.read(settingsOverlayOpenProvider)) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    final step = tutorial.currentStep;
    if (!tutorial.isActive ||
        (step != NoaTutorialStep.phoneStartSession &&
            step != NoaTutorialStep.connected)) {
      return;
    }
    final notifier = ref.read(noaTutorialProvider.notifier);
    if (notifier.voiceModelsReadyForEnroll() ||
        notifier.voiceModelLoadFailed()) {
      return;
    }
    _downloadCloseHintShown = true;
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!mounted || !ref.read(settingsOverlayOpenProvider)) {
        _downloadCloseHintShown = false;
        return;
      }
      // A step spotlight (Start Voice, enroll) is still up: never stack.
      if (HomeCoachMarkService.isAnyCoachShowing) {
        _downloadCloseHintShown = false;
        return;
      }
      HomeCoachMarkService.showHaloCloseSettingsCoach(
        context: context,
        keys: ref.read(coachMarkKeysProvider),
        title: 'Downloading…',
        description: kTutorialDownloadCloseSettingsHint,
        onTargetTap: () =>
            unawaited(ref.read(settingsOverlayOpenProvider.notifier).close()),
      );
    });
  }

  Future<void> _showPhoneStartSessionCoach() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) {
      return;
    }
    final current = ref.read(noaTutorialProvider);
    if (!current.isActive ||
        current.currentStep != NoaTutorialStep.phoneStartSession) {
      _phoneStartCoachShown = false;
      return;
    }
    if (!ref.read(settingsOverlayOpenProvider)) {
      _phoneStartCoachShown = false;
      return;
    }
    final keys = ref.read(coachMarkKeysProvider);
    final ready = await HomeCoachMarkService.waitForTargetLayoutStable(
      keys.startVoiceSessionKey,
    );
    if (!mounted || !ready) {
      _phoneStartCoachShown = false;
      return;
    }
    if (!current.isActive ||
        ref.read(noaTutorialProvider).currentStep !=
            NoaTutorialStep.phoneStartSession) {
      _phoneStartCoachShown = false;
      return;
    }
    HomeCoachMarkService.showPhoneStartSessionCoach(
      context: context,
      keys: keys,
      onTargetAction: () =>
          ref.read(phoneStartVoiceRequestProvider.notifier).request(),
    );
  }

  bool _scanCoachTargetGone() {
    if (ref.read(glasslessModeNotifierProvider)) {
      return true;
    }
    final bt = ref.read(bluetoothControllerProvider).connectionState;
    if (bt == BluetoothConnectionState.connected) {
      return true;
    }
    final modal = ref.read(bluetoothStatusProvider).displayState;
    return modal == ModalDisplayState.speakerEnrollment ||
        modal == ModalDisplayState.aiModelLoading;
  }

  Future<void> _maybeShowHaloScanCoach() async {
    if (!mounted || _haloScanCoachShown) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.isActive ||
        tutorial.currentStep != NoaTutorialStep.scanConnect) {
      return;
    }
    if (ref.read(glasslessModeNotifierProvider) || _scanCoachTargetGone()) {
      // Already linked, enroll/model-load UI, or Phone — Scan is gone.
      _haloScanCoachShown = false;
      return;
    }
    if (!ref.read(settingsOverlayOpenProvider)) {
      _haloScanCoachShown = false;
      _scheduleHaloScanCoachRetry();
      return;
    }
    _haloScanCoachShown = true;
    await ref.read(settingsOverlayOpenProvider.notifier).waitUntilOpenReady();
    if (!mounted) {
      return;
    }
    final current = ref.read(noaTutorialProvider);
    if (!current.isActive ||
        current.currentStep != NoaTutorialStep.scanConnect ||
        !ref.read(settingsOverlayOpenProvider) ||
        _scanCoachTargetGone()) {
      _haloScanCoachShown = false;
      if (!_scanCoachTargetGone()) {
        _scheduleHaloScanCoachRetry();
      }
      return;
    }
    final keys = ref.read(coachMarkKeysProvider);
    final ready = await HomeCoachMarkService.waitForTargetLayoutStable(
      keys.scanButtonKey,
    );
    if (!mounted || !ready) {
      _haloScanCoachShown = false;
      _log.warning(
        'Scan coach waiting — scanButtonKey not stable '
        '(attempt $_haloScanCoachAttempts, glassless='
        '${ref.read(glasslessModeNotifierProvider)})',
      );
      if (_scanCoachTargetGone()) {
        return;
      }
      _scheduleHaloScanCoachRetry();
      return;
    }
    if (!ref.read(settingsOverlayOpenProvider) ||
        ref.read(noaTutorialProvider).currentStep !=
            NoaTutorialStep.scanConnect) {
      _haloScanCoachShown = false;
      return;
    }
    HomeCoachMarkService.showHaloScanCoach(
      context: context,
      keys: keys,
      onScanPressed: () {
        ref.read(micSessionFlowProvider.notifier).yieldToManual();
        ref.read(bluetoothControllerProvider.notifier).startScanning();
      },
    );
  }

  void _scheduleHaloScanCoachRetry() {
    _haloScanCoachAttempts++;
    final delayMs = _haloScanCoachAttempts < 8 ? 400 : 800;
    Future<void>.delayed(Duration(milliseconds: delayMs), () {
      if (!mounted) {
        return;
      }
      final tutorial = ref.read(noaTutorialProvider);
      if (!tutorial.isActive ||
          tutorial.currentStep != NoaTutorialStep.scanConnect) {
        return;
      }
      if (_scanCoachTargetGone()) {
        return;
      }
      if (!ref.read(settingsOverlayOpenProvider)) {
        ref.read(settingsOverlayOpenProvider.notifier).openWithTargetPx(2000);
      }
      unawaited(_maybeShowHaloScanCoach());
    });
  }

  void _maybeStartPostGenesisTourIfReady() {
    if (!mounted) {
      return;
    }
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (walkthrough.isPostTabWalkthroughComplete) {
      return;
    }
    if (!OnboardingFlowGates.canStartProductTour(
      profile: ref.read(profileProvider).value,
      consent: ref.read(permissionConsentNotifierProvider),
      tutorial: ref.read(noaTutorialProvider),
      chat: ref.read(chatOverlayNotifierProvider),
      walkthrough: ref.read(postTabWalkthroughProvider),
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      mapHomeSurfaceActive: ref.read(mapHomeSurfaceActiveProvider),
      tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
      locationBlocksApp: !ref.read(locationGateProvider).isAnswered,
      // Lessons only run before the page tour for old-order accounts.
      firstRunLessonsPending:
          ref.read(firstRunGuideProvider).step.isHatchWaitLesson &&
          profileGenesisNamingComplete(ref.read(profileProvider).value),
    )) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(postTabWalkthroughProvider.notifier).maybeStartProductTour();
    });
  }

  void _maybeStartAttributesTourIfReady() {
    if (!mounted) {
      return;
    }
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (walkthrough.isPostTabWalkthroughComplete) {
      return;
    }
    if (!OnboardingFlowGates.canStartAttributesTour(
      profile: ref.read(profileProvider).value,
      consent: ref.read(permissionConsentNotifierProvider),
      tutorial: ref.read(noaTutorialProvider),
      chat: ref.read(chatOverlayNotifierProvider),
      walkthrough: ref.read(postTabWalkthroughProvider),
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      mapHomeSurfaceActive: ref.read(mapHomeSurfaceActiveProvider),
      tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
      hatchingInProgress: ref.read(hatchingStateProvider) != HatchingPhase.idle,
      hasStagedHatchPayload: ref
          .read(chatOverlayNotifierProvider.notifier)
          .hasStagedGenesisHatch,
      firstRunLessonsPending: ref.read(firstRunGuideProvider).step.waitsOnHatch,
    )) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(postTabWalkthroughProvider.notifier).maybeStartAttributesTour();
    });
  }
}
