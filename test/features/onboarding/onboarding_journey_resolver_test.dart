import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_resolver.dart';
import 'package:noa/features/onboarding/journey/onboarding_stuck_policy.dart';
import 'package:noa/features/onboarding/journey/onboarding_world_snapshot.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';

OnboardingWorldSnapshot _snap({
  OnboardingTrack track = OnboardingTrack.undecided,
  bool haloLinked = false,
  bool haloConnecting = false,
  bool settingsOpen = false,
  bool openSettingsCompleted = false,
  bool speakerEnrolled = false,
  bool speakerIdRequired = true,
  bool phoneSessionReady = false,
  Set<OnboardingJourneyStep> skipped = const {},
  bool productTourDone = false,
  bool miniCoachDone = false,
  PostTabInviteFlow tourFlow = PostTabInviteFlow.idle,
  bool heroAvatarVisible = true,
  bool hardwareCoachFinished = false,
  bool setupDone = false,
  bool visionDownloadPending = false,
}) {
  return OnboardingWorldSnapshot(
    track: track,
    haloLinked: haloLinked,
    haloConnecting: haloConnecting,
    settingsOpen: settingsOpen,
    openSettingsCompleted: openSettingsCompleted,
    speakerEnrolled: speakerEnrolled,
    speakerIdRequired: speakerIdRequired,
    phoneSessionReady: phoneSessionReady,
    skippedSteps: skipped,
    productTourDone: productTourDone,
    miniCoachDone: miniCoachDone,
    tourFlow: tourFlow,
    heroAvatarVisible: heroAvatarVisible,
    hardwareCoachFinished: hardwareCoachFinished,
    setupDone: setupDone,
    visionDownloadPending: visionDownloadPending,
  );
}

