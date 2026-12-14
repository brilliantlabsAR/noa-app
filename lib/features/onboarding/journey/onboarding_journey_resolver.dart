import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/journey/onboarding_world_snapshot.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';

/// Picks the single next required step from world facts.
///
/// Already-true predicates (Halo linked, enrolled, session ready, skipped)
/// drop that step from the remaining list so progress counts stay honest.
abstract final class OnboardingJourneyResolver {
  static JourneyResolveResult resolve(OnboardingWorldSnapshot snap) {
    if (snap.setupDone) {
      return _result(_nextSharedTour(snap), snap);
    }
    if (snap.track == OnboardingTrack.undecided) {
      if (_sharedTourOwnsJourney(snap)) {
        return _result(_nextSharedTour(snap), snap);
      }
      return _result(OnboardingJourneyStep.haveHalo, snap);
    }

    if (snap.track == OnboardingTrack.halo) {
      final hardware = _nextHaloHardware(snap);
      if (hardware != null) {
        return _result(hardware, snap);
      }
    } else {
      final hardware = _nextPhoneHardware(snap);
      if (hardware != null) {
        return _result(hardware, snap);
      }
    }

    return _result(_nextSharedTour(snap), snap);
  }

  static OnboardingJourneyStep? _nextHaloHardware(
    OnboardingWorldSnapshot snap,
  ) {
    if (_needsOpenSettings(snap)) {
      return OnboardingJourneyStep.openSettings;
    }
    if (!snap.haloLinked &&
        !snap.isSkipped(OnboardingJourneyStep.scanAndPair)) {
      if (snap.haloConnecting) {
        return OnboardingJourneyStep.connecting;
      }
      return OnboardingJourneyStep.scanAndPair;
    }
    if (!_speakerEnrollSatisfied(snap)) {
      if (_needsOpenSettings(snap)) {
        return OnboardingJourneyStep.openSettings;
      }
      return OnboardingJourneyStep.speakerEnroll;
    }
    // Voice is set up first; setup then waits here (Settings open or not)
    // until the vision download lands. Only while the setup coach is still
    // running, and Skip on this step ends the wait.
    final holdForVision =
        snap.visionDownloadPending &&
        !snap.hardwareCoachFinished &&
        !snap.isSkipped(OnboardingJourneyStep.closeSettings);
    if (snap.settingsOpen || holdForVision) {
      return OnboardingJourneyStep.closeSettings;
    }
    return null;
  }

  static OnboardingJourneyStep? _nextPhoneHardware(
    OnboardingWorldSnapshot snap,
  ) {
    if (_needsOpenSettings(snap)) {
      return OnboardingJourneyStep.openSettings;
    }
    if (!snap.phoneSessionReady &&
        !snap.isSkipped(OnboardingJourneyStep.phoneStartSession)) {
      return OnboardingJourneyStep.phoneStartSession;
    }
    if (!_speakerEnrollSatisfied(snap)) {
      return OnboardingJourneyStep.speakerEnroll;
    }
    if (snap.settingsOpen) {
      return OnboardingJourneyStep.closeSettings;
    }
    return null;
  }

  static bool _needsOpenSettings(OnboardingWorldSnapshot snap) {
    if (snap.openSettingsCompleted) {
      return false;
    }
    if (snap.settingsOpen) {
      return false;
    }
    return true;
  }

  /// Speaker ID only when this session actually uses it (full on-device).
  /// Cloud / hybrid: not a remaining step — Close Settings can come next.
  static bool _speakerEnrollSatisfied(OnboardingWorldSnapshot snap) {
    if (!snap.speakerIdRequired) {
      return true;
    }
    return snap.speakerEnrolled ||
        snap.isSkipped(OnboardingJourneyStep.speakerEnroll);
  }

  /// Close Settings after the last *required* hardware step.
  ///
  /// - Speaker ID required → after enroll (or skip).
  /// - No Speaker ID (cloud / hybrid) → immediately after connect / Start Voice.
  static bool _shouldRequireCloseSettings(OnboardingWorldSnapshot snap) {
    if (!snap.settingsOpen && snap.hardwareCoachFinished) {
      return false;
    }
    if (!_speakerEnrollSatisfied(snap)) {
      return false;
    }
    if (snap.track == OnboardingTrack.phone) {
      final sessionDone =
          snap.phoneSessionReady ||
          snap.isSkipped(OnboardingJourneyStep.phoneStartSession);
      if (!sessionDone) {
        return false;
      }
    }
    return true;
  }

