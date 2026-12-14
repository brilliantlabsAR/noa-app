import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';

/// Stuck help for skippable steps. Connection recovery stays in the tutorial
/// negative branches (charge / hold / YouTube / phone escape).
abstract final class OnboardingStuckPolicy {
  static const int failedAttemptsBeforeSkip = 2;

  /// Show a retry hint after sitting on a gesture step this long.
  static const Duration dwellHelp = Duration(seconds: 25);

  /// A dwell timeout counts as one failed attempt for gesture steps.
  static const Duration dwellFail = Duration(seconds: 45);

  static bool offersSkipThisStep({
    required OnboardingJourneyStep step,
    required int failedAttempts,
  }) {
    if (!step.isSkippable) {
      return false;
    }
    if (step == OnboardingJourneyStep.pinchGlobal ||
        step == OnboardingJourneyStep.pinchLocal) {
      return false;
    }
    return failedAttempts >= failedAttemptsBeforeSkip;
  }
}
