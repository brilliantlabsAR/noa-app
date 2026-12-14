import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';

/// Pure readiness checks for Halo coach, hatch launch, and product tour.
///
/// First-run journey, one step at a time:
/// page tour (Home, Settings, maps, MiniApps) → Genesis intro + Q1–Q4 →
/// Halo/phone setup → first-run guide (talk to Noa, voice note) while the
/// avatar hatches → hatch + naming → Attributes tour →
/// "tutorial finished" bubble + Play coach.
///
/// Accounts that were already in or past setup under an older order keep
/// going where they are: setup first, then Genesis (tours after naming).
abstract final class OnboardingFlowGates {
  /// Consent finished and not covering the UI.
  static bool consentAllowsProgress(PermissionConsentState consent) {
    return OnboardingConsentGates.isReady(consent);
  }

  /// Q4 done locally or on the profile — Halo coach may start.
  ///
  /// Prefer [chat] so we do not wait on a slow `/users/me/` refresh after the
  /// user already finished the last story question.
  static bool genesisReadyForHaloAsk(
    UserProfileDetail? profile, {
    ChatOverlayData? chat,
  }) {
    if (chat != null) {
      if (chat.v3State == GenesisV3State.readyToHatch ||
          chat.v3State == GenesisV3State.hatched) {
        return true;
      }
      if (chat.v3CurrentStep >= GenesisV3Steps.lastStoryStep) {
        return true;
      }
    }
    if (profile == null) {
      return false;
    }
    if (profile.isGenesisCompleted || profileGenesisNamingComplete(profile)) {
      return true;
    }
    final state = GenesisV3State.fromString(profile.resolvedGenesisStateString);
    if (state == GenesisV3State.readyToHatch ||
        state == GenesisV3State.hatched) {
      return true;
    }
    // Step index after Q4 (name is step 5).
    return profile.resolvedGenesisOnboardingStep >=
        GenesisV3Steps.lastStoryStep;
  }

  /// True while avatar-ready / meet / blast / naming still own the journey.
  static bool isWaitingForHatchCeremony({
    required UserProfileDetail profile,
    required ChatOverlayData chat,
  }) {
    // Meet / blast / name overlay still owns the screen even if /users/me/
    // already looks named.
    if (chat.genesisHatchRevealPending || chat.genesisHatchMeetPrompt != null) {
      return true;
    }
    if (chat.showingQuestionnaire &&
        chat.v3CurrentStep >= GenesisV3Steps.nameStep) {
      return true;
    }
    final namingComplete = profileGenesisNamingComplete(profile);
    if (namingComplete) {
      return false;
    }
    return profile.resolvedGenesisStateString == 'ready_to_hatch' ||
        chat.v3State == GenesisV3State.readyToHatch ||
        profileAwaitingGenesisNaming(profile);
  }

  /// Halo / phone setup follows the tours and Genesis Q1–Q4.
  static bool canActivateHaloCoach({
    required UserProfileDetail profile,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required PostTabWalkthroughState walkthrough,
  }) {
    if (!profile.shouldShowTutorialOnboarding) {
      return false;
    }
    if (tutorial.isFullyDone) {
      return false;
    }
    // Never cover a Genesis overlay that is already on screen.
    final cinematic = chat.cinematicText?.trim();
    if (chat.showingQuestionnaire ||
        chat.pendingGenesisCheck ||
        (cinematic != null && cinematic.isNotEmpty)) {
      return false;
    }
    // A fresh account learns the app and answers Q1–Q4 first. One already
    // in setup resumes.
    if (!tutorial.hasStartedSetup &&
        (!walkthrough.isPreHatchTourComplete ||
            !genesisReadyForHaloAsk(profile, chat: chat))) {
      return false;
    }
    return true;
  }

  /// Old-order accounts (setup started or finished before the tour) take the
  /// tours only after naming; fresh accounts take them before setup.
  static bool _toursWaitForNaming({
    required UserProfileDetail profile,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
  }) {
    final setupDone = profile.isUserOnboarded || tutorial.isFullyDone;
    if (!setupDone) {
      // Mid-setup: finish setup first, the tours follow naming.
      return tutorial.hasStartedSetup;
    }
    return !profileGenesisNamingComplete(profile) ||
        isWaitingForHatchCeremony(profile: profile, chat: chat);
  }