  static OnboardingJourneyStep _nextSharedTour(OnboardingWorldSnapshot snap) {
    if (snap.productTourDone) {
      return OnboardingJourneyStep.done;
    }

    final flow = snap.tourFlow;
    if (flow == PostTabInviteFlow.idle ||
        flow == PostTabInviteFlow.postGenesisAwaitHome ||
        isTourIntroFlow(flow)) {
      if (!snap.isSkipped(OnboardingJourneyStep.localMap)) {
        return OnboardingJourneyStep.localMap;
      }
      return _afterLocalMap(snap);
    }
    if (flow == PostTabInviteFlow.postGenesisPinchGlobal) {
      if (!snap.isSkipped(OnboardingJourneyStep.pinchGlobal)) {
        return OnboardingJourneyStep.pinchGlobal;
      }
      return _afterPinchGlobal(snap);
    }
    if (flow == PostTabInviteFlow.postGenesisGlobalSearch ||
        flow == PostTabInviteFlow.postGenesisSearchDismiss) {
      if (!snap.isSkipped(OnboardingJourneyStep.globalSearch)) {
        return OnboardingJourneyStep.globalSearch;
      }
      return _afterSearch(snap);
    }
    if (flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch) {
      if (!snap.isSkipped(OnboardingJourneyStep.pinchLocal)) {
        return OnboardingJourneyStep.pinchLocal;
      }
      return _afterPinchLocal(snap);
    }
    if (flow == PostTabInviteFlow.postGenesisAttributes ||
        flow == PostTabInviteFlow.miniSwipeDialog ||
        flow == PostTabInviteFlow.miniAwaitSwipe) {
      if (!snap.isSkipped(OnboardingJourneyStep.miniSwipe)) {
        return OnboardingJourneyStep.miniSwipe;
      }
      if (!snap.isSkipped(OnboardingJourneyStep.miniCoach)) {
        return OnboardingJourneyStep.miniCoach;
      }
      return OnboardingJourneyStep.returnHome;
    }
    if (flow == PostTabInviteFlow.miniCoaching ||
        flow == PostTabInviteFlow.miniNodesIntro) {
      if (!snap.isSkipped(OnboardingJourneyStep.miniCoach)) {
        return OnboardingJourneyStep.miniCoach;
      }
      return OnboardingJourneyStep.returnHome;
    }
    if (flow == PostTabInviteFlow.postGenesisReturnHomeDialog ||
        flow == PostTabInviteFlow.postGenesisReturnHomeAwait) {
      if (!snap.isSkipped(OnboardingJourneyStep.returnHome)) {
        return OnboardingJourneyStep.returnHome;
      }
      return OnboardingJourneyStep.done;
    }
    return OnboardingJourneyStep.localMap;
  }

  static OnboardingJourneyStep _afterLocalMap(OnboardingWorldSnapshot snap) {
    if (!snap.isSkipped(OnboardingJourneyStep.pinchGlobal)) {
      return OnboardingJourneyStep.pinchGlobal;
    }
    return _afterPinchGlobal(snap);
  }

  static OnboardingJourneyStep _afterPinchGlobal(OnboardingWorldSnapshot snap) {
    if (!snap.isSkipped(OnboardingJourneyStep.globalSearch)) {
      return OnboardingJourneyStep.globalSearch;
    }
    return _afterSearch(snap);
  }

  static OnboardingJourneyStep _afterSearch(OnboardingWorldSnapshot snap) {
    if (!snap.isSkipped(OnboardingJourneyStep.pinchLocal)) {
      return OnboardingJourneyStep.pinchLocal;
    }
    return _afterPinchLocal(snap);
  }

