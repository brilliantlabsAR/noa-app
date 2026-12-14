/// Halo vs Phone coach tracks. Undecided until the user answers Have-Halo.
enum OnboardingTrack { undecided, halo, phone }

/// Single journey catalog. Hardware steps map to [NoaTutorialStep]; the
/// shared tail maps to [PostTabInviteFlow]. Append-only.
enum OnboardingJourneyStep {
  haveHalo,
  openSettings,
  scanAndPair,
  connecting,
  speakerEnroll,
  phoneStartSession,
  closeSettings,
  localMap,
  pinchGlobal,
  globalSearch,
  pinchLocal,
  attributesSpotlight,
  miniSwipe,
  miniCoach,
  returnHome,
  done,
}

extension OnboardingJourneyStepX on OnboardingJourneyStep {
  /// Charge / hold / retry / YouTube recovery — never Skip-this-step.
  bool get isConnectionStep {
    return this == OnboardingJourneyStep.scanAndPair ||
        this == OnboardingJourneyStep.connecting;
  }

  /// After 2 failed attempts the journey may offer Skip-this-step.
  bool get isSkippable {
    if (isConnectionStep) {
      return false;
    }
    if (this == OnboardingJourneyStep.haveHalo) {
      return false;
    }
    if (this == OnboardingJourneyStep.done) {
      return false;
    }
    // Tap-to-continue map intro — a tap always works, so no stuck timers.
    if (this == OnboardingJourneyStep.localMap) {
      return false;
    }
    // Close-Settings is skippable after dwell fails — skip closes the sheet
    // so the map tour is not blocked with Settings still open.
    return true;
  }

  bool get isHardwareCoach {
    switch (this) {
      case OnboardingJourneyStep.haveHalo:
      case OnboardingJourneyStep.openSettings:
      case OnboardingJourneyStep.scanAndPair:
      case OnboardingJourneyStep.connecting:
      case OnboardingJourneyStep.speakerEnroll:
      case OnboardingJourneyStep.phoneStartSession:
      case OnboardingJourneyStep.closeSettings:
        return true;
      default:
        return false;
    }
  }

  bool get isSharedTour {
    switch (this) {
      case OnboardingJourneyStep.localMap:
      case OnboardingJourneyStep.pinchGlobal:
      case OnboardingJourneyStep.globalSearch:
      case OnboardingJourneyStep.pinchLocal:
      case OnboardingJourneyStep.attributesSpotlight:
      case OnboardingJourneyStep.miniSwipe:
      case OnboardingJourneyStep.miniCoach:
      case OnboardingJourneyStep.returnHome:
        return true;
      default:
        return false;
    }
  }
}

/// Pure output of [OnboardingJourneyResolver].
class JourneyResolveResult {
  const JourneyResolveResult({
    required this.step,
    required this.requiredSteps,
    required this.currentIndex,
  });

  final OnboardingJourneyStep step;
  final List<OnboardingJourneyStep> requiredSteps;

  /// 0-based index of [step] in [requiredSteps], or -1 if done.
  final int currentIndex;

  int get totalRequired => requiredSteps.length;

  /// 1-based progress (clamped).
  int get displayIndex {
    if (step == OnboardingJourneyStep.done || currentIndex < 0) {
      return totalRequired;
    }
    return currentIndex + 1;
  }

  bool get offersSkip => step.isSkippable;
}
