import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';

/// True while a blocking flow owns the screen:
/// - an encounter is pending or running (PvE, PvP, non-combat), or
/// - the Genesis questionnaire or a standalone cinematic is showing, or
/// - the challenge-create wizard is active, or
/// - hatching blast / reveal is playing (blast resize + tab swipe crashes natively), or
/// - settings / notifications / Attributes / friend profile overlay is open, or
/// - the mandatory location gate card is blocking.
///
/// While locked the shell must not allow tab swipes, and the shared map must
/// not accept marker taps or pinch/tab-swipe gestures — including taps that
/// would otherwise fall through Home's transparent layer onto map markers.
///
/// Product-tour phases are NOT part of this lock: passthrough phases must let
/// the taught map gesture through — use [shellTabSwipeLockProvider] for tab
/// swiping and the tour's own AbsorbPointer for blocking coach phases.
final shellInteractionLockProvider = Provider<bool>((ref) {
  return _shellLockFromWatches(ref, includeGrowthHud: true);
});

/// Product-tour phases that must block tab swiping while the taught gesture
/// (pinch / map tap / HUD scroll) stays live. Swipe-teaching and await-home
/// phases are excluded — those need the tab gesture itself.
const Set<PostTabInviteFlow> _tourTabSwipeLockedFlows = {
  PostTabInviteFlow.postGenesisWelcome,
  PostTabInviteFlow.postGenesisSettings,
  PostTabInviteFlow.postGenesisEmbryo,
  PostTabInviteFlow.postGenesisLocalMap,
  PostTabInviteFlow.postGenesisCharacters,
  PostTabInviteFlow.postGenesisPinchGlobal,
  PostTabInviteFlow.postGenesisGlobalSearch,
  PostTabInviteFlow.postGenesisSearchDismiss,
  PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
  PostTabInviteFlow.postGenesisAttributes,
  PostTabInviteFlow.attributesIntro,
  PostTabInviteFlow.attributesScroll,
  PostTabInviteFlow.attributesExit,
  PostTabInviteFlow.miniNodesIntro,
};

/// Pure check used by [shellTabSwipeLockProvider]; exposed for the lock
/// coverage matrix tests.
bool tourFlowLocksTabSwipe(PostTabInviteFlow flow) {
  return _tourTabSwipeLockedFlows.contains(flow);
}

/// Product-tour phases where a map tap must not open Attributes / a friend
/// profile — the taught gesture is pinch or dismiss, not a marker tap.
const Set<PostTabInviteFlow> _tourMarkerTapBlockedFlows = {
  PostTabInviteFlow.postGenesisWelcome,
  PostTabInviteFlow.postGenesisSettings,
  PostTabInviteFlow.postGenesisEmbryo,
  PostTabInviteFlow.postGenesisLocalMap,
  PostTabInviteFlow.postGenesisCharacters,
  PostTabInviteFlow.postGenesisPinchGlobal,
  PostTabInviteFlow.postGenesisGlobalSearch,
  PostTabInviteFlow.postGenesisSearchDismiss,
  PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
  PostTabInviteFlow.postGenesisAttributes,
  PostTabInviteFlow.worldCoaching,
  PostTabInviteFlow.worldPinchGlobal,
  PostTabInviteFlow.worldClusters,
  PostTabInviteFlow.worldPinchLocal,
};

bool tourFlowBlocksMapMarkerTaps(PostTabInviteFlow flow) {
  return _tourMarkerTapBlockedFlows.contains(flow);
}

/// Tab-swipe lock: the full shell lock plus product-tour phases whose step
/// does not teach the tab swipe itself.
final shellTabSwipeLockProvider = Provider<bool>((ref) {
  if (ref.watch(shellInteractionLockProvider)) {
    return true;
  }
  final flow = ref.watch(postTabWalkthroughProvider.select((s) => s.flow));
  return tourFlowLocksTabSwipe(flow);
});

/// Hides the bottom chat input during blocking flows that do not own it.
///
/// The Genesis questionnaire is intentionally excluded — [HomeChatInput] IS
/// the questionnaire answer/naming input.
final shellChatInputLockProvider = Provider<bool>((ref) {
  final showingQuestionnaire = ref.watch(
    chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
  );
  if (showingQuestionnaire) {
    return false;
  }
  // Evolution Q&A and the name prompt: [HomeChatInput] is the answer field,
  // same as Genesis.
  if (ref.watch(
        evolutionNotifierProvider.select((s) => s.isConversationActive),
      ) ||
      ref.watch(
        namePromptNotifierProvider.select((s) => s.isConversationActive),
      )) {
    return false;
  }

  // Standalone cinematic (post-Q4 "generating", hatch moment).
  final cinematicShowing = ref.watch(
    chatOverlayNotifierProvider.select((s) => s.cinematicText != null),
  );
  if (cinematicShowing) {
    return true;
  }

  final hatchingPhase = ref.watch(hatchingStateProvider);
  if (hatchingPhase == HatchingPhase.blasting ||
      hatchingPhase == HatchingPhase.revealingAvatar ||
      hatchingPhase == HatchingPhase.waitingForAvatar) {
    return true;
  }

  if (OnboardingConsentGates.locksShell(
    ref.watch(permissionConsentNotifierProvider),
  )) {
    return true;
  }

  if (ref.watch(locationGateProvider.select((s) => s.blocksApp))) {
    return true;
  }

  // Halo setup hides the input, except its "open Settings" steps: the dock
  // comes up with only the Halo tile (every other lock reason above still
  // wins).
  return ref.watch(
    noaTutorialProvider.select(
      (s) => s.isHaloCoachBlocking && !s.spotlightsHaloTile,
    ),
  );
});

