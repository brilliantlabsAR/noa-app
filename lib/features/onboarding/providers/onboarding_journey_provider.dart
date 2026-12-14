import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_mapping.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_resolver.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_state.dart';
import 'package:noa/features/onboarding/journey/onboarding_stuck_policy.dart';
import 'package:noa/features/onboarding/journey/onboarding_world_snapshot.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_local_store.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/providers/vision_setup_wait_provider.dart';
import 'package:noa/features/onboarding/services/home_coach_mark_service.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/features/onboarding/utils/tutorial_vas_models_ready.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'onboarding_journey_provider.g.dart';

final _log = Logger('OnboardingJourney');

/// Central onboarding owner. Presenters (tutorial bubble, Settings coaches,
/// map tour) follow [OnboardingJourneyState.step]; they do not pick the next
/// step themselves.
@Riverpod(keepAlive: true)
class OnboardingJourney extends _$OnboardingJourney {
  Timer? _dwellTimer;
  Timer? _helpTimer;
  bool _resolving = false;
  bool _hardwareFinishDispatched = false;
  bool _visionDownloadPending = false;
  Timer? _visionWaitCapTimer;
  Timer? _visionRecheckTimer;

  /// Longest setup holds after enrollment for the vision download. A slow
  /// download only means a longer wait; a stalled one (no error) must not
  /// keep the user in setup forever.
  static const Duration _visionWaitCap = Duration(minutes: 15);
  static const Duration _visionRecheckEvery = Duration(seconds: 20);

  @override
  OnboardingJourneyState build() {
    ref.onDispose(() {
      _dwellTimer?.cancel();
      _helpTimer?.cancel();
      _visionWaitCapTimer?.cancel();
      _visionRecheckTimer?.cancel();
    });

    ref.listen<String?>(appStateManagerProvider.select((s) => s.userId), (
      previous,
      next,
    ) {
      if (previous == next) {
        return;
      }
      unawaited(_reloadForUserId(next));
    });

    ref.listen(
      bluetoothControllerProvider.select((s) => s.connectionState),
      (_, _) => _reResolve(),
    );
    ref.listen<bool>(settingsOverlayOpenProvider, (prev, next) {
      if (next &&
          !state.openSettingsCompleted &&
          state.track != OnboardingTrack.undecided) {
        state = state.copyWith(openSettingsCompleted: true);
      }
      _reResolve();
    });
    ref.listen(speakerEnrollmentSettledProvider, (_, _) => _reResolve());
    ref.listen(speakerEnrollmentGateProvider, (_, _) => _reResolve());
    ref.listen(speakerIdEnrollmentEpochProvider, (_, _) => _reResolve());
    ref.listen(voiceSessionModeProvider, (_, _) => _reResolve());
    ref.listen(
      deviceControllerProvider.select((s) => s.device),
      (_, _) => _reResolve(),
    );
    ref.listen(liveKitRoomStatusProvider, (_, _) => _reResolve());
    // Registry ticks on every download progress update: re-resolve only when
    // the vision download wait actually starts or ends.
    ref.listen(
      modelRegistryProvider,
      (_, _) => _onVisionDownloadMaybeChanged(),
    );
    ref.listen(
      modelPrefetchCheckpointRevisionProvider,
      (_, _) => _onVisionDownloadMaybeChanged(),
    );
    // Connect marks the last vision model on disk after its final registry
    // update; the end of connect vision prep re-checks once more.
    ref.listen(
      imageSceneGateServiceProvider.select((s) => s.preparingForConnect),
      (_, _) => _onVisionDownloadMaybeChanged(),
    );
    ref.listen(
      postTabWalkthroughProvider.select((s) => s.flow),
      (_, _) => _reResolve(),
    );
    ref.listen(heroAvatarLayerVisibleProvider, (_, _) => _reResolve());
    ref.listen(
      noaTutorialProvider.select(
        (s) => (s.isActive, s.currentStep, s.isFullyDone),
      ),
      (_, _) => _reResolve(),
    );
    ref.listen<bool>(glasslessModeNotifierProvider, (prev, next) {
      if (!state.hydrated || state.track == OnboardingTrack.undecided) {
        return;
      }
      if (next && state.track == OnboardingTrack.halo) {
        state = state.copyWith(track: OnboardingTrack.phone);
        _persist();
      } else if (!next && state.track == OnboardingTrack.phone) {
        state = state.copyWith(track: OnboardingTrack.halo);
        _persist();
      }
      _reResolve();
    });

    Future.microtask(() {
      final uid = ref.read(appStateManagerProvider).userId;
      unawaited(_reloadForUserId(uid));
    });

    return const OnboardingJourneyState();
  }

