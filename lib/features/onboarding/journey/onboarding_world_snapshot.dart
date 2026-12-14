import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';

/// Facts the resolver reads. No providers, no side effects.
class OnboardingWorldSnapshot {
  const OnboardingWorldSnapshot({
    required this.track,
    required this.haloLinked,
    required this.haloConnecting,
    required this.settingsOpen,
    required this.openSettingsCompleted,
    required this.speakerEnrolled,
    required this.speakerIdRequired,
    required this.phoneSessionReady,
    required this.skippedSteps,
    required this.productTourDone,
    required this.miniCoachDone,
    required this.tourFlow,
    required this.heroAvatarVisible,
    this.hardwareCoachFinished = false,
    this.setupDone = false,
    this.visionDownloadPending = false,
  });

  final OnboardingTrack track;

  /// GATT is up (`BluetoothConnectionState.connected`). Level, not edge.
  final bool haloLinked;

  /// Scan / connecting / checking / uploading — still in the connect tunnel.
  final bool haloConnecting;

  final bool settingsOpen;
  final bool openSettingsCompleted;
  final bool speakerEnrolled;

  /// Full on-device voice only. Cloud / hybrid skip Speaker ID entirely.
  final bool speakerIdRequired;
  final bool phoneSessionReady;
  final Set<OnboardingJourneyStep> skippedSteps;

  final bool productTourDone;
  final bool miniCoachDone;
  final PostTabInviteFlow tourFlow;
  final bool heroAvatarVisible;

  /// Tutorial already called completeOnboarding — resolver may enter shared
  /// tour without re-finishing hardware.
  final bool hardwareCoachFinished;

  /// Setup coach fully done ([NoaTutorialState.isFullyDone]). A later Halo
  /// drop or LiveKit blip must not pull the journey back to hardware steps —
  /// tour SKIP would target an unskippable Scan step and do nothing.
  final bool setupDone;

  /// Halo full on-device: voice is set up but the vision models are still
  /// downloading. Setup holds on close-Settings until they land.
  final bool visionDownloadPending;

  bool isSkipped(OnboardingJourneyStep step) => skippedSteps.contains(step);
}