  /// Back on Local — the embryo was already shown at the start of the tour,
  /// so MiniApps comes next.
  static OnboardingJourneyStep _afterPinchLocal(OnboardingWorldSnapshot snap) {
    if (!snap.miniCoachDone) {
      return OnboardingJourneyStep.miniSwipe;
    }
    return OnboardingJourneyStep.done;
  }

  static JourneyResolveResult _result(
    OnboardingJourneyStep step,
    OnboardingWorldSnapshot snap,
  ) {
    final required = requiredSteps(snap);
    final index = required.indexOf(step);
    return JourneyResolveResult(
      step: step,
      requiredSteps: required,
      currentIndex: index,
    );
  }

  /// Remaining required steps for the current track (facts already true are
  /// omitted so already-linked Halo does not count Scan).
  static List<OnboardingJourneyStep> requiredSteps(
    OnboardingWorldSnapshot snap,
  ) {
    if (snap.track == OnboardingTrack.undecided) {
      if (_sharedTourOwnsJourney(snap)) {
        return _requiredSharedTourSteps(snap);
      }
      return const [OnboardingJourneyStep.haveHalo];
    }

    final steps = <OnboardingJourneyStep>[OnboardingJourneyStep.haveHalo];

    final needsOpen =
        !snap.openSettingsCompleted &&
        !snap.settingsOpen &&
        !snap.isSkipped(OnboardingJourneyStep.openSettings);
    if (needsOpen) {
      steps.add(OnboardingJourneyStep.openSettings);
    }

    if (snap.track == OnboardingTrack.halo) {
      if (!snap.haloLinked &&
          !snap.isSkipped(OnboardingJourneyStep.scanAndPair)) {
        steps.add(OnboardingJourneyStep.scanAndPair);
      }
      if (!_speakerEnrollSatisfied(snap)) {
        steps.add(OnboardingJourneyStep.speakerEnroll);
      }
      if (_shouldRequireCloseSettings(snap)) {
        steps.add(OnboardingJourneyStep.closeSettings);
      }
    } else {
      if (!snap.phoneSessionReady &&
          !snap.isSkipped(OnboardingJourneyStep.phoneStartSession)) {
        steps.add(OnboardingJourneyStep.phoneStartSession);
      }
      if (!_speakerEnrollSatisfied(snap)) {
        steps.add(OnboardingJourneyStep.speakerEnroll);
      }
      if (_shouldRequireCloseSettings(snap)) {
        steps.add(OnboardingJourneyStep.closeSettings);
      }
    }

    _appendSharedTourSteps(steps, snap);
    return steps;
  }

  /// Returning onboarded users keep an undecided Have-Halo track, but the
  /// product tour can still be on screen — skip/dwell must follow that tour.
  static bool _sharedTourOwnsJourney(OnboardingWorldSnapshot snap) {
    return !snap.productTourDone && snap.tourFlow != PostTabInviteFlow.idle;
  }

  static List<OnboardingJourneyStep> _requiredSharedTourSteps(
    OnboardingWorldSnapshot snap,
  ) {
    final steps = <OnboardingJourneyStep>[];
    _appendSharedTourSteps(steps, snap);
    return steps;
  }

  static void _appendSharedTourSteps(
    List<OnboardingJourneyStep> steps,
    OnboardingWorldSnapshot snap,
  ) {
    if (snap.productTourDone) {
      return;
    }
    if (!snap.isSkipped(OnboardingJourneyStep.localMap)) {
      steps.add(OnboardingJourneyStep.localMap);
    }
    if (!snap.isSkipped(OnboardingJourneyStep.pinchGlobal)) {
      steps.add(OnboardingJourneyStep.pinchGlobal);
    }
    if (!snap.isSkipped(OnboardingJourneyStep.globalSearch)) {
      steps.add(OnboardingJourneyStep.globalSearch);
    }
    if (!snap.isSkipped(OnboardingJourneyStep.pinchLocal)) {
      steps.add(OnboardingJourneyStep.pinchLocal);
    }
    if (!snap.miniCoachDone) {
      steps.add(OnboardingJourneyStep.miniSwipe);
      steps.add(OnboardingJourneyStep.miniCoach);
      steps.add(OnboardingJourneyStep.returnHome);
    }
  }
}