  Future<void> chooseTrack(
    OnboardingTrack track, {
    bool settingsWillOpen = false,
  }) async {
    if (track == OnboardingTrack.undecided) {
      return;
    }
    final settingsOpen =
        settingsWillOpen || ref.read(settingsOverlayOpenProvider);
    state = state.copyWith(
      track: track,
      openSettingsCompleted: settingsOpen || state.openSettingsCompleted,
    );
    _persist();
    _reResolve();
  }

  void recordFailedAttempt() {
    final step = state.step;
    if (!step.isSkippable) {
      return;
    }
    final next = Map<OnboardingJourneyStep, int>.from(state.attempts);
    next[step] = (next[step] ?? 0) + 1;
    final attempts = next[step]!;
    final offer = OnboardingStuckPolicy.offersSkipThisStep(
      step: step,
      failedAttempts: attempts,
    );
    state = state.copyWith(attempts: next, offerSkip: offer);
    _persist();
    _syncTutorialSkipOffer(offer);
    _log.info('Journey fail $step attempts=$attempts offerSkip=$offer');
  }

  void skipCurrentStep() {
    final step = state.step;
    if (!step.isSkippable) {
      _log.info('Skip ignored — $step is not skippable');
      return;
    }
    if (step == OnboardingJourneyStep.speakerEnroll) {
      if (_speakerAlreadyEnrolled()) {
        ref.read(speakerEnrollmentGateProvider.notifier).completeEnrollment();
        _reResolve();
        return;
      }
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    }
    if (step == OnboardingJourneyStep.closeSettings) {
      // Must not leave Settings open — that keeps the shell locked.
      unawaited(ref.read(settingsOverlayOpenProvider.notifier).close());
    }
    if (step.isSharedTour) {
      HomeCoachMarkService.dismissActiveSwipeHint();
      HomeCoachMarkService.dismissActiveCoach();
      ref.read(postTabWalkthroughProvider.notifier).skipSharedTourStep(step);
    }
    final skipped = {...state.skipped, step};
    state = state.copyWith(skipped: skipped, offerSkip: false);
    _persist();
    _reResolve();
  }

  Future<void> _reloadForUserId(String? userId) async {
    _hardwareFinishDispatched = false;
    _visionWaitCapTimer?.cancel();
    _visionWaitCapTimer = null;
    _visionRecheckTimer?.cancel();
    _visionRecheckTimer = null;
    ref.read(visionSetupWaitGaveUpProvider.notifier).set(false);
    if (!ref.mounted) {
      return;
    }
    if (userId == null || userId.isEmpty) {
      state = const OnboardingJourneyState(hydrated: true);
      return;
    }
    try {
      final bundle = await OnboardingProgressLocalStore.loadBundle(userId);
      if (!ref.mounted) {
        return;
      }
      final slice = bundle.journey;
      state = OnboardingJourneyState(
        hydrated: true,
        track: _trackFromName(slice.track),
        step: _stepFromName(slice.step),
        skipped: slice.skipped.map(_stepFromName).toSet(),
        attempts: {
          for (final e in slice.attempts.entries) _stepFromName(e.key): e.value,
        },
        openSettingsCompleted: slice.openSettingsCompleted,
      );
      _reResolve();
      // Same step as before the relaunch → _reResolve did not arm the stuck
      // timers; without this "Skip this step" never appears again.
      _armDwell(state.step);
    } catch (e, st) {
      _log.warning('Failed to hydrate journey: $e\n$st');
      state = const OnboardingJourneyState(hydrated: true);
    }
  }

