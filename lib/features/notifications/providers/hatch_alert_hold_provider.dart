import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';

/// First-run Halo / phone setup, from "Do you have Halo?" until Settings
/// closes after the vision download wait.
const _setupSteps = {
  OnboardingJourneyStep.haveHalo,
  OnboardingJourneyStep.openSettings,
  OnboardingJourneyStep.scanAndPair,
  OnboardingJourneyStep.connecting,
  OnboardingJourneyStep.speakerEnroll,
  OnboardingJourneyStep.phoneStartSession,
  OnboardingJourneyStep.closeSettings,
};

/// True while first-run setup runs, or the enrollment card is up. The
/// "avatar has hatched" alert is dropped meanwhile: tapping it opens the
/// hatch and pulls the user out of setup, and the hatch plays on its own
/// once setup ends.
final hatchAlertHoldProvider = Provider<bool>((ref) {
  if (ref.watch(isSpeakerEnrollmentBlockingProvider)) {
    return true;
  }
  final journey = ref.watch(onboardingJourneyProvider);
  if (!journey.hydrated) {
    return false;
  }
  return _setupSteps.contains(journey.step);
});
