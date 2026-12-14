import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';

/// Maps a hardware journey step onto the existing tutorial bubble step.
NoaTutorialStep? tutorialStepForJourney(OnboardingJourneyStep step) {
  return switch (step) {
    OnboardingJourneyStep.haveHalo => NoaTutorialStep.haloPairMode,
    OnboardingJourneyStep.openSettings => NoaTutorialStep.haloOpenSettings,
    OnboardingJourneyStep.scanAndPair => NoaTutorialStep.scanConnect,
    OnboardingJourneyStep.connecting => NoaTutorialStep.connectionCheck,
    OnboardingJourneyStep.speakerEnroll => NoaTutorialStep.haloSpeakerEnroll,
    OnboardingJourneyStep.phoneStartSession =>
      NoaTutorialStep.phoneStartSession,
    OnboardingJourneyStep.closeSettings => NoaTutorialStep.haloCloseSettings,
    _ => null,
  };
}
