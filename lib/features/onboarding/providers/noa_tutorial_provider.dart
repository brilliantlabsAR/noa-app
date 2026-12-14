import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/services/permission_service.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/onboarding/providers/vision_setup_wait_provider.dart';
import 'package:noa/features/onboarding/utils/tutorial_vas_models_ready.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/providers/coach_mark_text_input_preview_provider.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_local_store.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/features/onboarding/utils/onboarding_tutorial_api_sync.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/services/device_mode_switch_service.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:noa/features/onboarding/models/tutorial_flow_models.dart';

part 'noa_tutorial_provider.g.dart';

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

@Riverpod(keepAlive: true)
class NoaTutorial extends _$NoaTutorial {
  static final _log = Logger('NoaTutorial');

  bool _activated = false;
  Timer? _connectedAutoAdvanceTimer;
  bool _connectedAutoAdvanceRunning = false;
  Timer? _modelDownloadPollTimer;

  /// Set when Phone mode is chosen during Halo coach so close-Settings still
  /// finishes via the phone path even if glassless has not persisted yet.
  bool _haloFinishViaPhone = false;

  @override
  NoaTutorialState build() {
    _activated = false;
    ref.listen<String?>(appStateManagerProvider.select((s) => s.userId), (
      previous,
      next,
    ) {
      if (previous == next) {
        return;
      }
      unawaited(_reloadForUserId(next));
    });

    ref.listen<ModelRegistryState>(modelRegistryProvider, (_, _) {
      _scheduleModelDownloadAutoAdvanceIfNeeded();
      _checkModelDownloadFailure();
      _syncHaloSpeakerEnrollCopy();
    });
    ref.listen<bool>(settingsOverlayOpenProvider, (_, _) {
      _syncHaloSpeakerEnrollCopy();
    });
    ref.listen<bool>(visionSetupWaitGaveUpProvider, (_, _) {
      _syncHaloSpeakerEnrollCopy();
    });
    ref.listen<BluetoothStatusState>(bluetoothStatusProvider, (_, _) {
      _scheduleModelDownloadAutoAdvanceIfNeeded();
    });
    ref.listen<int>(modelPrefetchCheckpointRevisionProvider, (_, _) {
      _scheduleModelDownloadAutoAdvanceIfNeeded();
    });
    ref.listen<VoiceActivityPhase>(
      voiceActivityServiceProvider.select((s) => s.phase),
      (_, _) {
        _scheduleModelDownloadAutoAdvanceIfNeeded();
      },
    );
    ref.listen<BluetoothConnectionState>(
      bluetoothControllerProvider.select((s) => s.connectionState),
      (_, next) {
        if (next == BluetoothConnectionState.connected) {
          _maybeScheduleConnectedAutoAdvance();
        }
      },
    );

    ref.listen<GenesisV3State>(
      chatOverlayNotifierProvider.select((d) => d.v3State),
      (_, next) {
        if (next == GenesisV3State.hatched) {
          _maybeAutoCompleteGenesisIfHatched();
        }
      },
    );

    ref.listen<bool>(glasslessModeNotifierProvider, (previous, next) {
      if (previous == next) {
        return;
      }
      if (!next) {
        // Back to Halo mid-coach: do not switch to phone at the finish.
        _haloFinishViaPhone = false;
        return;
      }
      _onGlasslessEnabledMidCoach();
    });

    ref.listen(profileProvider, (previous, next) {
      final profile = next.value;
      if (profile == null) {
        return;
      }
      // Avatar hatched under the model wait → the bubble says it is ready.
      if (profileAwaitingGenesisNaming(previous?.value) !=
          profileAwaitingGenesisNaming(profile)) {
        _syncHaloSpeakerEnrollCopy();
      }
      final genesisCompletedChanged =
          previous?.value?.isGenesisCompleted != profile.isGenesisCompleted;
      if (genesisCompletedChanged) {
        _scheduleModelDownloadAutoAdvanceIfNeeded();
        _maybeScheduleConnectedAutoAdvance();
        if (profile.isGenesisCompleted &&
            state.isActive &&
            state.currentStep == NoaTutorialStep.genesis) {
          forceAdvance();
        }
      }
      if (previous?.value?.userOnboardingStep == profile.userOnboardingStep &&
          previous?.value?.isUserOnboarded == profile.isUserOnboarded &&
          !genesisCompletedChanged) {
        return;
      }
      unawaited(_applyServerOnboardingFromProfile(profile));
    });

    Future.microtask(() {
      final uid = ref.read(appStateManagerProvider).userId;
      unawaited(_reloadForUserId(uid));
    });

    return const NoaTutorialState(hydrated: false);
  }

