import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/state/user_scope_registry.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/global_self_pin_latch_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/features/onboarding/gates/onboarding_overlay_policy.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';

void main() {
  group('OnboardingConsentGates', () {
    test('isReady only when completed and idle', () {
      expect(
        OnboardingConsentGates.isReady(const PermissionConsentState()),
        isFalse,
      );
      expect(
        OnboardingConsentGates.isReady(
          const PermissionConsentState(sheetCompleted: true),
        ),
        isTrue,
      );
      expect(
        OnboardingConsentGates.isReady(
          const PermissionConsentState(sheetCompleted: true, showSheet: true),
        ),
        isFalse,
      );
      expect(
        OnboardingConsentGates.isReady(
          const PermissionConsentState(
            sheetCompleted: true,
            isEvaluating: true,
          ),
        ),
        isFalse,
      );
    });

    test('suppresses location until consent ready', () {
      expect(
        OnboardingConsentGates.shouldSuppressLocationGate(
          const PermissionConsentState(),
        ),
        isTrue,
      );
      expect(
        OnboardingConsentGates.shouldSuppressLocationGate(
          const PermissionConsentState(showSheet: true),
        ),
        isTrue,
      );
      expect(
        OnboardingConsentGates.shouldSuppressLocationGate(
          const PermissionConsentState(sheetCompleted: true),
        ),
        isFalse,
      );
    });
  });

  group('OnboardingOverlayPolicy', () {
    test('hides location gate while consent incomplete', () {
      expect(
        OnboardingOverlayPolicy.shouldShowLocationGate(
          isAuthOrOnboardingRoute: false,
          isLoggedIn: true,
          tutorialActive: false,
          consent: const PermissionConsentState(),
        ),
        isFalse,
      );
      expect(
        OnboardingOverlayPolicy.shouldShowLocationGate(
          isAuthOrOnboardingRoute: false,
          isLoggedIn: true,
          tutorialActive: false,
          consent: const PermissionConsentState(sheetCompleted: true),
        ),
        isTrue,
      );
      expect(
        OnboardingOverlayPolicy.shouldShowLocationGate(
          isAuthOrOnboardingRoute: false,
          isLoggedIn: true,
          tutorialActive: true,
          consent: const PermissionConsentState(sheetCompleted: true),
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canStartAttributesTour', () {
    const consentReady = PermissionConsentState(sheetCompleted: true);
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const chatIdle = ChatOverlayData();
    const walkthroughReady = PostTabWalkthroughState(
      hydrated: true,
      worldCoachDone: true,
      miniCoachDone: true,
    );
    const namedProfile = UserProfileDetail(
      isUserOnboarded: true,
      isGenesisCompleted: true,
      genesisState: 'hatched',
      genesisOnboardingStep: GenesisV3Steps.nameStep,
      avatarName: 'Nova',
    );

    test('starts when naming + product tour done and idle', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isTrue,
      );
    });

    test('waits while the talk / voice-note lessons still run', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
          firstRunLessonsPending: true,
        ),
        isFalse,
      );
    });

    test('blocks when attributes already done', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady.copyWith(attributesCoachDone: true),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('blocks before product tour finishes', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            worldCoachDone: true,
            miniCoachDone: false,
          ),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('blocks when naming incomplete', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: const UserProfileDetail(
            isUserOnboarded: true,
            genesisState: 'ready_to_hatch',
          ),
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('starts once the product tour is done and idle', () {
      const walkthroughAfterSkip = PostTabWalkthroughState(
        hydrated: true,
        worldCoachDone: true,
        miniCoachDone: true,
        worldInviteCleared: true,
        miniInviteCleared: true,
      );
      expect(walkthroughAfterSkip.attributesCoachDone, isFalse);
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughAfterSkip,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isTrue,
      );
    });

    test('blocks while hatch meet / blast still owns the screen', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(
            genesisHatchMeetPrompt: 'Meet your avatar',
          ),
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
          hatchingInProgress: true,
        ),
        isFalse,
      );
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: namedProfile,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughReady,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
          hasStagedHatchPayload: true,
        ),
        isFalse,
      );
    });
  });

  group('Tours before setup (fresh account)', () {
    const consentReady = PermissionConsentState(sheetCompleted: true);
    const fresh = UserProfileDetail();
    const tutorialFresh = NoaTutorialState(hydrated: true);
    const tutorialMidSetup = NoaTutorialState(
      hydrated: true,
      currentStep: NoaTutorialStep.haloOpenSettings,
      completedSteps: {NoaTutorialStep.haloPairMode},
    );
    const productDone = PostTabWalkthroughState(
      hydrated: true,
      worldCoachDone: true,
      miniCoachDone: true,
    );

    test('page tour starts before setup and before naming', () {
      expect(tutorialFresh.hasStartedSetup, isFalse);
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: fresh,
          consent: consentReady,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          walkthrough: const PostTabWalkthroughState(hydrated: true),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isTrue,
      );
    });

    test('page tour waits for the permission sheet', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: fresh,
          consent: const PermissionConsentState(),
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          walkthrough: const PostTabWalkthroughState(hydrated: true),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('an account already midway through setup finishes setup first', () {
      expect(tutorialMidSetup.hasStartedSetup, isTrue);
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: fresh,
          consent: consentReady,
          tutorial: tutorialMidSetup,
          chat: const ChatOverlayData(),
          walkthrough: const PostTabWalkthroughState(hydrated: true),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: fresh,
          tutorial: tutorialMidSetup,
          chat: const ChatOverlayData(),
          walkthrough: const PostTabWalkthroughState(hydrated: true),
        ),
        isTrue,
      );
    });

    test('Attributes tour never runs on the embryo (waits for naming)', () {
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: fresh,
          consent: consentReady,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          walkthrough: productDone,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
      // Hatched but not named yet: still waiting.
      expect(
        OnboardingFlowGates.canStartAttributesTour(
          profile: const UserProfileDetail(
            isUserOnboarded: true,
            genesisState: 'hatched',
            genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
          ),
          consent: consentReady,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          walkthrough: productDone,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('setup waits until both tours and Genesis Q1–Q4 are done', () {
      for (final walkthrough in const [
        PostTabWalkthroughState(),
        PostTabWalkthroughState(hydrated: true),
        productDone,
        PostTabWalkthroughState(
          hydrated: true,
          worldCoachDone: true,
          miniCoachDone: true,
          attributesCoachDone: true,
          flow: PostTabInviteFlow.attributesExit,
        ),
      ]) {
        expect(
          OnboardingFlowGates.canActivateHaloCoach(
            profile: fresh,
            tutorial: tutorialFresh,
            chat: const ChatOverlayData(),
            walkthrough: walkthrough,
          ),
          isFalse,
        );
      }
      const toursDone = PostTabWalkthroughState(
        hydrated: true,
        worldCoachDone: true,
        miniCoachDone: true,
        attributesCoachDone: true,
      );
      // Tours done, Genesis not answered yet — Genesis comes first.
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: fresh,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          walkthrough: toursDone,
        ),
        isFalse,
      );
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: fresh,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
            v3State: GenesisV3State.readyToHatch,
          ),
          walkthrough: toursDone,
        ),
        isTrue,
      );
    });

    test('Genesis starts once the tours are done, before setup', () {
      const toursDone = PostTabWalkthroughState(
        hydrated: true,
        worldCoachDone: true,
        miniCoachDone: true,
        attributesCoachDone: true,
      );
      // The page tour alone is enough: Attributes follows naming now.
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: fresh,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: productDone,
        ),
        isTrue,
      );
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: fresh,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            worldCoachDone: true,
            flow: PostTabInviteFlow.miniSwipeDialog,
          ),
        ),
        isFalse,
      );
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: fresh,
          tutorial: tutorialFresh,
          chat: const ChatOverlayData(),
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
        ),
        isTrue,
      );
      // An older-order account already in setup finishes setup first.
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: fresh,
          tutorial: tutorialMidSetup,
          chat: const ChatOverlayData(),
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canActivateHaloCoach', () {
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const profileNotOnboarded = UserProfileDetail();
    const toursDone = PostTabWalkthroughState(
      hydrated: true,
      worldCoachDone: true,
      miniCoachDone: true,
      attributesCoachDone: true,
    );

    test('a brand-new account waits for Genesis Q4 after the tours', () {
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: profileNotOnboarded,
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(),
          walkthrough: toursDone,
        ),
        isFalse,
      );
    });

    test('starts from chat Q4 even when profile still lags', () {
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: profileNotOnboarded,
          tutorial: tutorialIdle,
          walkthrough: toursDone,
          chat: const ChatOverlayData(
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
            v3State: GenesisV3State.readyToHatch,
          ),
        ),
        isTrue,
      );
    });

    test('blocks during Q1–Q3 questionnaire', () {
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: profileNotOnboarded,
          tutorial: tutorialIdle,
          walkthrough: toursDone,
          chat: const ChatOverlayData(
            showingQuestionnaire: true,
            v3CurrentStep: 3,
          ),
        ),
        isFalse,
      );
    });

    test('blocks while the user is still answering Q4', () {
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: profileNotOnboarded,
          tutorial: tutorialIdle,
          walkthrough: toursDone,
          chat: const ChatOverlayData(
            showingQuestionnaire: true,
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
            v3State: GenesisV3State.answering,
          ),
        ),
        isFalse,
      );
    });

    test('blocks during the post-Q4 generating cinematic', () {
      expect(
        OnboardingFlowGates.canActivateHaloCoach(
          profile: profileNotOnboarded,
          tutorial: tutorialIdle,
          walkthrough: toursDone,
          chat: const ChatOverlayData(
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
            v3State: GenesisV3State.readyToHatch,
            cinematicText: 'Generating your avatar…',
          ),
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canStartProductTour', () {
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const chatIdle = ChatOverlayData();
    const walkthroughIdle = PostTabWalkthroughState(hydrated: true);
    const onboarded = UserProfileDetail(
      isUserOnboarded: true,
      isGenesisCompleted: true,
      genesisState: 'hatched',
      genesisOnboardingStep: GenesisV3Steps.nameStep,
      avatarName: 'Nova',
    );

    test('starts once the avatar is named and the map is free', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: onboarded,
          consent: const PermissionConsentState(sheetCompleted: true),
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughIdle,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isTrue,
      );
    });

    test('waits while the avatar is hatching (not named yet)', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: const UserProfileDetail(
            isUserOnboarded: true,
            isGenesisCompleted: true,
            genesisState: 'ready_to_hatch',
            genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
            avatarName: 'Account Name',
          ),
          consent: const PermissionConsentState(sheetCompleted: true),
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughIdle,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('waits while Genesis Q1–Q4 is still unfinished', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: const UserProfileDetail(isUserOnboarded: true),
          consent: const PermissionConsentState(sheetCompleted: true),
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughIdle,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });

    test('waits while the location gate still blocks the map', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: onboarded,
          consent: const PermissionConsentState(sheetCompleted: true),
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: walkthroughIdle,
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
          locationBlocksApp: true,
        ),
        isFalse,
      );
    });

    test('does not replay after the page tour is already done', () {
      expect(
        OnboardingFlowGates.canStartProductTour(
          profile: onboarded,
          consent: const PermissionConsentState(sheetCompleted: true),
          tutorial: tutorialIdle,
          chat: chatIdle,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            worldCoachDone: true,
            miniCoachDone: true,
          ),
          settingsOpen: false,
          mapHomeSurfaceActive: true,
          tutorialOnboardingEnabled: true,
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canAutostartGenesisQuestionnaire', () {
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const chatIdle = ChatOverlayData();
    const onboarded = UserProfileDetail(isUserOnboarded: true);
    const toursDone = PostTabWalkthroughState(
      hydrated: true,
      worldCoachDone: true,
      miniCoachDone: true,
      attributesCoachDone: true,
    );

    test('true for onboarded users who never started Genesis Q', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: onboarded,
          tutorial: tutorialIdle,
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
        ),
        isTrue,
      );
    });

    test('false after Q4 so Halo / tour / hatch can own the journey', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: const UserProfileDetail(
            isUserOnboarded: true,
            genesisState: 'ready_to_hatch',
          ),
          tutorial: tutorialIdle,
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
        ),
        isFalse,
      );
    });

    test('false while the page / Attributes tours are not finished', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: const UserProfileDetail(),
          tutorial: tutorialIdle,
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: const PostTabWalkthroughState(hydrated: true),
        ),
        isFalse,
      );
    });

    test('true right after setup finished locally (server lagging)', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: const UserProfileDetail(),
          tutorial: const NoaTutorialState(
            hydrated: true,
            completedSteps: {NoaTutorialStep.haloCloseSettings},
          ),
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
        ),
        isTrue,
      );
    });

    test('waits until Settings is closed', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: onboarded,
          tutorial: tutorialIdle,
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: false,
          walkthrough: toursDone,
          settingsOpen: true,
        ),
        isFalse,
      );
    });

    test('false when naming already succeeded this session', () {
      expect(
        OnboardingFlowGates.canAutostartGenesisQuestionnaire(
          profile: onboarded,
          tutorial: tutorialIdle,
          chat: chatIdle,
          hasCompletedGenesisNamingThisSession: true,
          walkthrough: toursDone,
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canStartQueuedHatch', () {
    const consentReady = PermissionConsentState(sheetCompleted: true);
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const onboardedHatched = UserProfileDetail(
      isUserOnboarded: true,
      isGenesisCompleted: true,
      genesisState: 'hatched',
      genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
      // noaapi falls back to the account name before naming.
      avatarName: 'Account Name',
    );

    test(
      'auto-starts after setup + first-run guide when naming is pending',
      () {
        expect(
          OnboardingFlowGates.canStartQueuedHatch(
            profile: onboardedHatched,
            consent: consentReady,
            tutorial: tutorialIdle,
            chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
            settingsOpen: false,
            firstRunGuideAllowsHatch: true,
          ),
          isTrue,
        );
      },
    );

    test('starts when setup finished locally but the PATCH failed', () {
      expect(
        OnboardingFlowGates.canStartQueuedHatch(
          profile: const UserProfileDetail(
            isGenesisCompleted: true,
            genesisState: 'hatched',
            genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
          ),
          consent: consentReady,
          tutorial: const NoaTutorialState(
            hydrated: true,
            completedSteps: {NoaTutorialStep.genesis},
          ),
          chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
          settingsOpen: false,
          firstRunGuideAllowsHatch: true,
        ),
        isTrue,
      );
    });

    test('waits while a first-run guide lesson is still running', () {
      expect(
        OnboardingFlowGates.canStartQueuedHatch(
          profile: onboardedHatched,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
          settingsOpen: false,
          firstRunGuideAllowsHatch: false,
        ),
        isFalse,
      );
    });

    test('waits while Halo tutorial is still active', () {
      expect(
        OnboardingFlowGates.canStartQueuedHatch(
          profile: onboardedHatched,
          consent: consentReady,
          tutorial: const NoaTutorialState(
            hydrated: true,
            isActive: true,
            currentStep: NoaTutorialStep.haloOpenSettings,
          ),
          chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
          settingsOpen: false,
          firstRunGuideAllowsHatch: true,
        ),
        isFalse,
      );
    });

    test('does not auto-start on ready_to_hatch before hatch_completed', () {
      expect(
        OnboardingFlowGates.canStartQueuedHatch(
          profile: const UserProfileDetail(
            isUserOnboarded: true,
            genesisState: 'ready_to_hatch',
          ),
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(v3State: GenesisV3State.readyToHatch),
          settingsOpen: false,
          firstRunGuideAllowsHatch: true,
        ),
        isFalse,
      );
    });

    test(
      'does not auto-start when naming is already complete even if staged',
      () {
        expect(
          OnboardingFlowGates.canStartQueuedHatch(
            profile: const UserProfileDetail(
              isUserOnboarded: true,
              isGenesisCompleted: true,
              genesisState: 'hatched',
              genesisOnboardingStep: GenesisV3Steps.nameStep,
              avatarName: 'Lumen',
            ),
            consent: consentReady,
            tutorial: tutorialIdle,
            chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
            settingsOpen: false,
            firstRunGuideAllowsHatch: true,
            hasStagedHatchPayload: true,
          ),
          isFalse,
        );
      },
    );

    test('does not auto-start during name-step farewell', () {
      expect(
        OnboardingFlowGates.canStartQueuedHatch(
          profile: onboardedHatched,
          consent: consentReady,
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(
            v3State: GenesisV3State.hatched,
            v3CurrentStep: GenesisV3Steps.nameStep,
            v3SystemResponse: 'Nice to meet you, tarantu.',
            showingQuestionnaire: false,
          ),
          settingsOpen: false,
          firstRunGuideAllowsHatch: true,
          hasStagedHatchPayload: true,
        ),
        isFalse,
      );
    });
  });

  group('OnboardingFlowGates.canOpenGenesisFromNotification', () {
    const tutorialIdle = NoaTutorialState(hydrated: true);
    const chatIdle = ChatOverlayData();

    test('allows resume when onboarding idle on map', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: chatIdle,
          settingsOpen: false,
        ),
        isTrue,
      );
    });

    test('blocks avatar-ready start while the page tour is unfinished', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(v3State: GenesisV3State.readyToHatch),
          settingsOpen: false,
          walkthrough: const PostTabWalkthroughState(hydrated: true),
        ),
        isFalse,
      );
    });

    test('allows avatar-ready after the page tour is done', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(v3State: GenesisV3State.hatched),
          settingsOpen: false,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            worldCoachDone: true,
            miniCoachDone: true,
          ),
        ),
        isTrue,
      );
    });

    test('blocks avatar-ready during an active Local map coach', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: chatIdle,
          settingsOpen: false,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            worldCoachDone: true,
            miniCoachDone: true,
            flow: PostTabInviteFlow.postGenesisLocalMap,
          ),
        ),
        isFalse,
      );
    });

    test('blocks during active Halo coach', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: const NoaTutorialState(
            hydrated: true,
            isActive: true,
            currentStep: NoaTutorialStep.haloOpenSettings,
          ),
          chat: const ChatOverlayData(
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
          ),
          settingsOpen: true,
        ),
        isFalse,
      );
    });

    test('blocks while Halo settings are still open after Q4', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: const ChatOverlayData(
            v3CurrentStep: GenesisV3Steps.lastStoryStep,
            v3State: GenesisV3State.readyToHatch,
          ),
          settingsOpen: true,
        ),
        isFalse,
      );
    });

    test('blocks hatch during pinch-Global so the map gesture can finish', () {
      expect(
        OnboardingFlowGates.canOpenGenesisFromNotification(
          tutorial: tutorialIdle,
          chat: chatIdle,
          settingsOpen: false,
          walkthrough: const PostTabWalkthroughState(
            hydrated: true,
            flow: PostTabInviteFlow.postGenesisPinchGlobal,
          ),
        ),
        isFalse,
      );
    });
  });

  group('Halo phone escape counter', () {
    const inHaloCoachNotFound = NoaTutorialState(
      hydrated: true,
      isActive: true,
      uiMode: TutorialUiMode.negative,
      branchKind: TutorialBranchKind.connectionNotFound,
      completedSteps: {NoaTutorialStep.haloPairMode},
    );

    test('no escape before the failure threshold', () {
      expect(
        inHaloCoachNotFound
            .copyWith(haloConnectFailCount: 0)
            .currentChoices
            .contains(kHaloPhoneEscapeChoice),
        isFalse,
      );
      expect(
        inHaloCoachNotFound
            .copyWith(
              haloConnectFailCount: kHaloConnectFailPhoneEscapeThreshold - 1,
            )
            .currentChoices
            .contains(kHaloPhoneEscapeChoice),
        isFalse,
      );
    });

    test('escape appended after repeated connect failures', () {
      final choices = inHaloCoachNotFound
          .copyWith(haloConnectFailCount: kHaloConnectFailPhoneEscapeThreshold)
          .currentChoices;
      expect(choices.last, kHaloPhoneEscapeChoice);
      expect(choices.length, greaterThan(1));
    });

    test('escape also offered on the pairing-failed branch', () {
      final choices = inHaloCoachNotFound
          .copyWith(
            branchKind: TutorialBranchKind.connectionPairingFailed,
            haloConnectFailCount: kHaloConnectFailPhoneEscapeThreshold,
          )
          .currentChoices;
      expect(choices.contains(kHaloPhoneEscapeChoice), isTrue);
    });

    test('never offered outside the post-genesis Halo coach', () {
      const legacyFlow = NoaTutorialState(
        hydrated: true,
        isActive: true,
        uiMode: TutorialUiMode.negative,
        branchKind: TutorialBranchKind.connectionNotFound,
        haloConnectFailCount: kHaloConnectFailPhoneEscapeThreshold,
      );
      expect(
        legacyFlow.currentChoices.contains(kHaloPhoneEscapeChoice),
        isFalse,
      );
    });

    test('never offered on non-connect branches', () {
      final choices = inHaloCoachNotFound
          .copyWith(
            branchKind: TutorialBranchKind.powerCheckNo,
            haloConnectFailCount: kHaloConnectFailPhoneEscapeThreshold,
          )
          .currentChoices;
      expect(choices.contains(kHaloPhoneEscapeChoice), isFalse);
    });
  });

  group('Shell lock coverage matrix', () {
    bool lock({
      bool encounterActive = false,
      bool genesisQuestionnaireShowing = false,
      bool evolutionActive = false,
      bool cinematicShowing = false,
      HatchingPhase hatchingPhase = HatchingPhase.idle,
      bool consentLocksShell = false,
      bool challengeWizardActive = false,
      bool settingsOpen = false,
      bool growthHudOpen = false,
      bool friendProfileOpen = false,
      bool locationGateBlocks = false,
      bool haloCoachBlocking = false,
      bool includeGrowthHud = true,
      bool npcTalkActive = false,
    }) {
      return shellLockDecision(
        encounterActive: encounterActive,
        genesisQuestionnaireShowing: genesisQuestionnaireShowing,
        evolutionActive: evolutionActive,
        cinematicShowing: cinematicShowing,
        hatchingPhase: hatchingPhase,
        consentLocksShell: consentLocksShell,
        challengeWizardActive: challengeWizardActive,
        settingsOpen: settingsOpen,
        growthHudOpen: growthHudOpen,
        friendProfileOpen: friendProfileOpen,
        locationGateBlocks: locationGateBlocks,
        haloCoachBlocking: haloCoachBlocking,
        includeGrowthHud: includeGrowthHud,
        npcTalkActive: npcTalkActive,
      );
    }

    test('idle app is unlocked', () {
      expect(lock(), isFalse);
    });

    test('each blocking flow locks the shell on its own', () {
      expect(lock(encounterActive: true), isTrue);
      expect(lock(npcTalkActive: true), isTrue);
      expect(lock(genesisQuestionnaireShowing: true), isTrue);
      expect(lock(evolutionActive: true), isTrue);
      expect(lock(cinematicShowing: true), isTrue);
      expect(lock(hatchingPhase: HatchingPhase.blasting), isTrue);
      expect(lock(hatchingPhase: HatchingPhase.revealingAvatar), isTrue);
      expect(lock(hatchingPhase: HatchingPhase.waitingForAvatar), isTrue);
      expect(lock(consentLocksShell: true), isTrue);
      expect(lock(challengeWizardActive: true), isTrue);
      expect(lock(settingsOpen: true), isTrue);
      expect(lock(growthHudOpen: true), isTrue);
      expect(lock(friendProfileOpen: true), isTrue);
      expect(lock(locationGateBlocks: true), isTrue);
      expect(lock(haloCoachBlocking: true), isTrue);
    });

    test('growth HUD is excluded from the HUD-auto-close variant', () {
      expect(lock(growthHudOpen: true, includeGrowthHud: false), isFalse);
    });

    test('tour phases lock tab swipe except swipe-teaching phases', () {
      // Blocking coach / gesture-teaching phases: tabs must not move.
      expect(
        tourFlowLocksTabSwipe(PostTabInviteFlow.postGenesisLocalMap),
        isTrue,
      );
      expect(
        tourFlowLocksTabSwipe(PostTabInviteFlow.postGenesisPinchGlobal),
        isTrue,
      );
      expect(tourFlowLocksTabSwipe(PostTabInviteFlow.miniCoaching), isFalse);
      expect(tourFlowLocksTabSwipe(PostTabInviteFlow.attributesScroll), isTrue);
      // Swipe-teaching / idle phases need the tab gesture itself.
      expect(tourFlowLocksTabSwipe(PostTabInviteFlow.idle), isFalse);
      expect(tourFlowLocksTabSwipe(PostTabInviteFlow.miniSwipeDialog), isFalse);
      expect(tourFlowLocksTabSwipe(PostTabInviteFlow.miniAwaitSwipe), isFalse);
      expect(
        tourFlowLocksTabSwipe(PostTabInviteFlow.postGenesisAwaitHome),
        isFalse,
      );
    });

    test('tap intro steps lock tab swipe and map marker taps', () {
      for (final flow in kTourIntroFlows) {
        expect(tourFlowLocksTabSwipe(flow), isTrue, reason: '$flow');
        expect(tourFlowBlocksMapMarkerTaps(flow), isTrue, reason: '$flow');
      }
    });

    test('pinch and search phases block map marker taps', () {
      expect(
        tourFlowBlocksMapMarkerTaps(PostTabInviteFlow.postGenesisPinchGlobal),
        isTrue,
      );
      expect(
        tourFlowBlocksMapMarkerTaps(
          PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
        ),
        isTrue,
      );
      expect(
        tourFlowBlocksMapMarkerTaps(PostTabInviteFlow.postGenesisGlobalSearch),
        isTrue,
      );
      expect(tourFlowBlocksMapMarkerTaps(PostTabInviteFlow.idle), isFalse);
      expect(
        tourFlowBlocksMapMarkerTaps(PostTabInviteFlow.miniSwipeDialog),
        isFalse,
      );
    });
  });

  group('Account switch user scope', () {
    test('consent + identity + self-pin providers reset on user change', () {
      final scoped = userScopedProvidersForTest;
      expect(scoped, contains(permissionConsentNotifierProvider));
      expect(scoped, contains(profileProvider));
      expect(scoped, contains(userInfoProvider));
      expect(scoped, contains(currentUserIdProvider));
      expect(scoped, contains(mapPinSelfOnMapProvider));
      expect(scoped, contains(nativeSelfPinPaintedProvider));
      expect(scoped, contains(globalSelfPinLatchProvider));
    });
  });

  group('LocationGateState.blocksApp', () {
    test('does not show the in-app card before the OS When-In-Use prompt', () {
      expect(
        const LocationGateState(status: LocationGateStatus.softAsk).blocksApp,
        isFalse,
      );
    });

    test('shows the in-app card after the user rejects the OS prompt', () {
      expect(
        const LocationGateState(
          status: LocationGateStatus.softAsk,
          osPromptAttempted: true,
        ).blocksApp,
        isTrue,
      );
    });

    test('always blocks when Settings is the only path', () {
      expect(
        const LocationGateState(status: LocationGateStatus.hardBlocked)
            .blocksApp,
        isTrue,
      );
    });

    test('"Not now" never blocks and hides the card', () {
      for (final status in [
        LocationGateStatus.softAsk,
        LocationGateStatus.hardBlocked,
      ]) {
        final gate = LocationGateState(
          status: status,
          osPromptAttempted: true,
          dismissed: true,
        );
        expect(gate.blocksApp, isFalse);
        expect(gate.showsGateUi, isFalse);
        expect(gate.isOff, isTrue);
      }
    });

    test('isOff only when known to be off', () {
      expect(const LocationGateState().isOff, isFalse);
      expect(
        const LocationGateState(status: LocationGateStatus.granted).isOff,
        isFalse,
      );
    });
  });

  group('shouldSkipToAttributesFromPrematurePinchLocal', () {
    test('recovers pinch-back during global / search coaches', () {
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.postGenesisPinchGlobal,
        ),
        isTrue,
      );
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.postGenesisGlobalSearch,
        ),
        isTrue,
      );
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.postGenesisSearchDismiss,
        ),
        isTrue,
      );
    });

    test('does not skip the intended local-after-search pinch', () {
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
        ),
        isFalse,
      );
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.postGenesisAwaitHome,
        ),
        isFalse,
      );
      expect(
        shouldSkipToAttributesFromPrematurePinchLocal(
          PostTabInviteFlow.attributesIntro,
        ),
        isFalse,
      );
    });
  });

  group('resolveGlasslessMidCoach', () {
    test('prompts close Settings when Phone is chosen with the sheet open', () {
      expect(
        OnboardingFlowGates.resolveGlasslessMidCoach(
          tutorialActive: true,
          haloCoachContext: true,
          currentStep: NoaTutorialStep.scanConnect,
          settingsOpen: true,
        ),
        GlasslessMidCoachAction.promptCloseSettings,
      );
      expect(
        OnboardingFlowGates.resolveGlasslessMidCoach(
          tutorialActive: true,
          haloCoachContext: true,
          currentStep: NoaTutorialStep.haloSpeakerEnroll,
          settingsOpen: true,
        ),
        GlasslessMidCoachAction.promptCloseSettings,
      );
    });

    test('finishes via phone when Settings is already closed', () {
      expect(
        OnboardingFlowGates.resolveGlasslessMidCoach(
          tutorialActive: true,
          haloCoachContext: true,
          currentStep: NoaTutorialStep.haloPairMode,
          settingsOpen: false,
        ),
        GlasslessMidCoachAction.finishViaPhone,
      );
    });

    test('ignores Phone mode outside Halo coach', () {
      expect(
        OnboardingFlowGates.resolveGlasslessMidCoach(
          tutorialActive: true,
          haloCoachContext: false,
          currentStep: NoaTutorialStep.genesis,
          settingsOpen: true,
        ),
        GlasslessMidCoachAction.none,
      );
      expect(
        OnboardingFlowGates.resolveGlasslessMidCoach(
          tutorialActive: false,
          haloCoachContext: true,
          currentStep: NoaTutorialStep.scanConnect,
          settingsOpen: true,
        ),
        GlasslessMidCoachAction.none,
      );
    });
  });
}