/// Same as [shellInteractionLockProvider] but ignores Attributes HUD.
///
/// Used to auto-close HUD when a *different* blocking flow starts. HUD itself
/// contributes to the full lock, so listening to the full lock would close
/// Attributes the moment it opens.
final shellLockExcludingGrowthHudProvider = Provider<bool>((ref) {
  return _shellLockFromWatches(ref, includeGrowthHud: false);
});

/// Pure shell-lock decision — separated from the Riverpod watches so the
/// coverage matrix is unit-testable ([includeGrowthHud] mirrors the two
/// provider variants).
bool shellLockDecision({
  required bool encounterActive,
  required bool genesisQuestionnaireShowing,
  required bool evolutionActive,
  required bool cinematicShowing,
  required HatchingPhase hatchingPhase,
  required bool consentLocksShell,
  required bool challengeWizardActive,
  required bool settingsOpen,
  required bool growthHudOpen,
  required bool friendProfileOpen,
  required bool locationGateBlocks,
  required bool haloCoachBlocking,
  required bool includeGrowthHud,
  bool npcTalkActive = false,
}) {
  if (encounterActive) {
    return true;
  }
  // An NPC talking owns the screen like an encounter: no map gestures or
  // tab swipe under it.
  if (npcTalkActive) {
    return true;
  }
  if (genesisQuestionnaireShowing) {
    return true;
  }
  if (evolutionActive) {
    return true;
  }
  // Standalone cinematic (post-Q4 "generating…" and hatch-moment copy) —
  // the screen belongs to the narrative, not map/tab gestures.
  if (cinematicShowing) {
    return true;
  }
  if (hatchingPhase == HatchingPhase.blasting ||
      hatchingPhase == HatchingPhase.revealingAvatar ||
      hatchingPhase == HatchingPhase.waitingForAvatar) {
    return true;
  }
  if (consentLocksShell) {
    return true;
  }
  if (challengeWizardActive) {
    return true;
  }
  if (settingsOpen) {
    return true;
  }
  if (includeGrowthHud && growthHudOpen) {
    return true;
  }
  if (friendProfileOpen) {
    return true;
  }
  // Mandatory location gate card is on screen — nothing else is usable.
  if (locationGateBlocks) {
    return true;
  }
  return haloCoachBlocking;
}

bool _shellLockFromWatches(Ref ref, {required bool includeGrowthHud}) {
  return shellLockDecision(
    encounterActive: ref.watch(
      encounterControllerProvider.select(
        (s) => s.isPendingLoad || s.status != EncounterStatus.idle,
      ),
    ),
    genesisQuestionnaireShowing: ref.watch(
      chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
    ),
    evolutionActive:
        ref.watch(
          evolutionNotifierProvider.select((s) => s.isConversationActive),
        ) ||
        ref.watch(
          namePromptNotifierProvider.select((s) => s.isConversationActive),
        ),
    cinematicShowing: ref.watch(
      chatOverlayNotifierProvider.select((s) => s.cinematicText != null),
    ),
    hatchingPhase: ref.watch(hatchingStateProvider),
    consentLocksShell: OnboardingConsentGates.locksShell(
      ref.watch(permissionConsentNotifierProvider),
    ),
    challengeWizardActive: ref.watch(
      challengeWizardProvider.select((s) => s.isActive),
    ),
    settingsOpen: ref.watch(settingsOverlayOpenProvider),
    growthHudOpen: includeGrowthHud && ref.watch(growthHudOpenProvider),
    friendProfileOpen: ref.watch(
      mapMarkerUiProvider.select((s) => s.openProfile != null),
    ),
    locationGateBlocks: ref.watch(
      locationGateProvider.select((s) => s.blocksApp),
    ),
    haloCoachBlocking: ref.watch(
      noaTutorialProvider.select((s) => s.isHaloCoachBlocking),
    ),
    includeGrowthHud: includeGrowthHud,
    npcTalkActive: ref.watch(npcTalkProvider.select((t) => t.isActive)),
  );
}