  void _reResolve() {
    if (!ref.mounted || !state.hydrated || _resolving) {
      return;
    }
    _resolving = true;
    try {
      final tutorial = ref.read(noaTutorialProvider);
      if (tutorial.hydrated &&
          tutorial.isFullyDone &&
          state.track == OnboardingTrack.undecided) {
        final walkthrough = ref.read(postTabWalkthroughProvider);
        final tourOwnsJourney =
            !walkthrough.isProductTourDone &&
            walkthrough.flow != PostTabInviteFlow.idle;
        if (!tourOwnsJourney) {
          _dwellTimer?.cancel();
          _helpTimer?.cancel();
          if (state.step != OnboardingJourneyStep.done) {
            state = state.copyWith(
              step: OnboardingJourneyStep.done,
              offerSkip: false,
              displayIndex: 1,
              totalRequired: 1,
            );
          }
          return;
        }
      }
      final resolved = OnboardingJourneyResolver.resolve(_snapshot());
      final stepChanged = resolved.step != state.step;
      final attempts = state.attempts[resolved.step] ?? 0;
      final offer = OnboardingStuckPolicy.offersSkipThisStep(
        step: resolved.step,
        failedAttempts: attempts,
      );
      state = state.copyWith(
        step: resolved.step,
        displayIndex: resolved.displayIndex,
        totalRequired: resolved.totalRequired,
        offerSkip: offer,
        stepEnteredAt: stepChanged ? DateTime.now() : state.stepEnteredAt,
      );
      if (stepChanged) {
        _armDwell(resolved.step);
        _persist();
        _log.info(
          'Journey → ${resolved.step.name} '
          '${resolved.displayIndex}/${resolved.totalRequired}',
        );
      }
      _syncVisionWaitCap(resolved.step);
      _syncPresenters(resolved, offerSkip: offer);
    } finally {
      _resolving = false;
    }
  }

  /// Arms the wait cap only while setup actually holds on the vision
  /// download (close-Settings after enrollment), not while it downloads
  /// earlier in the background.
  void _syncVisionWaitCap(OnboardingJourneyStep step) {
    final holding =
        step == OnboardingJourneyStep.closeSettings && _visionDownloadPending;
    if (!holding) {
      _visionWaitCapTimer?.cancel();
      _visionWaitCapTimer = null;
      _visionRecheckTimer?.cancel();
      _visionRecheckTimer = null;
      return;
    }
    // Some disk-done marks land after the last registry / checkpoint event,
    // so re-check now and then while holding instead of trusting events only.
    _visionRecheckTimer ??= Timer.periodic(_visionRecheckEvery, (_) {
      if (ref.mounted) {
        _onVisionDownloadMaybeChanged();
      }
    });
    if (_visionWaitCapTimer != null) {
      return;
    }
    _visionWaitCapTimer = Timer(_visionWaitCap, () {
      _visionWaitCapTimer = null;
      if (!ref.mounted) {
        return;
      }
      if (isHaloVisionDownloadIncomplete(ref)) {
        _log.warning(
          'Vision download still incomplete after '
          '${_visionWaitCap.inMinutes} min — finishing setup; vision keeps '
          'loading in the background',
        );
        ref.read(visionSetupWaitGaveUpProvider.notifier).set(true);
      }
      _onVisionDownloadMaybeChanged();
    });
  }

  OnboardingWorldSnapshot _snapshot() {
    final btState = ref.read(bluetoothControllerProvider);
    final bt = btState.connectionState;
    // A scan started while Halo is still linked keeps the device handle:
    // that is linked, not connecting.
    final scanWhileLinked =
        bt == BluetoothConnectionState.scanning &&
        btState.connectedDevice != null;
    final lk = ref.read(liveKitRoomStatusProvider);
    final glassless = ref.read(glasslessModeNotifierProvider);
    final walkthrough = ref.read(postTabWalkthroughProvider);
    final tutorial = ref.read(noaTutorialProvider);
    return OnboardingWorldSnapshot(
      track: state.track,
      haloLinked: bt == BluetoothConnectionState.connected || scanWhileLinked,
      haloConnecting:
          !scanWhileLinked &&
          (bt == BluetoothConnectionState.connecting ||
              bt == BluetoothConnectionState.checking ||
              bt == BluetoothConnectionState.uploading ||
              bt == BluetoothConnectionState.scanning),
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      openSettingsCompleted: state.openSettingsCompleted,
      speakerEnrolled: _speakerEnrollmentComplete(),
      speakerIdRequired: _speakerIdRequiredNow(),
      phoneSessionReady: glassless && lk == RoomConnectionStatus.connected,
      skippedSteps: state.skipped,
      productTourDone: walkthrough.isProductTourDone,
      miniCoachDone: walkthrough.miniCoachDone,
      tourFlow: walkthrough.flow,
      heroAvatarVisible: ref.read(heroAvatarLayerVisibleProvider),
      hardwareCoachFinished: !tutorial.isActive && tutorial.hydrated,
      setupDone: tutorial.hydrated && tutorial.isFullyDone,
      visionDownloadPending: _visionDownloadPending =
          isHaloVisionDownloadPending(ref),
    );
  }

