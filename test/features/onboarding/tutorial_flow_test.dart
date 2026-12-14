import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/features/onboarding/utils/onboarding_tutorial_api_sync.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  group('tutorialStateFromLocalSlice', () {
    test('finished setup survives relaunch even if the PATCH failed', () {
      final restored = tutorialStateFromLocalSlice(
        NoaTutorialPersistSlice(
          completedStepIndices: [
            NoaTutorialStep.haloCloseSettings.index,
            NoaTutorialStep.genesis.index,
          ],
        ),
        hydrated: true,
        phase2ModelsEverReady: false,
      );
      expect(restored, isNotNull);
      expect(restored!.isFullyDone, isTrue);
      expect(restored.isActive, isFalse);
    });

    test('empty slice still means nothing saved', () {
      expect(
        tutorialStateFromLocalSlice(
          const NoaTutorialPersistSlice(),
          hydrated: true,
          phase2ModelsEverReady: false,
        ),
        isNull,
      );
    });
  });

  group('migrateLegacyTutorialStepIndex', () {
    test('shifts pre-connectionCheck indices 10-12 by one', () {
      expect(migrateLegacyTutorialStepIndex(10), 11);
      expect(migrateLegacyTutorialStepIndex(12), 13);
    });

    test('keeps indices 0-4 unchanged', () {
      expect(migrateLegacyTutorialStepIndex(9), 9);
      expect(migrateLegacyTutorialStepIndex(0), 0);
    });

    test('remaps pre wear-after-pairing hardware indices 5-7', () {
      expect(
        migrateLegacyTutorialStepIndex(5),
        NoaTutorialStep.putOnHalo.index,
      );
      expect(migrateLegacyTutorialStepIndex(6), NoaTutorialStep.pairMode.index);
      expect(
        migrateLegacyTutorialStepIndex(7),
        NoaTutorialStep.pairBlinkCheck.index,
      );
    });
  });

  group('normalizeOnboardingApiStep', () {
    test('maps legacy 11+ into 10-step contract', () {
      expect(normalizeOnboardingApiStep(11), kGenesisApiStep);
      expect(normalizeOnboardingApiStep(12), kConnectionClusterApiStep);
      expect(normalizeOnboardingApiStep(13), kGenesisApiStep);
    });
  });

  group('shouldSyncTutorialStepToServer', () {
    test('non-VAS syncs on connected only', () {
      expect(
        shouldSyncTutorialStepToServer(
          NoaTutorialStep.connectionCheck,
          requiresVas: false,
        ),
        isFalse,
      );
      expect(
        shouldSyncTutorialStepToServer(
          NoaTutorialStep.connected,
          requiresVas: false,
        ),
        isTrue,
      );
      expect(
        shouldSyncTutorialStepToServer(
          NoaTutorialStep.modelDownload,
          requiresVas: false,
        ),
        isFalse,
      );
    });

    test('VAS syncs on modelDownload only', () {
      expect(
        shouldSyncTutorialStepToServer(
          NoaTutorialStep.connected,
          requiresVas: true,
        ),
        isFalse,
      );
      expect(
        shouldSyncTutorialStepToServer(
          NoaTutorialStep.modelDownload,
          requiresVas: true,
        ),
        isTrue,
      );
    });
  });

  group('onboardingApiStepAfterCompleting', () {
    test('after welcome PATCH resumes at permissions (step 3)', () {
      expect(
        onboardingApiStepAfterCompleting(
          NoaTutorialStep.welcome,
          requiresVas: false,
        ),
        3,
      );
    });

    test('non-VAS connected advances to genesis (10)', () {
      expect(
        onboardingApiStepAfterCompleting(
          NoaTutorialStep.connected,
          requiresVas: false,
        ),
        kGenesisApiStep,
      );
    });

    test('VAS modelDownload advances to genesis (10)', () {
      expect(
        onboardingApiStepAfterCompleting(
          NoaTutorialStep.modelDownload,
          requiresVas: true,
        ),
        kGenesisApiStep,
      );
    });

    test('maps genesis to max step', () {
      expect(
        onboardingApiStepAfterCompleting(
          NoaTutorialStep.genesis,
          requiresVas: true,
        ),
        kMaxUserOnboardingApiStep,
      );
    });
  });

  group('branchKindForStep', () {
    test('power check has negative branch', () {
      expect(
        branchKindForStep(NoaTutorialStep.powerCheck),
        TutorialBranchKind.powerCheckNo,
      );
    });

    test('welcome has no branch', () {
      expect(branchKindForStep(NoaTutorialStep.welcome), isNull);
    });
  });

  group('NoaTutorialState', () {
    test('negative mode uses branch message', () {
      const state = NoaTutorialState(
        currentStep: NoaTutorialStep.powerCheck,
        isActive: true,
        uiMode: TutorialUiMode.negative,
        branchKind: TutorialBranchKind.powerCheckNo,
        typingComplete: true,
      );
      expect(
        state.currentMessage,
        tutorialBranchConfigs[TutorialBranchKind.powerCheckNo]!.message,
      );
      expect(state.currentChoices.length, 2);
    });

    test('halo pair mode exposes Yes and phone skip choices', () {
      const state = NoaTutorialState(
        currentStep: NoaTutorialStep.haloPairMode,
        isActive: true,
        typingComplete: false,
      );
      expect(state.hasChoices, isTrue);
      expect(state.currentChoices.length, 2);
      expect(state.currentChoices.map((c) => c.kind).toList(), [
        TutorialChoiceKind.yes,
        TutorialChoiceKind.skipToPhone,
      ]);
    });

    test('power check main mode exposes yes/no choices', () {
      const state = NoaTutorialState(
        currentStep: NoaTutorialStep.powerCheck,
        isActive: true,
        typingComplete: true,
      );
      expect(state.hasChoices, isTrue);
      expect(state.currentChoices.length, 2);
    });
  });

  group('tutorialStateFromProfile', () {
    test('onboarded profile yields inactive tutorial', () {
      final state = tutorialStateFromProfile(
        const UserProfileDetail(isUserOnboarded: true),
        hydrated: true,
        phase2ModelsEverReady: false,
      );
      expect(state, isNotNull);
      expect(state!.isActive, isFalse);
      expect(state.isFullyDone, isTrue);
    });

    test('mid-flow API steps never auto-activate tutorial UI from profile '
        'alone (client-side orchestration owns new-user UX)', () {
      for (final apiStep in const ['5', '6', '8', '9', '10']) {
        final state = tutorialStateFromProfile(
          UserProfileDetail(userOnboardingStep: apiStep),
          hydrated: true,
          phase2ModelsEverReady: false,
        );
        expect(state, isNotNull, reason: 'apiStep=$apiStep');
        expect(state!.isActive, isFalse, reason: 'apiStep=$apiStep');
        expect(state.currentStep, isNull, reason: 'apiStep=$apiStep');
        expect(state.isFullyDone, isFalse, reason: 'apiStep=$apiStep');
      }
    });

    test('pre-genesis cluster sub-steps map to API 9', () {
      expect(
        apiStepForCurrentTutorialStep(NoaTutorialStep.modelDownload),
        kConnectionClusterApiStep,
      );
    });
  });

  group('mergeTutorialResumeState', () {
    test('local step ahead of coarse server step wins', () {
      final merged = mergeTutorialResumeState(
        fromServer: tutorialStateFromProfile(
          const UserProfileDetail(userOnboardingStep: '9'),
          hydrated: true,
          phase2ModelsEverReady: false,
        ),
        fromLocal: const NoaTutorialState(
          currentStep: NoaTutorialStep.scanConnect,
          completedSteps: {
            NoaTutorialStep.coachMark,
            NoaTutorialStep.welcome,
            NoaTutorialStep.permissions,
            NoaTutorialStep.chargeHalo,
            NoaTutorialStep.powerCheck,
            NoaTutorialStep.pairMode,
            NoaTutorialStep.pairBlinkCheck,
            NoaTutorialStep.putOnHalo,
            NoaTutorialStep.connectInApp,
          },
          isActive: true,
          hydrated: true,
        ),
        hydrated: true,
        phase2ModelsEverReady: false,
      );
      expect(merged.currentStep, NoaTutorialStep.scanConnect);
      expect(merged.isActive, isTrue);
    });

    test('local modelDownload wins over server step 9', () {
      final merged = mergeTutorialResumeState(
        fromServer: tutorialStateFromProfile(
          const UserProfileDetail(userOnboardingStep: '9'),
          hydrated: true,
          phase2ModelsEverReady: false,
        ),
        fromLocal: const NoaTutorialState(
          currentStep: NoaTutorialStep.modelDownload,
          completedSteps: {NoaTutorialStep.connected},
          isActive: true,
          hydrated: true,
        ),
        hydrated: true,
        phase2ModelsEverReady: true,
      );
      expect(merged.currentStep, NoaTutorialStep.modelDownload);
    });

    test('serverUserOnboarded ignores stale local progress', () {
      final fromServer = tutorialStateFromProfile(
        const UserProfileDetail(
          userOnboardingStep: '10',
          isUserOnboarded: true,
        ),
        hydrated: true,
        phase2ModelsEverReady: false,
      );
      final merged = mergeTutorialResumeState(
        fromServer: fromServer,
        fromLocal: const NoaTutorialState(
          currentStep: NoaTutorialStep.welcome,
          completedSteps: {NoaTutorialStep.coachMark},
          isActive: true,
          hydrated: true,
        ),
        hydrated: true,
        phase2ModelsEverReady: false,
        serverUserOnboarded: true,
      );
      expect(merged.isFullyDone, isTrue);
      expect(merged.isActive, isFalse);
    });

    test('local fully done wins over server not-onboarded defaults', () {
      final merged = mergeTutorialResumeState(
        fromServer: tutorialStateFromProfile(
          const UserProfileDetail(
            userOnboardingStep: 'start',
            isUserOnboarded: false,
          ),
          hydrated: true,
          phase2ModelsEverReady: false,
        ),
        fromLocal: const NoaTutorialState(
          completedSteps: {NoaTutorialStep.genesis},
          isActive: false,
          hydrated: true,
        ),
        hydrated: true,
        phase2ModelsEverReady: false,
        serverUserOnboarded: false,
      );
      expect(merged.isFullyDone, isTrue);
      expect(merged.isActive, isFalse);
    });
  });

  group('Halo pairing and charge copy (firmware 0.8.8)', () {
    test('pairing hold is 5s with 2s power-off chime, not 10s', () {
      final pairMode = tutorialStepConfigs[NoaTutorialStep.pairMode]!.message;
      final pairBlinkNo =
          tutorialBranchConfigs[TutorialBranchKind.pairBlinkNo]!.message;
      final notFound =
          tutorialBranchConfigs[TutorialBranchKind.connectionNotFound]!.message;

      for (final message in [pairMode, pairBlinkNo, notFound]) {
        expect(message, contains('5 seconds'));
        expect(message, contains('2 seconds'));
        expect(message.toLowerCase(), isNot(contains('10 seconds')));
      }
    });

    test('does not treat an off LED as a 30-minute charge wait', () {
      final charge = tutorialStepConfigs[NoaTutorialStep.chargeHalo]!.message;
      final noLight =
          tutorialBranchConfigs[TutorialBranchKind.powerCheckNo]!.message;
      final notFound =
          tutorialBranchConfigs[TutorialBranchKind.connectionNotFound]!.message;

      for (final message in [charge, noLight, notFound]) {
        expect(message.toLowerCase(), isNot(contains('30 minutes')));
        expect(message.toLowerCase(), isNot(contains('2 hours')));
      }
      expect(charge, contains('pulsating'));
      expect(noLight, contains('Plug Halo into the charger'));
    });
  });

  group('close Settings copy', () {
    test('opens from the Halo tile and closes by swiping down', () {
      final open =
          tutorialStepConfigs[NoaTutorialStep.haloOpenSettings]!.message;
      final connect =
          tutorialStepConfigs[NoaTutorialStep.connectInApp]!.message;
      final close =
          tutorialStepConfigs[NoaTutorialStep.haloCloseSettings]!.message;
      expect(open, contains('Tap Halo at the bottom'));
      expect(connect, contains('Tap Halo at the bottom'));
      expect(open.toLowerCase(), contains('swipe them down'));
      expect(close, kTutorialHaloReadyCloseSettingsMessage);
      expect(close, contains(kTutorialCloseSettingsHowTo));
      expect(
        kTutorialPhoneModeCloseSettingsMessage,
        contains(kTutorialCloseSettingsHowTo),
      );
      expect(kTutorialCloseSettingsHowTo.toLowerCase(), contains('swipe'));
      // Nothing tells the player to tap the logo any more.
      for (final config in tutorialStepConfigs.values) {
        expect(config.message.toLowerCase(), isNot(contains('logo')));
      }
      expect(kTutorialDownloadCloseSettingsHint, isNot(contains('logo')));
    });

    test('only the open-Settings steps spotlight the Halo tile', () {
      for (final step in NoaTutorialStep.values) {
        final spotlit = NoaTutorialState(
          currentStep: step,
          isActive: true,
        ).spotlightsHaloTile;
        expect(
          spotlit,
          step == NoaTutorialStep.connectInApp ||
              step == NoaTutorialStep.haloOpenSettings,
          reason: step.name,
        );
      }
    });
  });

  group('haloSpeakerEnrollMessage', () {
    test('waits for models before asking to tap Start', () {
      final waiting = haloSpeakerEnrollMessage(
        voiceModelsReady: false,
        settingsOpen: true,
      );
      expect(waiting.toLowerCase(), contains('downloading'));
      expect(waiting.toLowerCase(), isNot(contains('tap start')));
    });

    test('a failed model download says so and offers a way out', () {
      final failed = haloSpeakerEnrollMessage(
        voiceModelsReady: false,
        settingsOpen: false,
        modelFailed: true,
      );
      expect(failed, contains("didn't finish downloading"));
      expect(failed, contains('Open Settings'));
      expect(failed.toLowerCase(), contains('skip'));
    });

    test(
      'asks to reopen Settings when models are ready and the sheet is closed',
      () {
        final closed = haloSpeakerEnrollMessage(
          voiceModelsReady: true,
          settingsOpen: false,
        );
        expect(closed.toLowerCase(), contains('open settings'));
        expect(closed.toLowerCase(), contains('tap start'));
      },
    );

    test('asks to tap Start when models are ready and Settings is open', () {
      final open = haloSpeakerEnrollMessage(
        voiceModelsReady: true,
        settingsOpen: true,
      );
      expect(open.toLowerCase(), contains('tap start'));
      expect(
        tutorialStepConfigs[NoaTutorialStep.haloSpeakerEnroll]!.choices,
        isNotEmpty,
      );
      expect(
        tutorialStepConfigs[NoaTutorialStep.haloSpeakerEnroll]!
            .choices
            .first
            .kind,
        TutorialChoiceKind.openNoaSettings,
      );
    });
  });
}
