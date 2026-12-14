import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';

class OnboardingJourneyState {
  final bool hydrated;
  final OnboardingTrack track;
  final OnboardingJourneyStep step;
  final Set<OnboardingJourneyStep> skipped;
  final Map<OnboardingJourneyStep, int> attempts;
  final bool openSettingsCompleted;
  final int displayIndex;
  final int totalRequired;
  final bool offerSkip;
  final DateTime? stepEnteredAt;

  const OnboardingJourneyState({
    this.hydrated = false,
    this.track = OnboardingTrack.undecided,
    this.step = OnboardingJourneyStep.haveHalo,
    this.skipped = const {},
    this.attempts = const {},
    this.openSettingsCompleted = false,
    this.displayIndex = 1,
    this.totalRequired = 1,
    this.offerSkip = false,
    this.stepEnteredAt,
  });

  OnboardingJourneyState copyWith({
    bool? hydrated,
    OnboardingTrack? track,
    OnboardingJourneyStep? step,
    Set<OnboardingJourneyStep>? skipped,
    Map<OnboardingJourneyStep, int>? attempts,
    bool? openSettingsCompleted,
    int? displayIndex,
    int? totalRequired,
    bool? offerSkip,
    DateTime? stepEnteredAt,
    bool clearStepEnteredAt = false,
  }) {
    return OnboardingJourneyState(
      hydrated: hydrated ?? this.hydrated,
      track: track ?? this.track,
      step: step ?? this.step,
      skipped: skipped ?? this.skipped,
      attempts: attempts ?? this.attempts,
      openSettingsCompleted:
          openSettingsCompleted ?? this.openSettingsCompleted,
      displayIndex: displayIndex ?? this.displayIndex,
      totalRequired: totalRequired ?? this.totalRequired,
      offerSkip: offerSkip ?? this.offerSkip,
      stepEnteredAt: clearStepEnteredAt
          ? null
          : (stepEnteredAt ?? this.stepEnteredAt),
    );
  }

  String get progressLabel {
    if (totalRequired <= 0) {
      return '';
    }
    return '$displayIndex / $totalRequired';
  }
}