  void _onVisionDownloadMaybeChanged() {
    final pending = isHaloVisionDownloadPending(ref);
    if (pending == _visionDownloadPending) {
      return;
    }
    _visionDownloadPending = pending;
    _log.info('Vision download pending=$pending');
    _reResolve();
  }

  bool _speakerIdRequiredNow() {
    final device =
        ref.read(deviceControllerProvider).device ??
        ref.read(bluetoothControllerProvider).connectedDevice;
    return VasCapability.isSupported(device);
  }

  bool _speakerEnrollmentComplete() {
    if (!_speakerIdRequiredNow()) {
      return true;
    }
    return ref.read(speakerEnrollmentGateProvider) ||
        ref.read(speakerIdNotifierProvider.notifier).isEnrolled;
  }

  bool _speakerAlreadyEnrolled() {
    return _speakerEnrollmentComplete();
  }

  void _syncPresenters(
    JourneyResolveResult resolved, {
    required bool offerSkip,
  }) {
    final tutorialStep = tutorialStepForJourney(resolved.step);
    if (tutorialStep != null) {
      ref
          .read(noaTutorialProvider.notifier)
          .adoptJourneyStep(tutorialStep, offerSkip: offerSkip);
      return;
    }
    if (resolved.step.isSharedTour ||
        resolved.step == OnboardingJourneyStep.done) {
      _finishHardwareIfNeeded();
    }
  }

  void _finishHardwareIfNeeded() {
    if (_hardwareFinishDispatched) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.isActive) {
      return;
    }
    _hardwareFinishDispatched = true;
    unawaited(
      ref.read(noaTutorialProvider.notifier).finishHardwareCoachFromJourney(),
    );
  }

  void _syncTutorialSkipOffer(bool offer) {
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.isActive) {
      return;
    }
    if (tutorial.offerSkipThisStep == offer) {
      return;
    }
    ref
        .read(noaTutorialProvider.notifier)
        .adoptJourneyStep(
          tutorial.currentStep ?? NoaTutorialStep.haloPairMode,
          offerSkip: offer,
        );
  }

  void _armDwell(OnboardingJourneyStep step) {
    _dwellTimer?.cancel();
    _helpTimer?.cancel();
    if (!step.isSkippable) {
      return;
    }
    _helpTimer = Timer(OnboardingStuckPolicy.dwellHelp, () {
      if (!ref.mounted || state.step != step) {
        return;
      }
      if (_waitingOnVoiceModels(step)) {
        _armDwell(step);
        return;
      }
      recordFailedAttempt();
    });
    _dwellTimer = Timer(OnboardingStuckPolicy.dwellFail, () {
      if (!ref.mounted || state.step != step) {
        return;
      }
      if (_waitingOnVoiceModels(step)) {
        _armDwell(step);
        return;
      }
      recordFailedAttempt();
    });
  }

  /// Voice enrollment still on "Sit tight — downloading": waiting on model
  /// downloads is not a failed attempt, so Skip (which would leave voice
  /// blocked) is not offered until the user can actually enroll.
  /// A failed download is not waiting: the stuck timers count again so Skip
  /// shows instead of the step hanging forever. Close-Settings while the
  /// vision download finishes after enrollment is waiting too.
  bool _waitingOnVoiceModels(OnboardingJourneyStep step) {
    if (step == OnboardingJourneyStep.closeSettings) {
      return isHaloVisionDownloadPending(ref);
    }
    return step == OnboardingJourneyStep.speakerEnroll &&
        !areSpeakerIdVoiceModelsReady(ref) &&
        !hasSpeakerIdVoiceModelError(ref);
  }

  void _persist() {
    final uid = ref.read(appStateManagerProvider).userId;
    if (uid == null || uid.isEmpty) {
      return;
    }
    unawaited(
      OnboardingProgressLocalStore.saveJourneySlice(
        uid,
        OnboardingJourneyPersistSlice(
          track: state.track.name,
          step: state.step.name,
          skipped: state.skipped.map((s) => s.name).toList(),
          attempts: {
            for (final e in state.attempts.entries) e.key.name: e.value,
          },
          openSettingsCompleted: state.openSettingsCompleted,
        ),
      ),
    );
  }
}

OnboardingTrack _trackFromName(String raw) {
  return OnboardingTrack.values.firstWhere(
    (t) => t.name == raw,
    orElse: () => OnboardingTrack.undecided,
  );
}

OnboardingJourneyStep _stepFromName(String raw) {
  return OnboardingJourneyStep.values.firstWhere(
    (s) => s.name == raw,
    orElse: () => OnboardingJourneyStep.haveHalo,
  );
}
