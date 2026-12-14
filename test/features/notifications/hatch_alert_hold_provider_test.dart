import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/notifications/providers/hatch_alert_hold_provider.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_state.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';

class _FixedJourney extends OnboardingJourney {
  _FixedJourney(this._state);

  final OnboardingJourneyState _state;

  @override
  OnboardingJourneyState build() => _state;
}

bool _hold({
  bool enrollCardUp = false,
  bool hydrated = true,
  OnboardingJourneyStep step = OnboardingJourneyStep.done,
}) {
  final container = ProviderContainer(
    overrides: [
      isSpeakerEnrollmentBlockingProvider.overrideWithValue(enrollCardUp),
      onboardingJourneyProvider.overrideWith(
        () => _FixedJourney(
          OnboardingJourneyState(hydrated: hydrated, step: step),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container.read(hatchAlertHoldProvider);
}

void main() {
  test('held while the voice enrollment card is up', () {
    expect(_hold(enrollCardUp: true), isTrue);
  });

  test('held through first-run setup, vision wait included', () {
    for (final step in [
      OnboardingJourneyStep.haveHalo,
      OnboardingJourneyStep.openSettings,
      OnboardingJourneyStep.scanAndPair,
      OnboardingJourneyStep.connecting,
      OnboardingJourneyStep.speakerEnroll,
      OnboardingJourneyStep.phoneStartSession,
      OnboardingJourneyStep.closeSettings,
    ]) {
      expect(_hold(step: step), isTrue, reason: step.name);
    }
  });

  test('not held once setup is over', () {
    for (final step in [
      OnboardingJourneyStep.localMap,
      OnboardingJourneyStep.done,
    ]) {
      expect(_hold(step: step), isFalse, reason: step.name);
    }
  });

  test('not held before the journey has loaded', () {
    expect(
      _hold(hydrated: false, step: OnboardingJourneyStep.speakerEnroll),
      isFalse,
    );
  });
}