  /// Q1–Q4 start once the tours are done, before Halo/phone setup. An
  /// account already in setup (older order) finishes setup first.
  static bool canAutostartGenesisQuestionnaire({
    required UserProfileDetail profile,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required bool hasCompletedGenesisNamingThisSession,
    required PostTabWalkthroughState walkthrough,
    bool settingsOpen = false,
    bool tutorialOnboardingEnabled = true,
  }) {
    if (tutorial.isActive) {
      return false;
    }
    if (tutorialOnboardingEnabled &&
        profile.shouldShowTutorialOnboarding &&
        !tutorial.isFullyDone &&
        (tutorial.hasStartedSetup || !walkthrough.isPreHatchTourComplete)) {
      return false;
    }
    if (settingsOpen) {
      return false;
    }
    if (chat.showingQuestionnaire || chat.pendingGenesisCheck) {
      return false;
    }
    if (hasCompletedGenesisNamingThisSession) {
      return false;
    }
    if (chat.genesisHatchRevealPending || chat.genesisHatchMeetPrompt != null) {
      return false;
    }
    if (genesisReadyForHaloAsk(profile, chat: chat)) {
      return false;
    }
    return true;
  }

  /// Auto-start hatch + naming once setup is done and the first-run guide
  /// has let go of the home bubble. Inbox tap uses a looser gate.
  static bool canStartQueuedHatch({
    required UserProfileDetail profile,
    required PermissionConsentState consent,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required bool settingsOpen,
    required bool firstRunGuideAllowsHatch,
    bool hasStagedHatchPayload = false,
  }) {
    if (!consentAllowsProgress(consent)) {
      return false;
    }
    // Local completion counts: a failed onboarding PATCH must not block hatch.
    if (!profile.isUserOnboarded && !tutorial.isFullyDone) {
      return false;
    }
    if (tutorial.isActive) {
      return false;
    }
    if (settingsOpen) {
      return false;
    }
    if (!firstRunGuideAllowsHatch) {
      return false;
    }
    // Named complete — never auto-start from a stale staged payload alone.
    if (profileGenesisNamingComplete(profile)) {
      return false;
    }
    if (chatShowsGenesisNameFarewell(
      v3CurrentStep: chat.v3CurrentStep,
      v3Scenario: chat.v3Scenario,
      v3SystemResponse: chat.v3SystemResponse,
    )) {
      return false;
    }
    final awaitingName =
        profileAwaitingGenesisNaming(profile) ||
        (chat.v3State == GenesisV3State.hatched &&
            !profileGenesisNamingComplete(profile));
    if (!(hasStagedHatchPayload || awaitingName)) {
      return false;
    }
    if (chat.showingQuestionnaire ||
        chat.pendingGenesisCheck ||
        chat.genesisHatchRevealPending) {
      return false;
    }
    return true;
  }

  /// Inbox taps — block while Halo setup owns the screen or a map-gesture
  /// tour step would stall if hatch locked the map.
  static bool canOpenGenesisFromNotification({
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required bool settingsOpen,
    PostTabWalkthroughState? walkthrough,
  }) {
    if (chat.genesisHatchRevealPending) {
      return false;
    }
    if (tutorial.isActive || tutorial.isHaloCoachBlocking) {
      return false;
    }
    if (settingsOpen && !tutorial.isFullyDone) {
      return false;
    }
    if (walkthrough != null && walkthrough.blocksHatchForMapGesture) {
      return false;
    }
    return true;
  }

  /// User-facing copy when [canOpenGenesisFromNotification] is false.
  static String genesisNotificationBlockedMessage({
    required NoaTutorialState tutorial,
    required bool settingsOpen,
    required ChatOverlayData chat,
    PostTabWalkthroughState? walkthrough,
  }) {
    if (tutorial.isActive ||
        tutorial.isHaloCoachBlocking ||
        (settingsOpen && !tutorial.isFullyDone)) {
      return 'Finish Halo setup first — then open this notification again.';
    }
    if (chat.genesisHatchRevealPending) {
      return 'Your avatar ceremony is already in progress.';
    }
    if (walkthrough != null && walkthrough.blocksHatchForMapGesture) {
      if (!walkthrough.isProductTourDone) {
        return 'Your avatar is ready. Finish the map tour first — then hatch.';
      }
      return 'Finish this map coach first — then open this notification again.';
    }
    return 'Not available right now — try again in a moment.';
  }