  Future<void> _reloadForUserId(String? userId) async {
    if (!ref.mounted) {
      return;
    }
    _activated = false;
    try {
      if (userId == null || userId.isEmpty) {
        // Stay unhydrated until restoreSession sets a user id. Hydrating an
        // empty tutorial here lets NavigationShell fire activate() and rewind
        // a completed user when `/users/me/` is slow.
        state = const NoaTutorialState(hydrated: false);
        return;
      }

      if (!kTutorialOnboardingEnabled) {
        state = _tutorialDisabledState(hydrated: true);
        return;
      }

      if (_activated) {
        return;
      }

      final bundle = await OnboardingProgressLocalStore.loadBundle(userId);
      final fromLocal = tutorialStateFromLocalSlice(
        bundle.noaTutorial,
        hydrated: true,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
      );

      final profile = ref.read(profileProvider).value;
      if (profile == null) {
        // Keep local progress while GET /users/me/ is in flight — never mark
        // hydrated with an empty tutorial (that cold-starts coach on activate).
        if (fromLocal != null) {
          state = fromLocal.copyWith(
            hydrated: true,
            phase2ModelsEverReady: state.phase2ModelsEverReady,
          );
        } else {
          state = state.copyWith(hydrated: true);
        }
        return;
      }

      final fromServer = tutorialStateFromProfile(
        profile,
        hydrated: true,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
      );

      if (profile.isUserOnboarded && fromServer != null) {
        state = fromServer.copyWith(
          hydrated: true,
          phase2ModelsEverReady: state.phase2ModelsEverReady,
        );
        _persistState();
        _runPostLoadResumeHooks();
        return;
      }

      state = mergeTutorialResumeState(
        fromServer: fromServer,
        fromLocal: fromLocal,
        hydrated: true,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
        serverUserOnboarded: profile.isUserOnboarded,
      );

      if (state.isFullyDone) {
        _runPostLoadResumeHooks();
        return;
      }

      if (state.currentStep != null && !state.isFullyDone) {
        _log.info(
          'Tutorial resumed at ${state.currentStep} '
          '(server=${profile.userOnboardingStep}, local=${bundle.noaTutorial.currentStepIndex})',
        );
      }

      _runPostLoadResumeHooks();
    } catch (e, st) {
      _log.warning('Failed to load tutorial state: $e\n$st');
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(hydrated: true);
    }
  }