void main() {
  group('OnboardingJourneyResolver', () {
    test('fresh account: the page tour owns the journey before setup', () {
      for (final flow in kTourIntroFlows) {
        final result = OnboardingJourneyResolver.resolve(_snap(tourFlow: flow));
        expect(result.step, OnboardingJourneyStep.localMap, reason: '$flow');
        // Tap steps never arm stuck timers or offer Skip-this-step.
        expect(result.step.isSkippable, isFalse);
      }
    });

    test('skipping pinch-back goes straight to the MiniApps swipe', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          tourFlow: PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
          skipped: {OnboardingJourneyStep.pinchLocal},
        ),
      );
      expect(result.step, OnboardingJourneyStep.miniSwipe);
      expect(
        result.requiredSteps,
        isNot(contains(OnboardingJourneyStep.attributesSpotlight)),
      );
    });

    test('building-blocks sheet counts as the MiniApps coach step', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(tourFlow: PostTabInviteFlow.miniNodesIntro),
      );
      expect(result.step, OnboardingJourneyStep.miniCoach);
    });

    test('swipe and coach both skipped → back Home, never a dead step', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          tourFlow: PostTabInviteFlow.miniSwipeDialog,
          skipped: {
            OnboardingJourneyStep.miniSwipe,
            OnboardingJourneyStep.miniCoach,
          },
        ),
      );
      expect(result.step, OnboardingJourneyStep.returnHome);
    });

    test('tour done before setup: the journey asks Halo or phone', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          productTourDone: true,
          miniCoachDone: true,
          tourFlow: PostTabInviteFlow.attributesAwaitHome,
        ),
      );
      expect(result.step, OnboardingJourneyStep.haveHalo);
    });

    test('after setup, a Halo drop does not pull the journey back to Scan', () {
      // Tour SKIP targets the journey step — Scan is unskippable, so a
      // hardware step here left SKIP doing nothing.
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: false,
          setupDone: true,
          tourFlow: PostTabInviteFlow.postGenesisPinchGlobal,
        ),
      );
      expect(result.step, OnboardingJourneyStep.pinchGlobal);
    });

    test('after setup on phone, a LiveKit drop keeps the tour step', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.phone,
          phoneSessionReady: false,
          setupDone: true,
          tourFlow: PostTabInviteFlow.miniSwipeDialog,
        ),
      );
      expect(result.step, OnboardingJourneyStep.miniSwipe);
    });

    test(
      'undecided always asks Have-Halo (ignores leftover phone mode facts)',
      () {
        final result = OnboardingJourneyResolver.resolve(
          _snap(phoneSessionReady: true, haloLinked: true),
        );
        expect(result.step, OnboardingJourneyStep.haveHalo);
      },
    );

    test(
      'undecided still tracks pinch-global when the page tour is showing',
      () {
        final result = OnboardingJourneyResolver.resolve(
          _snap(
            hardwareCoachFinished: true,
            tourFlow: PostTabInviteFlow.postGenesisPinchGlobal,
          ),
        );
        expect(result.step, OnboardingJourneyStep.pinchGlobal);
      },
    );

    test('already-linked Halo skips scan and goes to enroll', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          settingsOpen: true,
          openSettingsCompleted: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.speakerEnroll);
      expect(
        result.requiredSteps,
        isNot(contains(OnboardingJourneyStep.scanAndPair)),
      );
      expect(
        result.requiredSteps,
        isNot(contains(OnboardingJourneyStep.closeSettings)),
      );
    });

    test(
      'cloud/hybrid (no Speaker ID) closes Settings right after connect',
      () {
        final result = OnboardingJourneyResolver.resolve(
          _snap(
            track: OnboardingTrack.halo,
            haloLinked: true,
            settingsOpen: true,
            openSettingsCompleted: true,
            speakerIdRequired: false,
            speakerEnrolled: false,
          ),
        );
        expect(result.step, OnboardingJourneyStep.closeSettings);
        expect(
          result.requiredSteps,
          isNot(contains(OnboardingJourneyStep.speakerEnroll)),
        );
      },
    );

    test('Phone without Speaker ID closes Settings after Start Voice', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.phone,
          settingsOpen: true,
          openSettingsCompleted: true,
          phoneSessionReady: true,
          speakerIdRequired: false,
        ),
      );
      expect(result.step, OnboardingJourneyStep.closeSettings);
      expect(
        result.requiredSteps,
        isNot(contains(OnboardingJourneyStep.speakerEnroll)),
      );
    });

    test('already-linked and enrolled goes to close Settings', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          speakerEnrolled: true,
          settingsOpen: true,
          openSettingsCompleted: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.closeSettings);
    });

    test('Halo: enrolled but vision still downloading holds setup', () {
      for (final settingsOpen in [true, false]) {
        final result = OnboardingJourneyResolver.resolve(
          _snap(
            track: OnboardingTrack.halo,
            haloLinked: true,
            speakerEnrolled: true,
            settingsOpen: settingsOpen,
            openSettingsCompleted: true,
            visionDownloadPending: true,
          ),
        );
        expect(
          result.step,
          OnboardingJourneyStep.closeSettings,
          reason: 'settingsOpen=$settingsOpen',
        );
      }
    });

    test('Halo: vision landed with Settings closed leaves setup', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          productTourDone: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.done);
    });

    test('Halo: vision wait ends on Skip or once the coach finished', () {
      final skipped = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          visionDownloadPending: true,
          skipped: {OnboardingJourneyStep.closeSettings},
          productTourDone: true,
        ),
      );
      expect(skipped.step, OnboardingJourneyStep.done);

      final coachFinished = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          visionDownloadPending: true,
          hardwareCoachFinished: true,
          productTourDone: true,
        ),
      );
      expect(coachFinished.step, OnboardingJourneyStep.done);
    });

    test('Halo: vision download never blocks voice enrollment', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          settingsOpen: true,
          openSettingsCompleted: true,
          visionDownloadPending: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.speakerEnroll);
    });

    test('connecting is a connection step, not skippable', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloConnecting: true,
          settingsOpen: true,
          openSettingsCompleted: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.connecting);
      expect(result.step.isConnectionStep, isTrue);
      expect(result.step.isSkippable, isFalse);
    });

    test('scan is never skippable via Skip-this-step', () {
      expect(OnboardingJourneyStep.scanAndPair.isSkippable, isFalse);
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.scanAndPair,
          failedAttempts: 8,
        ),
        isFalse,
      );
    });

    test('closeSettings is skippable after dwell fails', () {
      expect(OnboardingJourneyStep.closeSettings.isSkippable, isTrue);
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.closeSettings,
          failedAttempts: 2,
        ),
        isTrue,
      );
    });

    test('skipped enroll does not require speakerEnrolled to be true', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          settingsOpen: true,
          openSettingsCompleted: true,
          skipped: {OnboardingJourneyStep.speakerEnroll},
        ),
      );
      expect(result.step, OnboardingJourneyStep.closeSettings);
      expect(
        result.requiredSteps,
        isNot(contains(OnboardingJourneyStep.speakerEnroll)),
      );
    });

    test('Phone track teaches Start Voice then close Settings', () {
      final start = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.phone,
          settingsOpen: true,
          openSettingsCompleted: true,
        ),
      );
      expect(start.step, OnboardingJourneyStep.phoneStartSession);

      final afterStart = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.phone,
          settingsOpen: true,
          openSettingsCompleted: true,
          phoneSessionReady: true,
          speakerEnrolled: true,
        ),
      );
      expect(afterStart.step, OnboardingJourneyStep.closeSettings);
    });

    test(
      'Phone swaps Scan for Start Voice; already-linked Halo drops Scan',
      () {
        final halo = OnboardingJourneyResolver.requiredSteps(
          _snap(track: OnboardingTrack.halo, heroAvatarVisible: true),
        );
        final phone = OnboardingJourneyResolver.requiredSteps(
          _snap(track: OnboardingTrack.phone, heroAvatarVisible: true),
        );
        expect(halo, contains(OnboardingJourneyStep.scanAndPair));
        expect(phone, isNot(contains(OnboardingJourneyStep.scanAndPair)));
        expect(phone, contains(OnboardingJourneyStep.phoneStartSession));
        expect(halo.length, phone.length);

        final linkedHalo = OnboardingJourneyResolver.requiredSteps(
          _snap(
            track: OnboardingTrack.halo,
            haloLinked: true,
            heroAvatarVisible: true,
          ),
        );
        expect(linkedHalo, isNot(contains(OnboardingJourneyStep.scanAndPair)));
        expect(linkedHalo.length, lessThan(halo.length));
      },
    );

    test('settings closed before open-settings completed rewinds to open', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          settingsOpen: false,
          openSettingsCompleted: false,
        ),
      );
      expect(result.step, OnboardingJourneyStep.openSettings);
    });

    test('shared tour starts after hardware when settings are closed', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.halo,
          haloLinked: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          hardwareCoachFinished: true,
        ),
      );
      expect(result.step, OnboardingJourneyStep.localMap);
    });

    test('hero not visible skips attributes spotlight in remaining count', () {
      final required = OnboardingJourneyResolver.requiredSteps(
        _snap(
          track: OnboardingTrack.phone,
          phoneSessionReady: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          hardwareCoachFinished: true,
          heroAvatarVisible: false,
        ),
      );
      expect(
        required,
        isNot(contains(OnboardingJourneyStep.attributesSpotlight)),
      );
    });

    test('skipped pinch-global continues to search', () {
      final result = OnboardingJourneyResolver.resolve(
        _snap(
          track: OnboardingTrack.phone,
          phoneSessionReady: true,
          speakerEnrolled: true,
          openSettingsCompleted: true,
          hardwareCoachFinished: true,
          tourFlow: PostTabInviteFlow.postGenesisPinchGlobal,
          skipped: {OnboardingJourneyStep.pinchGlobal},
        ),
      );
      expect(result.step, OnboardingJourneyStep.globalSearch);
    });
  });

  group('OnboardingStuckPolicy', () {
    test('offers skip after two fails on skippable steps', () {
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.speakerEnroll,
          failedAttempts: 1,
        ),
        isFalse,
      );
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.speakerEnroll,
          failedAttempts: 2,
        ),
        isTrue,
      );
    });

    test(
      'offers skip on close-settings after dwell fails; never on have-halo',
      () {
        expect(
          OnboardingStuckPolicy.offersSkipThisStep(
            step: OnboardingJourneyStep.closeSettings,
            failedAttempts: 5,
          ),
          isTrue,
        );
        expect(
          OnboardingStuckPolicy.offersSkipThisStep(
            step: OnboardingJourneyStep.haveHalo,
            failedAttempts: 5,
          ),
          isFalse,
        );
      },
    );

    test('does not re-offer skip on pinch via journey host policy', () {
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.pinchGlobal,
          failedAttempts: 0,
        ),
        isFalse,
      );
      expect(
        OnboardingStuckPolicy.offersSkipThisStep(
          step: OnboardingJourneyStep.pinchLocal,
          failedAttempts: 8,
        ),
        isFalse,
      );
    });
  });
}