  /// Map/MiniApps page tour: first thing after the permission sheet for a
  /// fresh account; after naming for an old-order account.
  static bool canStartProductTour({
    required UserProfileDetail? profile,
    required PermissionConsentState consent,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required PostTabWalkthroughState walkthrough,
    required bool settingsOpen,
    required bool mapHomeSurfaceActive,
    required bool tutorialOnboardingEnabled,
    bool locationBlocksApp = false,
    // Old-order accounts tour after naming — not over a resumed lesson.
    bool firstRunLessonsPending = false,
  }) {
    if (!tutorialOnboardingEnabled) {
      return false;
    }
    if (firstRunLessonsPending) {
      return false;
    }
    if (profile == null) {
      return false;
    }
    if (!consentAllowsProgress(consent)) {
      return false;
    }
    if (tutorial.isActive) {
      return false;
    }
    if (_toursWaitForNaming(profile: profile, tutorial: tutorial, chat: chat)) {
      return false;
    }
    // Do not tour during Q1–Q4, generating cinematic, or mid-hatch ceremony.
    final cinematic = chat.cinematicText?.trim();
    if (chat.showingQuestionnaire ||
        chat.pendingGenesisCheck ||
        chat.genesisHatchRevealPending ||
        (cinematic != null && cinematic.isNotEmpty)) {
      return false;
    }
    if (locationBlocksApp) {
      return false;
    }
    if (settingsOpen) {
      return false;
    }
    if (!mapHomeSurfaceActive) {
      return false;
    }
    if (!walkthrough.hydrated ||
        walkthrough.isProductTourDone ||
        walkthrough.flow != PostTabInviteFlow.idle) {
      return false;
    }
    return true;
  }

  /// Attributes tour once the avatar is hatched and named
  /// (attributes and rankings mean nothing on an embryo).
  static bool canStartAttributesTour({
    required UserProfileDetail? profile,
    required PermissionConsentState consent,
    required NoaTutorialState tutorial,
    required ChatOverlayData chat,
    required PostTabWalkthroughState walkthrough,
    required bool settingsOpen,
    required bool mapHomeSurfaceActive,
    required bool tutorialOnboardingEnabled,
    bool hatchingInProgress = false,
    bool hasStagedHatchPayload = false,
    // Talk / voice-note lessons still running (they can follow naming).
    bool firstRunLessonsPending = false,
  }) {
    if (!tutorialOnboardingEnabled) {
      return false;
    }
    if (!consentAllowsProgress(consent)) {
      return false;
    }
    if (profile == null) {
      return false;
    }
    if (firstRunLessonsPending) {
      return false;
    }
    if (tutorial.isActive) {
      return false;
    }
    if (_toursWaitForNaming(profile: profile, tutorial: tutorial, chat: chat)) {
      return false;
    }
    if (!profileGenesisNamingComplete(profile) ||
        isWaitingForHatchCeremony(profile: profile, chat: chat)) {
      return false;
    }
    if (hatchingInProgress || hasStagedHatchPayload) {
      return false;
    }
    if (chat.showingQuestionnaire ||
        chat.pendingGenesisCheck ||
        chat.genesisHatchRevealPending) {
      return false;
    }
    if (settingsOpen) {
      return false;
    }
    if (!mapHomeSurfaceActive) {
      return false;
    }
    if (!walkthrough.hydrated ||
        !walkthrough.isProductTourDone ||
        walkthrough.attributesCoachDone ||
        walkthrough.flow != PostTabInviteFlow.idle) {
      return false;
    }
    return true;
  }

  /// Halo-only steps that must not keep running after the user picks Phone.
  static const Set<NoaTutorialStep> haloStepsAbortedByPhoneMode = {
    NoaTutorialStep.haloPairMode,
    NoaTutorialStep.haloOpenSettings,
    NoaTutorialStep.scanConnect,
    NoaTutorialStep.haloSpeakerEnroll,
    NoaTutorialStep.haloCloseSettings,
    NoaTutorialStep.phoneStartSession,
    NoaTutorialStep.connectionCheck,
    NoaTutorialStep.connected,
  };

  /// Phone mode during Halo coach: teach close-Settings if the sheet is open,
  /// otherwise finish via the phone path.
  static GlasslessMidCoachAction resolveGlasslessMidCoach({
    required bool tutorialActive,
    required bool haloCoachContext,
    required NoaTutorialStep? currentStep,
    required bool settingsOpen,
  }) {
    if (!tutorialActive || !haloCoachContext) {
      return GlasslessMidCoachAction.none;
    }
    if (!haloStepsAbortedByPhoneMode.contains(currentStep)) {
      return GlasslessMidCoachAction.none;
    }
    if (settingsOpen) {
      return GlasslessMidCoachAction.promptCloseSettings;
    }
    return GlasslessMidCoachAction.finishViaPhone;
  }
}

/// What Halo coach should do when Phone mode turns on mid-flow.
enum GlasslessMidCoachAction { none, finishViaPhone, promptCloseSettings }