  void _persistState() {
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null || userId.isEmpty) {
      return;
    }
    final indices = state.completedSteps.map((s) => s.index).toList()..sort();
    unawaited(
      OnboardingProgressLocalStore.saveNoaTutorialSlice(
        userId,
        NoaTutorialPersistSlice(
          currentStepIndex: state.currentStep?.index,
          completedStepIndices: indices,
          isActive: state.isActive,
          phase2ModelsEverReady: state.phase2ModelsEverReady,
          haloConnectFailCount: state.haloConnectFailCountValue,
        ),
      ),
    );
  }

  Future<void> _syncCompletedStepToServer(NoaTutorialStep completed) async {
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null || userId.isEmpty) {
      return;
    }

    final profile = ref.read(profileProvider).value;
    if (profile != null && profile.isUserOnboarded) {
      _log.info(
        'Skip onboarding PATCH for $completed — user already onboarded',
      );
      return;
    }

    final device = ref.read(deviceControllerProvider).device;
    final requiresVas = VasCapability.isSupported(device);
    if (!shouldSyncTutorialStepToServer(completed, requiresVas: requiresVas)) {
      return;
    }

    final apiStep = onboardingApiStepAfterCompleting(
      completed,
      requiresVas: requiresVas,
    );
    if (profile != null) {
      final current = parseOnboardingApiStep(profile.userOnboardingStep);
      if (apiStep <= current) {
        _log.info(
          'Skip onboarding PATCH $apiStep — server already at $current',
        );
        return;
      }
    }
    try {
      await ref
          .read(profileManagerProvider.notifier)
          .recordOnboardingStep(userId, apiStep);
    } catch (e, st) {
      _log.warning('Failed to sync onboarding step $apiStep: $e\n$st');
    }
  }

  Future<void> _applyServerOnboardingFromProfile(
    UserProfileDetail profile,
  ) async {
    if (!ref.mounted || !kTutorialOnboardingEnabled) {
      return;
    }

    if (profile.isUserOnboarded) {
      _activated = false;
      final fromServer = tutorialStateFromProfile(
        profile,
        hydrated: state.hydrated,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
      );
      if (fromServer != null) {
        state = fromServer.copyWith(hydrated: true);
        _persistState();
      }
      return;
    }

    // Allow merge to advance past a premature coach cold-start once server
    // step is ahead of coach (api > 1). Block only while still on step 1.
    final apiStep = parseOnboardingApiStep(profile.userOnboardingStep);
    if (_activated && state.isActive && apiStep <= 1) {
      return;
    }

    final fromServer = tutorialStateFromProfile(
      profile,
      hydrated: state.hydrated,
      phase2ModelsEverReady: state.phase2ModelsEverReady,
    );
    if (fromServer == null) {
      return;
    }

    if (profile.isUserOnboarded || fromServer.isFullyDone) {
      state = fromServer.copyWith(hydrated: true);
      return;
    }

    final userId = ref.read(appStateManagerProvider).userId;
    NoaTutorialState? fromLocal;
    if (userId != null && userId.isNotEmpty) {
      final bundle = await OnboardingProgressLocalStore.loadBundle(userId);
      fromLocal = tutorialStateFromLocalSlice(
        bundle.noaTutorial,
        hydrated: state.hydrated,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
      );
    }

    final merged = mergeTutorialResumeState(
      fromServer: fromServer,
      fromLocal: fromLocal,
      hydrated: true,
      phase2ModelsEverReady: state.phase2ModelsEverReady,
      serverUserOnboarded: profile.isUserOnboarded,
    );

    if (merged.currentStep == null && !merged.isActive) {
      return;
    }

    state = merged;
    _persistState();
    _runPostLoadResumeHooks();
  }

  void _runPostLoadResumeHooks() {
    // Legacy resume: the home coach-mark walkthrough was removed. Advance any
    // persisted coachMark step to welcome so old installs never strand there.
    if (state.currentStep == NoaTutorialStep.coachMark) {
      _log.info('Resume: legacy coachMark step — advancing to welcome');
      state = NoaTutorialState(
        currentStep: NoaTutorialStep.welcome,
        completedSteps: {...state.completedSteps, NoaTutorialStep.coachMark},
        isActive: state.isActive,
        typingComplete: false,
        hydrated: true,
        phase2ModelsEverReady: state.phase2ModelsEverReady,
        haloConnectFailCount: state.haloConnectFailCountValue,
      );
      _persistState();
    }

    if (state.isActive && state.currentStep == NoaTutorialStep.modelDownload) {
      final resumeDevice = ref.read(deviceControllerProvider).device;
      if (!VasCapability.isSupported(resumeDevice)) {
        _scheduleModelDownloadAutoAdvanceIfNeeded();
      } else if (state.phase2ModelsEverReady || isTutorialVasModelsReady(ref)) {
        _scheduleModelDownloadAutoAdvanceIfNeeded();
      } else {
        if (!isTutorialVasModelsReady(ref)) {
          const rewindStrip = {
            NoaTutorialStep.scanConnect,
            NoaTutorialStep.connectionCheck,
            NoaTutorialStep.connected,
            NoaTutorialStep.modelDownload,
            NoaTutorialStep.genesis,
          };
          final rewound = state.completedSteps.difference(rewindStrip);
          _log.info(
            'Resume: modelDownload without Phase-2 models — rewinding to scanConnect',
          );
          state = NoaTutorialState(
            currentStep: NoaTutorialStep.scanConnect,
            completedSteps: rewound,
            isActive: state.isActive,
            typingComplete: false,
            hydrated: true,
            phase2ModelsEverReady: false,
            haloConnectFailCount: state.haloConnectFailCountValue,
          );
          _persistState();
        } else {
          _scheduleModelDownloadAutoAdvanceIfNeeded();
        }
      }
    }

    Future.microtask(_maybeAutoCompleteGenesisIfHatched);
    _maybeScheduleConnectedAutoAdvance();
  }

  static NoaTutorialState _tutorialDisabledState({required bool hydrated}) {
    return NoaTutorialState(
      hydrated: hydrated,
      isActive: false,
      completedSteps: {NoaTutorialStep.genesis},
    );
  }

  /// Re-enable tutorial UI after reload when progress was persisted but
  /// [isActive] was false (e.g. killed mid-step).
  void resumeInProgressTutorial() {
    if (!kTutorialOnboardingEnabled || !state.hydrated || state.isFullyDone) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null || profile.isUserOnboarded) {
      return;
    }
    if (state.currentStep == null) {
      return;
    }
    if (state.isActive) {
      return;
    }
    state = state.copyWith(isActive: true, typingComplete: false);
    _persistState();
    _log.info('Tutorial resumed in-progress at ${state.currentStep}');
  }

  bool _isHaloCoachContext() {
    final current = state.currentStep;
    if (current == NoaTutorialStep.haloPairMode ||
        current == NoaTutorialStep.haloOpenSettings ||
        current == NoaTutorialStep.haloSpeakerEnroll ||
        current == NoaTutorialStep.haloCloseSettings ||
        current == NoaTutorialStep.phoneStartSession) {
      return true;
    }
    return state.completedSteps.contains(NoaTutorialStep.haloPairMode) ||
        state.completedSteps.contains(NoaTutorialStep.haloOpenSettings) ||
        state.completedSteps.contains(NoaTutorialStep.haloSpeakerEnroll) ||
        state.completedSteps.contains(NoaTutorialStep.haloCloseSettings);
  }

  void activateHaloCoach() {
    if (!kTutorialOnboardingEnabled || !state.hydrated || state.isFullyDone) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null || profile.isUserOnboarded) {
      return;
    }
    if (state.isActive) {
      return;
    }
    if (_isHaloCoachContext()) {
      resumeInProgressTutorial();
      return;
    }
    state = NoaTutorialState(
      currentStep: NoaTutorialStep.haloPairMode,
      completedSteps: state.completedSteps,
      isActive: true,
      typingComplete: false,
      hydrated: true,
      phase2ModelsEverReady: state.phase2ModelsEverReady,
    );
    _persistState();
    _log.info('Activated Halo / phone setup coach');
  }

  Future<void> _finishHaloCoachOnboarding({
    bool switchToPhoneMode = false,
  }) async {
    final current = state.currentStep;
    // `genesis` is the persisted "setup finished" marker ([isFullyDone]) —
    // relaunch must not replay setup when the onboarding PATCH failed.
    final completed = <NoaTutorialStep>{
      ...state.completedSteps,
      NoaTutorialStep.genesis,
    };
    if (current != null) {
      completed.add(current);
    }
    state = NoaTutorialState(
      currentStep: null,
      completedSteps: completed,
      isActive: false,
      typingComplete: true,
      hydrated: true,
      phase2ModelsEverReady: state.phase2ModelsEverReady,
      uiMode: TutorialUiMode.main,
    );
    _persistState();
    _haloFinishViaPhone = false;

    // Do not auto-close Settings — the close-settings coach teaches the
    // swipe down. Product tour waits until the user closes.

    if (switchToPhoneMode) {
      try {
        await applyDeviceMode(ref.container, phoneMode: true);
      } catch (e, st) {
        _log.warning('Phone fallback mode switch failed: $e\n$st');
      }
      try {
        await PermissionService().requestGlassesPermissions();
      } catch (e, st) {
        _log.warning('Phone-mode mic permission request failed: $e\n$st');
      }
    }

    try {
      await ref.read(appStateManagerProvider.notifier).completeOnboarding();
    } catch (e, st) {
      _log.warning('Halo onboarding completion failed: $e\n$st');
    }
  }

  /// "I don't have Halo" / phone escape — leave BLE, keep the Phone track
  /// teaching Start Voice + close Settings. Journey owns the next step.
  Future<void> skipHaloCoachToPhoneMode() async {
    _haloFinishViaPhone = true;
    try {
      await applyDeviceMode(
        ref.container,
        phoneMode: true,
        deferVoiceSession: true,
      );
    } catch (e, st) {
      _log.warning('Phone skip: applyDeviceMode failed: $e\n$st');
    }
    if (!ref.mounted) {
      return;
    }
    try {
      await PermissionService().requestGlassesPermissions();
    } catch (e, st) {
      _log.warning('Phone-mode mic permission request failed: $e\n$st');
    }
  }

  /// Journey orchestrator applies the hardware step. Does not invent the next
  /// step — [OnboardingJourneyResolver] already did.
  void adoptJourneyStep(NoaTutorialStep step, {bool offerSkip = false}) {
    if (!state.isActive) {
      return;
    }
    if (state.isNegativeMode &&
        (state.branchKind == TutorialBranchKind.connectionNotFound ||
            state.branchKind == TutorialBranchKind.connectionPairingFailed)) {
      return;
    }
    if (state.currentStep == step && state.offerSkipThisStep == offerSkip) {
      return;
    }
    if (state.currentStep == step) {
      state = state.copyWith(offerSkipThisStep: offerSkip);
      _persistState();
      return;
    }
    final completed = <NoaTutorialStep>{...state.completedSteps};
    final current = state.currentStep;
    if (current != null && current != step) {
      completed.add(current);
    }
    final liveMessage = _liveStepMessage(step);
    state = state.copyWith(
      currentStep: step,
      completedSteps: completed,
      typingComplete: false,
      offerSkipThisStep: offerSkip,
      uiMode: TutorialUiMode.main,
      clearBranchKind: true,
      clearOverrideMessage: liveMessage == null,
      overrideMessage: liveMessage,
    );
    _persistState();
    _log.info('Adopted journey step $step offerSkip=$offerSkip');
  }

  /// Shared-tour handoff when Settings is already closed (skip enroll, etc.).
  Future<void> finishHardwareCoachFromJourney() {
    return _finishHaloCoachOnboarding(
      switchToPhoneMode:
          _haloFinishViaPhone || ref.read(glasslessModeNotifierProvider),
    );
  }

  /// "Yes I have Halo" — leave Phone mode. Journey resolver picks Scan vs
  /// enroll from the live link; do not force scanConnect.
  Future<void> beginHaloConnectAfterYes() async {
    if (state.currentStep != NoaTutorialStep.haloPairMode) {
      return;
    }
    try {
      await applyDeviceMode(ref.container, phoneMode: false);
    } catch (e, st) {
      _log.warning(
        'Halo Yes: applyDeviceMode(phoneMode: false) failed: $e\n$st',
      );
    }
    // Journey resolver picks Scan vs enroll from the live link.
  }

  /// Phone mode toggled on while the coach sits on a Halo-only step.
  ///
  /// If Settings is open, teach the swipe down to close it. Otherwise
  /// finish onboarding on the phone path.
  void _onGlasslessEnabledMidCoach() {
    final action = OnboardingFlowGates.resolveGlasslessMidCoach(
      tutorialActive: state.isActive,
      haloCoachContext: _isHaloCoachContext(),
      currentStep: state.currentStep,
      settingsOpen: ref.read(settingsOverlayOpenProvider),
    );
    switch (action) {
      case GlasslessMidCoachAction.none:
        return;
      case GlasslessMidCoachAction.promptCloseSettings:
        _log.info(
          'Phone mode mid-coach at ${state.currentStep} — prompting close '
          'Settings',
        );
        _promptCloseSettingsForPhoneMode();
        return;
      case GlasslessMidCoachAction.finishViaPhone:
        _log.info(
          'Phone mode mid-coach at ${state.currentStep} — finishing via '
          'phone path',
        );
        unawaited(skipHaloCoachToPhoneMode());
    }
  }

  void _promptCloseSettingsForPhoneMode() {
    _haloFinishViaPhone = true;
    if (!state.isActive) {
      return;
    }
    final completed = <NoaTutorialStep>{...state.completedSteps};
    final current = state.currentStep;
    if (current != null && current != NoaTutorialStep.haloCloseSettings) {
      completed.add(current);
    }
    state = state.copyWith(
      currentStep: NoaTutorialStep.haloCloseSettings,
      completedSteps: completed,
      typingComplete: false,
      uiMode: TutorialUiMode.main,
      clearBranchKind: true,
      overrideMessage: kTutorialPhoneModeCloseSettingsMessage,
    );
    _persistState();
  }

  /// Header SKIP — mark onboarded on server and exit tutorial entirely.
  Future<void> skipEntireTutorial() async {
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null || userId.isEmpty) {
      return;
    }

    try {
      if (ref.read(settingsOverlayOpenProvider)) {
        await ref.read(settingsOverlayOpenProvider.notifier).close();
      }
      await ref.read(appStateManagerProvider.notifier).completeOnboarding();
    } catch (e, st) {
      _log.warning('skipEntireTutorial API failed: $e\n$st');
    }

    if (!ref.mounted) {
      return;
    }

    ref.read(coachMarkTextInputPreviewProvider.notifier).setVisible(false);

    final allSteps = Set<NoaTutorialStep>.from(NoaTutorialStep.values);
    state = NoaTutorialState(
      currentStep: null,
      completedSteps: allSteps,
      isActive: false,
      typingComplete: true,
      hydrated: true,
      phase2ModelsEverReady: state.phase2ModelsEverReady,
      uiMode: TutorialUiMode.main,
    );
    _persistState();
    _log.info('Tutorial skipped via header — user marked onboarded');
  }

  void enterNegativeBranch(TutorialBranchKind kind, {String? overrideMessage}) {
    if (!state.isActive) {
      return;
    }
    state = state.copyWith(
      uiMode: TutorialUiMode.negative,
      branchKind: kind,
      typingComplete: false,
      negativeBranchEpoch: state.negativeBranchEpochValue + 1,
      overrideMessage: overrideMessage,
      clearOverrideMessage: overrideMessage == null,
    );
  }

  void exitNegativeBranch({required bool resumePositive}) {
    if (!state.isActive || !state.isNegativeMode) {
      return;
    }
    state = state.copyWith(
      uiMode: TutorialUiMode.main,
      clearBranchKind: true,
      typingComplete: false,
    );
    if (resumePositive) {
      completeCurrentStep();
    }
  }

  void markTypingComplete() {
    if (!state.isActive) {
      return;
    }
    state = state.copyWith(typingComplete: true);
    _maybeScheduleConnectedAutoAdvance();
  }

  void _cancelConnectedAutoAdvanceTimer() {
    _connectedAutoAdvanceTimer?.cancel();
    _connectedAutoAdvanceTimer = null;
  }

  void _maybeScheduleConnectedAutoAdvance() {
    if (!state.isActive ||
        state.currentStep != NoaTutorialStep.connected ||
        !state.typingComplete ||
        state.currentAction != StepAction.auto) {
      return;
    }
    unawaited(_runConnectedStepAutoAdvanceAsync());
  }

  /// After the connected cinematic finishes: VAS → [modelDownload], else → [genesis].
  Future<void> _runConnectedStepAutoAdvanceAsync() async {
    if (_connectedAutoAdvanceRunning) {
      return;
    }
    _connectedAutoAdvanceRunning = true;
    _cancelConnectedAutoAdvanceTimer();

    try {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!ref.mounted) {
        return;
      }
      if (!state.isActive ||
          state.currentStep != NoaTutorialStep.connected ||
          !state.typingComplete) {
        return;
      }

      final btState = ref.read(bluetoothControllerProvider);
      if (btState.connectionState != BluetoothConnectionState.connected) {
        _connectedAutoAdvanceTimer = Timer(const Duration(seconds: 1), () {
          if (ref.mounted) {
            unawaited(_runConnectedStepAutoAdvanceAsync());
          }
        });
        return;
      }

      if (_isHaloCoachContext()) {
        if (!ref.mounted ||
            !state.isActive ||
            state.currentStep != NoaTutorialStep.connected) {
          return;
        }
        completeCurrentStep();
        return;
      }

      if (ref.read(settingsOverlayOpenProvider)) {
        await ref.read(settingsOverlayOpenProvider.notifier).close();
      }
      if (!ref.mounted ||
          !state.isActive ||
          state.currentStep != NoaTutorialStep.connected) {
        return;
      }

      completeCurrentStep();
    } finally {
      _connectedAutoAdvanceRunning = false;
    }
  }

  void completeCurrentStep() {
    final current = state.currentStep;
    if (current == null || !state.typingComplete || state.isNegativeMode) {
      return;
    }

    _advanceFrom(current);
  }

  void forceAdvance() {
    final current = state.currentStep;
    if (current == null || state.isNegativeMode) {
      return;
    }

    _advanceFrom(current);
  }

  void _advanceFrom(NoaTutorialStep current) {
    if (current == NoaTutorialStep.connected) {
      _cancelConnectedAutoAdvanceTimer();
    }
    if (current == NoaTutorialStep.modelDownload) {
      _cancelModelDownloadPollTimer();
    }
    final updated = {...state.completedSteps, current};
    if (current == NoaTutorialStep.haloCloseSettings && _isHaloCoachContext()) {
      _log.info(
        'Close Settings is user-driven — waiting for the sheet to be '
        'swiped down',
      );
      return;
    }
    final next = _nextStep(current);
    if (next == null &&
        current != NoaTutorialStep.genesis &&
        _isGenesisAlreadyCompleted()) {
      updated.add(NoaTutorialStep.genesis);
    }

    state = NoaTutorialState(
      currentStep: next,
      completedSteps: updated,
      isActive: next != null,
      typingComplete: false,
      hydrated: true,
      phase2ModelsEverReady:
          state.phase2ModelsEverReady ||
          current == NoaTutorialStep.modelDownload,
      uiMode: TutorialUiMode.main,
      overrideMessage: next == null ? null : _liveStepMessage(next),
    );
    _persistState();
    unawaited(_syncCompletedStepToServer(current));
    _scheduleModelDownloadAutoAdvanceIfNeeded();
    Future.microtask(_maybeAutoCompleteGenesisIfHatched);
  }

  void _maybeAutoCompleteGenesisIfHatched() {
    if (!ref.mounted) {
      return;
    }
    if (!state.isActive || state.currentStep != NoaTutorialStep.genesis) {
      return;
    }
    if (ref.read(chatOverlayNotifierProvider).v3State !=
        GenesisV3State.hatched) {
      return;
    }
    forceAdvance();
  }

  void _scheduleModelDownloadAutoAdvanceIfNeeded() {
    if (!state.isActive || state.currentStep != NoaTutorialStep.modelDownload) {
      _cancelModelDownloadPollTimer();
      return;
    }

    if (VasCapability.isPlatformSupported()) {
      ref.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
    }

    _ensureModelDownloadPollTimer();
    Future.microtask(() => unawaited(_tryModelDownloadAutoAdvanceAsync()));
  }

  void _ensureModelDownloadPollTimer() {
    if (_modelDownloadPollTimer != null) {
      return;
    }
    _modelDownloadPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!ref.mounted) {
        _cancelModelDownloadPollTimer();
        return;
      }
      unawaited(_tryModelDownloadAutoAdvanceAsync());
    });
  }

  void _cancelModelDownloadPollTimer() {
    _modelDownloadPollTimer?.cancel();
    _modelDownloadPollTimer = null;
  }

  void _checkModelDownloadFailure() {
    if (!state.isActive ||
        state.currentStep != NoaTutorialStep.modelDownload ||
        state.isNegativeMode) {
      return;
    }
    final device = ref.read(deviceControllerProvider).device;
    if (!VasCapability.isSupported(device)) {
      return;
    }
    final bt = ref.read(bluetoothStatusProvider);
    if (bt.progress < 1.0) {
      return;
    }
    final registry = ref.read(modelRegistryProvider);
    final anyFailed = kVasPhase2GateModelIds.any(
      (id) => registry[id]?.hasError ?? false,
    );
    if (anyFailed) {
      enterNegativeBranch(TutorialBranchKind.modelDownloadFailed);
    }
  }

  Future<void> _tryModelDownloadAutoAdvanceAsync() async {
    if (!ref.mounted) {
      return;
    }
    if (!state.isActive || state.currentStep != NoaTutorialStep.modelDownload) {
      return;
    }

    final device = ref.read(deviceControllerProvider).device;

    Future<void> closeSettingsIfOpen() async {
      if (ref.read(settingsOverlayOpenProvider)) {
        await ref.read(settingsOverlayOpenProvider.notifier).close();
      }
    }

    if (!VasCapability.isSupported(device)) {
      await closeSettingsIfOpen();
      if (!ref.mounted ||
          !state.isActive ||
          state.currentStep != NoaTutorialStep.modelDownload) {
        return;
      }
      forceAdvance();
      return;
    }

    if (!isTutorialVasModelsReady(ref)) {
      return;
    }

    await closeSettingsIfOpen();
    if (!ref.mounted ||
        !state.isActive ||
        state.currentStep != NoaTutorialStep.modelDownload) {
      return;
    }
    _cancelModelDownloadPollTimer();
    state = state.copyWith(phase2ModelsEverReady: true);
    forceAdvance();
  }

  void updateBleMessage(String message) {
    if (!state.isActive) {
      return;
    }
    final step = state.currentStep;
    if (step != NoaTutorialStep.scanConnect &&
        step != NoaTutorialStep.connectionCheck) {
      return;
    }
    if (state.overrideMessage == message) {
      return;
    }
    state = state.copyWith(overrideMessage: message, typingComplete: false);
  }

  /// Increments the persisted Halo connect fail counter (one per episode —
  /// repeated BLE callbacks while already on a failure branch do not stack).
  DateTime? _lastHaloConnectFailureAt;

  void recordHaloConnectFailure() {
    state = state.copyWith(
      haloConnectFailCount: state.haloConnectFailCountValue + 1,
    );
    _persistState();
    _log.info(
      'Halo connect failure #${state.haloConnectFailCountValue} recorded',
    );
  }

  void onConnectionFailed({
    TutorialBranchKind branch = TutorialBranchKind.connectionNotFound,
  }) {
    if (!state.isActive) {
      return;
    }
    if (state.currentStep == NoaTutorialStep.scanConnect ||
        state.currentStep == NoaTutorialStep.connectionCheck) {
      if (state.currentStep == NoaTutorialStep.scanConnect) {
        final updated = {...state.completedSteps, NoaTutorialStep.scanConnect};
        state = state.copyWith(
          currentStep: NoaTutorialStep.connectionCheck,
          completedSteps: updated,
          typingComplete: false,
          clearOverrideMessage: true,
        );
        _persistState();
      }
      // Every failed scan counts, including retries from inside Settings
      // while the branch is already showing — else the phone escape (needs
      // 2) never appears. Debounced: one scan can report failure twice.
      final now = DateTime.now();
      final last = _lastHaloConnectFailureAt;
      if (!state.isNegativeMode ||
          last == null ||
          now.difference(last) > const Duration(seconds: 2)) {
        _lastHaloConnectFailureAt = now;
        recordHaloConnectFailure();
      }
      enterNegativeBranch(branch);
    }
  }

  void onConnectionSucceeded() {
    if (!state.isActive) {
      return;
    }
    // Halo/Phone coach is journey-owned. Connection level (not edge) already
    // skips Scan when GATT is up — do not force the linear `connected` step.
    if (_isHaloCoachContext()) {
      if (state.isNegativeMode) {
        state = state.copyWith(
          uiMode: TutorialUiMode.main,
          clearBranchKind: true,
        );
      }
      if (state.haloConnectFailCountValue > 0) {
        state = state.copyWith(haloConnectFailCount: 0);
      }
      _persistState();
      return;
    }
    if (state.currentStep == NoaTutorialStep.scanConnect ||
        state.currentStep == NoaTutorialStep.connectionCheck) {
      if (state.isNegativeMode) {
        state = state.copyWith(
          uiMode: TutorialUiMode.main,
          clearBranchKind: true,
        );
      }
      // Successful connect resets the phone-escape failure streak.
      if (state.haloConnectFailCountValue > 0) {
        state = state.copyWith(haloConnectFailCount: 0);
      }
      if (!state.completedSteps.contains(NoaTutorialStep.scanConnect)) {
        final withScan = {
          ...state.completedSteps,
          NoaTutorialStep.scanConnect,
          NoaTutorialStep.connectionCheck,
        };
        state = state.copyWith(
          currentStep: NoaTutorialStep.connected,
          completedSteps: withScan,
          typingComplete: false,
          clearOverrideMessage: true,
        );
        _persistState();
        unawaited(_syncCompletedStepToServer(NoaTutorialStep.connectionCheck));
      } else if (state.currentStep != NoaTutorialStep.connected) {
        forceAdvance();
      }
    }
  }

  /// Profile flag — when true, skip the genesis tutorial bubble (user already hatched).
  /// Q1–Q4 already answered — setup must never reopen Genesis. Genesis now
  /// runs before setup, and the profile can lag the chat after Q4.
  bool _isGenesisAlreadyCompleted() {
    final profile = ref.read(profileProvider).value;
    if (profile?.isGenesisCompleted ?? false) {
      return true;
    }
    return OnboardingFlowGates.genesisReadyForHaloAsk(
      profile,
      chat: ref.read(chatOverlayNotifierProvider),
    );
  }

  NoaTutorialStep? _nextStep(NoaTutorialStep current) {
    if (current == NoaTutorialStep.haloPairMode) {
      // Yes already opens Settings — skip the "tap Halo" step.
      return NoaTutorialStep.scanConnect;
    }
    if (current == NoaTutorialStep.haloOpenSettings) {
      return NoaTutorialStep.scanConnect;
    }
    if (current == NoaTutorialStep.connected && _isHaloCoachContext()) {
      if (_haloNeedsSpeakerEnrollment()) {
        return NoaTutorialStep.haloSpeakerEnroll;
      }
      return NoaTutorialStep.haloCloseSettings;
    }
    if (current == NoaTutorialStep.haloSpeakerEnroll) {
      return NoaTutorialStep.haloCloseSettings;
    }
    if (current == NoaTutorialStep.haloCloseSettings) {
      return null;
    }
    final idx = kTutorialStepOrder.indexOf(current);
    if (idx < 0 || idx >= kTutorialStepOrder.length - 1) {
      return null;
    }
    var next = kTutorialStepOrder[idx + 1];
    if (current == NoaTutorialStep.connected) {
      final device = ref.read(deviceControllerProvider).device;
      if (!VasCapability.isSupported(device) &&
          next == NoaTutorialStep.modelDownload) {
        next = NoaTutorialStep.genesis;
      }
    }
    if (next == NoaTutorialStep.genesis && _isGenesisAlreadyCompleted()) {
      return null;
    }
    return next;
  }

  bool _haloNeedsSpeakerEnrollment() {
    if (!_speakerIdRequiredNow()) {
      return false;
    }
    if (ref.read(speakerEnrollmentGateProvider)) {
      return false;
    }
    return !ref.read(speakerIdNotifierProvider.notifier).isEnrolled;
  }

  /// Every voice session (hybrid + full) verifies the wake word with Speaker
  /// ID. A device with no voice path (Frame) skips the step.
  bool _speakerIdRequiredNow() {
    final device =
        ref.read(deviceControllerProvider).device ??
        ref.read(bluetoothControllerProvider).connectedDevice;
    return VasCapability.isSupported(device);
  }

  /// Bubble copy that follows live model / Settings state, or null for the
  /// step's static copy.
  String? _liveStepMessage(NoaTutorialStep step) {
    if (step == NoaTutorialStep.haloSpeakerEnroll) {
      return haloSpeakerEnrollMessage(
        voiceModelsReady: areSpeakerIdVoiceModelsReady(ref),
        modelFailed: hasSpeakerIdVoiceModelError(ref),
        settingsOpen: ref.read(settingsOverlayOpenProvider),
        avatarHatched: profileAwaitingGenesisNaming(
          ref.read(profileProvider).value,
        ),
      );
    }
    if (step == NoaTutorialStep.haloCloseSettings &&
        _waitingOnVisionDownload()) {
      return haloVisionDownloadWaitMessage(
        settingsOpen: ref.read(settingsOverlayOpenProvider),
      );
    }
    return null;
  }

  /// Halo setup after enrollment, vision models still downloading. The phone
  /// fallback never waits on vision.
  bool _waitingOnVisionDownload() {
    if (_haloFinishViaPhone || ref.read(glasslessModeNotifierProvider)) {
      return false;
    }
    return isHaloVisionDownloadPending(ref);
  }

  /// Sit-tight vs teach-voice copy while Speaker ID waits for models, and
  /// the vision-download wait on close-Settings after enrollment.
  void _syncHaloSpeakerEnrollCopy() {
    if (!ref.mounted) {
      return;
    }
    if (!state.isActive || state.isNegativeMode) {
      return;
    }
    final step = state.currentStep;
    if (step != NoaTutorialStep.haloSpeakerEnroll &&
        step != NoaTutorialStep.haloCloseSettings) {
      return;
    }
    final message = _liveStepMessage(step!);
    if (message == null) {
      // Vision landed with Settings still open: back to the plain close copy.
      // With Settings closed the journey finishes setup instead. The
      // phone-mode close copy is set elsewhere and stays.
      if (step == NoaTutorialStep.haloCloseSettings &&
          ref.read(settingsOverlayOpenProvider) &&
          state.overrideMessage != null &&
          !_haloFinishViaPhone &&
          !ref.read(glasslessModeNotifierProvider)) {
        state = state.copyWith(
          clearOverrideMessage: true,
          typingComplete: false,
        );
      }
      return;
    }
    if (state.overrideMessage == message) {
      return;
    }
    state = state.copyWith(overrideMessage: message, typingComplete: false);
  }

  /// BLE dropped mid voice-enrollment — rewind to Scan with reconnect copy
  /// instead of stalling silently. Counts toward the phone-mode escape.
  void onEnrollDisconnected() {
    if (!state.isActive ||
        state.currentStep != NoaTutorialStep.haloSpeakerEnroll) {
      return;
    }
    recordHaloConnectFailure();
    state = state.copyWith(
      currentStep: NoaTutorialStep.scanConnect,
      uiMode: TutorialUiMode.main,
      typingComplete: false,
      clearBranchKind: true,
      overrideMessage:
          'Halo disconnected while I was learning your voice. Wake it '
          '(tap the side button), keep it close, then tap Scan for Devices '
          'to reconnect.',
    );
    _persistState();
    _log.info('Enroll disconnect — rewound to scanConnect');
  }

  void onSpeakerEnrollmentSettled() {
    if (!state.isActive) {
      return;
    }
    if (state.currentStep != NoaTutorialStep.haloSpeakerEnroll) {
      return;
    }
    // Advance to close-settings and let the user close the sheet themselves.
    forceAdvance();
  }

  /// Connect models Speaker ID waits on — for the Settings download hint.
  bool voiceModelsReadyForEnroll() => areSpeakerIdVoiceModelsReady(ref);

  bool voiceModelLoadFailed() => hasSpeakerIdVoiceModelError(ref);

  /// Close-Settings after enrollment while the vision models still download.
  bool waitingOnVisionDownload() => _waitingOnVisionDownload();

  void onHaloSettingsClosed() {
    if (!state.isActive) {
      return;
    }
    if (state.currentStep == NoaTutorialStep.haloCloseSettings) {
      // Voice saved, vision still downloading: stay on this step. The
      // journey finishes setup as soon as the download lands.
      if (_waitingOnVisionDownload()) {
        _log.info(
          'Settings closed after enroll — waiting on vision download to '
          'finish setup',
        );
        _syncHaloSpeakerEnrollCopy();
        return;
      }
      final viaPhone =
          _haloFinishViaPhone || ref.read(glasslessModeNotifierProvider);
      unawaited(_finishHaloCoachOnboarding(switchToPhoneMode: viaPhone));
      return;
    }
    // Closed Settings too early (scan / connect / phone Start Voice) —
    // re-spotlight logo so the coach target can mount again.
    if (state.currentStep == NoaTutorialStep.scanConnect ||
        state.currentStep == NoaTutorialStep.connectionCheck ||
        state.currentStep == NoaTutorialStep.phoneStartSession) {
      retryHaloOpenSettingsFromDroppedSheet();
      return;
    }
    // Enrollment already saved — do not rewind. Journey advances to
    // close-Settings if the sheet is still open, or the map tour if not.
    if (state.currentStep == NoaTutorialStep.haloSpeakerEnroll) {
      final enrolled =
          ref.read(speakerEnrollmentGateProvider) ||
          ref.read(speakerEnrollmentSettledProvider);
      if (!enrolled) {
        // Stay on enroll — the bubble Open Settings button reopens the sheet.
        _syncHaloSpeakerEnrollCopy();
      }
    }
  }

  /// After a failed scan/pair, go back to Scan so the spotlight can re-show.
  void retryHaloScanFromNegativeBranch() {
    if (!state.isActive || !state.isNegativeMode) {
      return;
    }
    if (state.currentStep != NoaTutorialStep.scanConnect &&
        state.currentStep != NoaTutorialStep.connectionCheck) {
      return;
    }
    state = state.copyWith(
      currentStep: NoaTutorialStep.scanConnect,
      uiMode: TutorialUiMode.main,
      typingComplete: false,
      clearBranchKind: true,
      clearOverrideMessage: true,
    );
    _persistState();
  }

  void retryHaloOpenSettingsFromDroppedSheet() {
    if (!state.isActive) {
      return;
    }
    if (state.isNegativeMode) {
      state = state.copyWith(
        uiMode: TutorialUiMode.main,
        typingComplete: false,
        currentStep: NoaTutorialStep.haloOpenSettings,
        clearBranchKind: true,
        clearOverrideMessage: true,
      );
    } else {
      state = state.copyWith(
        currentStep: NoaTutorialStep.haloOpenSettings,
        typingComplete: false,
        clearOverrideMessage: true,
      );
    }
    _persistState();
  }

  Future<void> resetTutorial() async {
    _activated = false;
    final uid = ref.read(appStateManagerProvider).userId;
    if (uid != null && uid.isNotEmpty) {
      try {
        final bundle = await OnboardingProgressLocalStore.loadBundle(uid);
        await OnboardingProgressLocalStore.saveBundle(
          uid,
          bundle.copyWith(noaTutorial: NoaTutorialPersistSlice.fresh()),
        );
      } catch (e) {
        _log.warning('Failed to reset tutorial in bundle: $e');
      }
    }
    await _reloadForUserId(uid);
  }
}
