import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/providers/characters_coach_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/onboarding/persistence/first_run_order_store.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_local_store.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'post_tab_walkthrough_provider.g.dart';

/// In-app product tour + post-hatch Attributes tour phases.
///
/// The first enum values are kept in their original order so persisted legacy
/// `flowIndex` values from the old invite-based walkthrough can still be read
/// and mapped safely during hydration. Append new values only at the end.
enum PostTabInviteFlow {
  idle,

  /// Legacy: old Home/World invite dialog.
  worldSwipeDialog,

  /// Legacy: old Home/World await swipe.
  worldAwaitSwipe,

  /// Legacy: old Home/World blocking coach.
  worldCoaching,

  /// Active product-tour swipe hint before landing on MiniApps.
  miniSwipeDialog,
  miniAwaitSwipe,
  miniCoaching,

  /// Legacy: old pinch-to-Global phase.
  worldPinchGlobal,

  /// Legacy: old Global clusters phase.
  worldClusters,

  /// Legacy: old pinch-back-to-Local phase.
  worldPinchLocal,

  /// Waiting for the user to be on Home so the product tour can start.
  postGenesisAwaitHome,

  /// Retired (repeated the Welcome step). Kept for the persisted index;
  /// hydrate moves it on to [postGenesisSettings].
  postGenesisLocalMap,

  /// Passthrough pinch hint until Global is reached.
  postGenesisPinchGlobal,

  /// Spotlight Global friend search.
  postGenesisGlobalSearch,

  /// Pre-hatch product-tour stub (usually skips when no avatar key).
  postGenesisAttributes,

  /// Swipe hint shown on MiniApps to return Home.
  postGenesisReturnHomeDialog,
  postGenesisReturnHomeAwait,

  // --- Post-hatch Attributes tour (append-only) ---

  /// Waiting on Home before opening Growth HUD.
  attributesAwaitHome,

  /// Blocking coach on Attributes card (HUD already open).
  attributesIntro,

  /// Passthrough: user must scroll Attributes.
  attributesScroll,

  /// Retired (the leaderboard pages are gone). Kept for the persisted index;
  /// hydrate moves it on to [attributesExit].
  attributesSwipeLeaderboard,

  /// Passthrough: user must close the HUD.
  attributesExit,

  /// Tap the map to dismiss the focused friend-search field.
  postGenesisSearchDismiss,

  /// Pinch back from Global to Local after search.
  postGenesisPinchLocalAfterSearch,

  /// Retired (the leaderboard pages are gone). Kept for the persisted index;
  /// hydrate moves it on to [attributesExit].
  attributesSwipeWorldwide,

  // --- First page-tour steps (append-only) ---

  /// Tap-to-continue: "This is Home" on the map.
  postGenesisWelcome,

  /// Retired (embryo spotlight dropped from the tour). Kept for the persisted
  /// index; hydrate moves it on to [postGenesisSettings].
  postGenesisEmbryo,

  /// Retired (no characters exist before the hatch). Kept for the persisted
  /// index; hydrate moves it on to [postGenesisPinchGlobal].
  postGenesisCharacters,

  /// Tap-to-continue: the dock's Halo tile opens Settings; models download to the
  /// phone (privacy). Follows [postGenesisWelcome].
  postGenesisSettings,

  /// "MiniApp building blocks" sheet on MiniApps, after the MiniApps coach
  /// and before the swipe back Home. The MiniApps page shows it.
  miniNodesIntro,
}

/// Tap-to-continue intro steps at the start of the page tour, in order.
/// Each resumes on the same step after an app kill. ([postGenesisLocalMap]
/// is retired — it repeated Welcome.)
const List<PostTabInviteFlow> kTourIntroFlows = [
  PostTabInviteFlow.postGenesisWelcome,
  PostTabInviteFlow.postGenesisSettings,
];

bool isTourIntroFlow(PostTabInviteFlow flow) => kTourIntroFlows.contains(flow);

bool shouldSkipToAttributesFromPrematurePinchLocal(PostTabInviteFlow flow) {
  return flow == PostTabInviteFlow.postGenesisPinchGlobal ||
      flow == PostTabInviteFlow.postGenesisGlobalSearch ||
      flow == PostTabInviteFlow.postGenesisSearchDismiss;
}

/// Growth HUD must stay open for these Attributes substeps (not [attributesAwaitHome]).
bool isAttributesHudTourFlow(PostTabInviteFlow flow) {
  return flow == PostTabInviteFlow.attributesIntro ||
      flow == PostTabInviteFlow.attributesScroll ||
      flow == PostTabInviteFlow.attributesExit;
}

/// Halo onboarded + avatar named.
bool isOnboardedNamedAccount({
  required bool isUserOnboarded,
  required bool isGenesisCompleted,
}) {
  return isUserOnboarded && isGenesisCompleted;
}

/// Named account on a new install with no local tour progress.
///
/// The tour runs after naming, so an onboarded account that is not named yet
/// is still mid first run and must keep its tour. [onboardedFlippedThisSession]
/// is true when setup or naming finished during this app session.
bool shouldSkipPostTabToursForReturningUser({
  required bool isUserOnboarded,
  required bool isAvatarNamed,
  required bool neverStarted,
  required bool onboardedFlippedThisSession,
}) {
  return isUserOnboarded &&
      isAvatarNamed &&
      neverStarted &&
      !onboardedFlippedThisSession;
}

/// Local post-tab slice never started (typical for older store accounts).
bool isPostTabWalkthroughNeverStarted({
  required bool worldCoachDone,
  required bool miniCoachDone,
  required bool attributesCoachDone,
  required bool worldInviteCleared,
  required bool miniInviteCleared,
  required int? flowIndex,
}) {
  return !worldCoachDone &&
      !miniCoachDone &&
      !attributesCoachDone &&
      !worldInviteCleared &&
      !miniInviteCleared &&
      flowIndex == null;
}

const Set<PostTabInviteFlow> kAttributesTourFlows = {
  PostTabInviteFlow.attributesAwaitHome,
  PostTabInviteFlow.attributesIntro,
  PostTabInviteFlow.attributesScroll,
  PostTabInviteFlow.attributesExit,
};

const Set<PostTabInviteFlow> _legacyWorldFlows = {
  PostTabInviteFlow.worldSwipeDialog,
  PostTabInviteFlow.worldAwaitSwipe,
  PostTabInviteFlow.worldCoaching,
  PostTabInviteFlow.worldPinchGlobal,
  PostTabInviteFlow.worldClusters,
  PostTabInviteFlow.worldPinchLocal,
};

/// Blocking coach phases that cannot be shown again as-is on a cold start
/// (the map opens on Local, so Global search needs the pinch first). Tap
/// intro steps are not here — they resume on the same step.
const Set<PostTabInviteFlow> _productBlockingCoachFlows = {
  PostTabInviteFlow.worldCoaching,
  PostTabInviteFlow.miniCoaching,
  PostTabInviteFlow.postGenesisGlobalSearch,
  PostTabInviteFlow.postGenesisAttributes,
};

PostTabInviteFlow flowFromPostTabPersistSlice(
  PostTabWalkthroughPersistSlice slice,
) {
  final i = slice.flowIndex;
  if (i == null) {
    return PostTabInviteFlow.idle;
  }
  if (i < 0 || i >= PostTabInviteFlow.values.length) {
    return PostTabInviteFlow.idle;
  }
  return PostTabInviteFlow.values[i];
}

/// Rewinds unsafe persisted mid-tour states on cold start.
PostTabInviteFlow normalizeHydratedPostTabFlow(
  PostTabWalkthroughPersistSlice slice,
) {
  var flow = flowFromPostTabPersistSlice(slice);

  // Retired tour steps resume on the step that now follows them.
  if (flow == PostTabInviteFlow.postGenesisEmbryo ||
      flow == PostTabInviteFlow.postGenesisLocalMap) {
    flow = PostTabInviteFlow.postGenesisSettings;
  }
  if (flow == PostTabInviteFlow.postGenesisCharacters) {
    flow = PostTabInviteFlow.postGenesisPinchGlobal;
  }
  if (flow == PostTabInviteFlow.attributesSwipeLeaderboard ||
      flow == PostTabInviteFlow.attributesSwipeWorldwide) {
    flow = PostTabInviteFlow.attributesExit;
  }

  if (_legacyWorldFlows.contains(flow)) {
    if (slice.worldCoachDone) {
      flow = slice.miniCoachDone
          ? PostTabInviteFlow.idle
          : PostTabInviteFlow.miniSwipeDialog;
    } else {
      flow = PostTabInviteFlow.postGenesisAwaitHome;
    }
  }

  // The swipe hint is only drawn when entering the dialog step — resume
  // there so "Swipe to MiniApps" is back on screen, never a silent wait.
  if (flow == PostTabInviteFlow.miniAwaitSwipe) {
    flow = PostTabInviteFlow.miniSwipeDialog;
  }

  if (_productBlockingCoachFlows.contains(flow)) {
    if (flow == PostTabInviteFlow.miniCoaching) {
      flow = PostTabInviteFlow.miniSwipeDialog;
    } else if (flow == PostTabInviteFlow.postGenesisGlobalSearch &&
        !slice.worldCoachDone) {
      // Map reopens on Local — pinch to Global again, then search.
      flow = PostTabInviteFlow.postGenesisPinchGlobal;
    } else if (flow == PostTabInviteFlow.postGenesisAttributes) {
      // Old embryo spotlight after pinch-back: the tour now goes straight on
      // to MiniApps (the embryo is shown at the start of the tour).
      flow = slice.miniCoachDone
          ? PostTabInviteFlow.idle
          : PostTabInviteFlow.miniSwipeDialog;
    } else if (slice.worldCoachDone) {
      flow = slice.miniCoachDone
          ? PostTabInviteFlow.idle
          : PostTabInviteFlow.miniSwipeDialog;
    } else {
      flow = PostTabInviteFlow.postGenesisAwaitHome;
    }
  }

  if (flow == PostTabInviteFlow.postGenesisPinchGlobal &&
      slice.worldCoachDone) {
    flow = slice.miniCoachDone
        ? PostTabInviteFlow.idle
        : PostTabInviteFlow.miniSwipeDialog;
  }

  // The building-blocks sheet only shows on MiniApps; a cold start opens
  // Home, so go on to the swipe back.
  if (flow == PostTabInviteFlow.postGenesisReturnHomeDialog ||
      flow == PostTabInviteFlow.miniNodesIntro) {
    flow = PostTabInviteFlow.postGenesisReturnHomeAwait;
  }

  if (flow == PostTabInviteFlow.postGenesisSearchDismiss) {
    flow = PostTabInviteFlow.postGenesisPinchLocalAfterSearch;
  }

  // Product tour complete → clear product mid-flows, keep attributes mid-tour.
  if (slice.miniCoachDone && !kAttributesTourFlows.contains(flow)) {
    flow = PostTabInviteFlow.idle;
  }

  if (slice.attributesCoachDone && kAttributesTourFlows.contains(flow)) {
    flow = PostTabInviteFlow.idle;
  }

  // Blocking Attributes HUD coach cannot resume mid-HUD — restart at Home.
  if (isAttributesHudTourFlow(flow)) {
    flow = PostTabInviteFlow.attributesAwaitHome;
  }

  if (slice.worldCoachDone &&
      slice.miniCoachDone &&
      slice.attributesCoachDone) {
    flow = PostTabInviteFlow.idle;
  }

  return flow;
}

class PostTabWalkthroughState {
  final PostTabInviteFlow flow;
  final bool worldCoachDone;
  final bool miniCoachDone;

  /// Marks that the Home/Global portion has started or finished.
  final bool worldInviteCleared;

  /// Marks that the MiniApps portion has started or finished.
  final bool miniInviteCleared;

  /// Post-hatch Attributes tour finished.
  final bool attributesCoachDone;

  final bool hydrated;

  const PostTabWalkthroughState({
    this.flow = PostTabInviteFlow.idle,
    this.worldCoachDone = false,
    this.miniCoachDone = false,
    this.worldInviteCleared = false,
    this.miniInviteCleared = false,
    this.attributesCoachDone = false,
    this.hydrated = false,
  });

  PostTabWalkthroughState copyWith({
    PostTabInviteFlow? flow,
    bool? worldCoachDone,
    bool? miniCoachDone,
    bool? worldInviteCleared,
    bool? miniInviteCleared,
    bool? attributesCoachDone,
    bool? hydrated,
  }) {
    return PostTabWalkthroughState(
      flow: flow ?? this.flow,
      worldCoachDone: worldCoachDone ?? this.worldCoachDone,
      miniCoachDone: miniCoachDone ?? this.miniCoachDone,
      worldInviteCleared: worldInviteCleared ?? this.worldInviteCleared,
      miniInviteCleared: miniInviteCleared ?? this.miniInviteCleared,
      attributesCoachDone: attributesCoachDone ?? this.attributesCoachDone,
      hydrated: hydrated ?? this.hydrated,
    );
  }

  /// True only for [TutorialCoachMark] phases that need shell AbsorbPointer.
  /// Pinch/swipe/scroll passthrough phases stay false so gestures reach the UI.
  bool get isTabCoachActive =>
      flow == PostTabInviteFlow.worldCoaching ||
      flow == PostTabInviteFlow.miniCoaching ||
      isTourIntroFlow(flow) ||
      flow == PostTabInviteFlow.postGenesisGlobalSearch ||
      flow == PostTabInviteFlow.postGenesisAttributes;

  bool get isWorldMapTourActive =>
      flow == PostTabInviteFlow.worldCoaching ||
      flow == PostTabInviteFlow.worldPinchGlobal ||
      flow == PostTabInviteFlow.worldClusters ||
      flow == PostTabInviteFlow.worldPinchLocal ||
      isTourIntroFlow(flow) ||
      flow == PostTabInviteFlow.postGenesisPinchGlobal ||
      flow == PostTabInviteFlow.postGenesisGlobalSearch ||
      flow == PostTabInviteFlow.postGenesisSearchDismiss ||
      flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch ||
      flow == PostTabInviteFlow.postGenesisAttributes;

  bool get isProductTourDone => worldCoachDone && miniCoachDone;

  /// Everything before the hatch is done: the page tour (Attributes waits
  /// for a named avatar). Genesis and setup follow this.
  bool get isPreHatchTourComplete =>
      hydrated && isProductTourDone && flow == PostTabInviteFlow.idle;

  /// Client post-tab walkthrough fully finished — no coaches or tours should run.
  bool get isPostTabWalkthroughComplete =>
      hydrated &&
      isProductTourDone &&
      attributesCoachDone &&
      flow == PostTabInviteFlow.idle;

  /// True while any post-tab coach flow is active (product or Attributes).
  bool get isPostTabWalkthroughActive => flow != PostTabInviteFlow.idle;

  /// Hatch must wait until the mandatory page tour finishes (and not interrupt
  /// an active coach). Aligns inbox Avatar Ready with [canStartQueuedHatch].
  bool get blocksHatchForMapGesture {
    if (!hydrated) {
      return false;
    }
    if (!isProductTourDone) {
      return true;
    }
    // Product or Attributes coach is up — do not steal the screen.
    return flow != PostTabInviteFlow.idle;
  }

  bool get isAttributesTourActive =>
      flow == PostTabInviteFlow.attributesAwaitHome ||
      flow == PostTabInviteFlow.attributesIntro ||
      flow == PostTabInviteFlow.attributesScroll ||
      flow == PostTabInviteFlow.attributesExit;
}

@Riverpod(keepAlive: true)
class PostTabWalkthrough extends _$PostTabWalkthrough {
  static final _log = Logger('PostTabWalkthrough');

  bool _haloOnboardedThisSession = false;

  @override
  PostTabWalkthroughState build() {
    ref.listen<String?>(appStateManagerProvider.select((s) => s.userId), (
      previous,
      next,
    ) {
      if (previous == next) {
        return;
      }
      _haloOnboardedThisSession = false;
      unawaited(_reloadForUserId(next));
    });

    // Profile often arrives after MMKV hydrate — skip tours for old accounts
    // that never started client post-tab (do not interrupt new-user Attributes).
    ref.listen(profileProvider, (previous, next) {
      final profile = next.asData?.value ?? next.value;
      if (profile == null || !state.hydrated) {
        return;
      }
      final previousProfile = previous?.asData?.value ?? previous?.value;
      _maybeSkipPostTabForReturningUser(
        profile,
        previousProfile: previousProfile,
      );
    });

    Future.microtask(() {
      final uid = ref.read(appStateManagerProvider).userId;
      unawaited(_reloadForUserId(uid));
    });

    return const PostTabWalkthroughState(hydrated: false);
  }

  PostTabInviteFlow _flowFromSlice(PostTabWalkthroughPersistSlice s) {
    return flowFromPostTabPersistSlice(s);
  }

  PostTabWalkthroughPersistSlice _sliceFromUi(PostTabWalkthroughState s) {
    return PostTabWalkthroughPersistSlice(
      worldCoachDone: s.worldCoachDone,
      miniCoachDone: s.miniCoachDone,
      worldInviteCleared: s.worldInviteCleared,
      miniInviteCleared: s.miniInviteCleared,
      attributesCoachDone: s.attributesCoachDone,
      flowIndex: s.flow == PostTabInviteFlow.idle ? null : s.flow.index,
    );
  }

  static PostTabWalkthroughState _postTabDisabledState({
    required bool hydrated,
  }) {
    return PostTabWalkthroughState(
      hydrated: hydrated,
      worldCoachDone: true,
      miniCoachDone: true,
      worldInviteCleared: true,
      miniInviteCleared: true,
      attributesCoachDone: true,
    );
  }

  PostTabInviteFlow _normalizeHydratedFlow(
    PostTabWalkthroughPersistSlice slice,
  ) {
    return normalizeHydratedPostTabFlow(slice);
  }

  Future<void> _reloadForUserId(String? userId) async {
    if (!ref.mounted) {
      return;
    }
    try {
      if (userId == null || userId.isEmpty) {
        state = const PostTabWalkthroughState(hydrated: true);
        return;
      }

      if (!kTutorialOnboardingEnabled) {
        state = _postTabDisabledState(hydrated: true);
        _log.info(
          'Post-tab walkthrough skipped (kTutorialOnboardingEnabled=false)',
        );
        return;
      }

      final bundle = await OnboardingProgressLocalStore.loadBundle(userId);
      final slice = bundle.postTabWalkthrough;
      final profile = ref.read(profileProvider).value;
      final neverStarted = isPostTabWalkthroughNeverStarted(
        worldCoachDone: slice.worldCoachDone,
        miniCoachDone: slice.miniCoachDone,
        attributesCoachDone: slice.attributesCoachDone,
        worldInviteCleared: slice.worldInviteCleared,
        miniInviteCleared: slice.miniInviteCleared,
        flowIndex: slice.flowIndex,
      );
      final skipReturning = shouldSkipPostTabToursForReturningUser(
        isUserOnboarded: profile?.isUserOnboarded ?? false,
        isAvatarNamed: profileGenesisNamingComplete(profile),
        neverStarted: neverStarted,
        onboardedFlippedThisSession: _haloOnboardedThisSession,
      );

      if (skipReturning) {
        state = _postTabDisabledState(hydrated: true);
        _persist();
        _log.info('Skipped post-tab tours for returning onboarded account');
        // Same account, same fresh install: the "+" and Characters spotlights
        // are local-only flags too and would otherwise come back.
        ref.read(charactersCoachProvider.notifier).skipForReturningAccount();
        return;
      }

      final attributesDone = slice.attributesCoachDone;

      final normalizedSlice = PostTabWalkthroughPersistSlice(
        worldCoachDone: slice.worldCoachDone,
        miniCoachDone: slice.miniCoachDone,
        worldInviteCleared: slice.worldInviteCleared,
        miniInviteCleared: slice.miniInviteCleared,
        attributesCoachDone: attributesDone,
        flowIndex: attributesDone ? null : slice.flowIndex,
      );
      var flow = _normalizeHydratedFlow(normalizedSlice);
      // Attributes is a post-hatch tour now: an older
      // pre-hatch save resumes after naming instead of on the embryo.
      if (kAttributesTourFlows.contains(flow) &&
          !profileGenesisNamingComplete(profile)) {
        flow = PostTabInviteFlow.idle;
      }

      state = PostTabWalkthroughState(
        flow: flow,
        worldCoachDone: slice.worldCoachDone,
        miniCoachDone: slice.miniCoachDone,
        worldInviteCleared: slice.worldInviteCleared,
        miniInviteCleared: slice.miniInviteCleared,
        attributesCoachDone: attributesDone,
        hydrated: true,
      );

      if (flow != _flowFromSlice(slice) ||
          attributesDone != slice.attributesCoachDone) {
        _persist();
      }

      _log.fine(
        'Post-tab hydrated (user scoped): '
        '${state.flow}, worldCoach=${slice.worldCoachDone}, '
        'attributesDone=${slice.attributesCoachDone}',
      );
    } catch (e, st) {
      _log.warning('Failed to hydrate post-tab walkthrough: $e\n$st');
      state = state.copyWith(hydrated: true);
    }
  }

  void _maybeSkipPostTabForReturningUser(
    UserProfileDetail profile, {
    UserProfileDetail? previousProfile,
  }) {
    if (!profile.isUserOnboarded) {
      return;
    }
    if (state.isPostTabWalkthroughComplete) {
      return;
    }

    final justOnboarded =
        previousProfile != null &&
        !previousProfile.isUserOnboarded &&
        profile.isUserOnboarded;
    final justNamed =
        previousProfile != null &&
        !profileGenesisNamingComplete(previousProfile) &&
        profileGenesisNamingComplete(profile);
    if (justOnboarded || justNamed) {
      _haloOnboardedThisSession = true;
    }

    final neverStarted = isPostTabWalkthroughNeverStarted(
      worldCoachDone: state.worldCoachDone,
      miniCoachDone: state.miniCoachDone,
      attributesCoachDone: state.attributesCoachDone,
      worldInviteCleared: state.worldInviteCleared,
      miniInviteCleared: state.miniInviteCleared,
      flowIndex: state.flow == PostTabInviteFlow.idle ? null : state.flow.index,
    );
    if (shouldSkipPostTabToursForReturningUser(
      isUserOnboarded: true,
      isAvatarNamed: profileGenesisNamingComplete(profile),
      neverStarted: neverStarted,
      onboardedFlippedThisSession: _haloOnboardedThisSession,
    )) {
      state = _postTabDisabledState(hydrated: true);
      _persist();
      _log.info(
        'Skipped post-tab tours after profile load (returning account)',
      );
      ref.read(charactersCoachProvider.notifier).skipForReturningAccount();
    }
  }

  void _persist() {
    final uid = ref.read(appStateManagerProvider).userId;
    if (uid == null || uid.isEmpty) {
      return;
    }
    unawaited(
      OnboardingProgressLocalStore.savePostTabSlice(uid, _sliceFromUi(state)),
    );
  }

  /// Safety net when local tours finish but the server never got
  /// [isUserOnboarded] (e.g. PATCH failed during Halo coach).
  ///
  /// New accounts take the tours before setup — never mark them onboarded
  /// here, or Halo / phone setup would never start.
  void _ensureServerOnboardingComplete() {
    if (!kTutorialOnboardingEnabled) {
      return;
    }
    if (!ref.read(noaTutorialProvider).isFullyDone) {
      return;
    }
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null || userId.isEmpty) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile?.isUserOnboarded == true) {
      return;
    }
    unawaited(ref.read(appStateManagerProvider.notifier).completeOnboarding());
  }

  void maybeStartProductTour() {
    if (state.isProductTourDone || state.isPostTabWalkthroughComplete) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    final neverStarted = isPostTabWalkthroughNeverStarted(
      worldCoachDone: state.worldCoachDone,
      miniCoachDone: state.miniCoachDone,
      attributesCoachDone: state.attributesCoachDone,
      worldInviteCleared: state.worldInviteCleared,
      miniInviteCleared: state.miniInviteCleared,
      flowIndex: state.flow == PostTabInviteFlow.idle ? null : state.flow.index,
    );
    if (shouldSkipPostTabToursForReturningUser(
      isUserOnboarded: profile?.isUserOnboarded ?? false,
      isAvatarNamed: profileGenesisNamingComplete(profile),
      neverStarted: neverStarted,
      onboardedFlippedThisSession: _haloOnboardedThisSession,
    )) {
      state = _postTabDisabledState(hydrated: true);
      _persist();
      _log.info('Skipped product tour start for returning onboarded account');
      ref.read(charactersCoachProvider.notifier).skipForReturningAccount();
      return;
    }
    if (!OnboardingFlowGates.canStartProductTour(
      profile: profile,
      consent: ref.read(permissionConsentNotifierProvider),
      tutorial: ref.read(noaTutorialProvider),
      chat: ref.read(chatOverlayNotifierProvider),
      walkthrough: state,
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      mapHomeSurfaceActive: ref.read(mapHomeSurfaceActiveProvider),
      tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
      locationBlocksApp: !ref.read(locationGateProvider).isAnswered,
    )) {
      return;
    }
    if (_maybeStartShortFirstRun(neverStarted: neverStarted)) {
      return;
    }
    state = state.copyWith(
      flow: PostTabInviteFlow.postGenesisAwaitHome,
      worldInviteCleared: true,
    );
    _persist();
    _log.info('Product tour queued');
  }

  /// A fresh account skips the page tours entirely: Genesis Q1–Q4 start next,
  /// then setup and the first-run guide (which ends with MiniApps and the
  /// map card). Map, MiniApps and Attributes are learned on first use.
  ///
  /// Only for an account that has not started anything yet — one already in
  /// the tour, setup or the guide keeps the older order.
  bool _maybeStartShortFirstRun({required bool neverStarted}) {
    final uid = ref.read(appStateManagerProvider).userId;
    if (uid == null || uid.isEmpty) {
      return false;
    }
    final fresh =
        neverStarted &&
        !ref.read(noaTutorialProvider).hasStartedSetup &&
        FirstRunOrderStore.guideNotStarted(uid);
    if (!fresh && !FirstRunOrderStore.isShortOrder(uid)) {
      return false;
    }
    FirstRunOrderStore.markShortOrder(uid);
    state = _postTabDisabledState(hydrated: true);
    _persist();
    // The closing map card covers Play and Characters.
    ref.read(charactersCoachProvider.notifier).skipForReturningAccount();
    _log.info('Short first run: page tours skipped, Genesis next');
    return true;
  }

  void maybeStartAttributesTour() {
    if (state.attributesCoachDone || state.isPostTabWalkthroughComplete) {
      return;
    }
    if (!OnboardingFlowGates.canStartAttributesTour(
      profile: ref.read(profileProvider).value,
      consent: ref.read(permissionConsentNotifierProvider),
      tutorial: ref.read(noaTutorialProvider),
      chat: ref.read(chatOverlayNotifierProvider),
      walkthrough: state,
      settingsOpen: ref.read(settingsOverlayOpenProvider),
      mapHomeSurfaceActive: ref.read(mapHomeSurfaceActiveProvider),
      tutorialOnboardingEnabled: kTutorialOnboardingEnabled,
    )) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.attributesAwaitHome);
    _persist();
    _log.info('Attributes tour queued');
  }

  /// On Home: the tour opens with the Welcome step.
  void markEnteringTourWelcome() {
    if (state.flow != PostTabInviteFlow.postGenesisAwaitHome) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.postGenesisWelcome);
    _persist();
  }

  /// Moves one tap intro step forward (Welcome → Settings → pinch to
  /// Global). No-op unless [from] is the live step, so
  /// a late or duplicate tap can never skip a step.
  void advanceTourIntro(PostTabInviteFlow from) {
    if (state.flow != from || !isTourIntroFlow(from)) {
      return;
    }
    final i = kTourIntroFlows.indexOf(from);
    final next = i + 1 < kTourIntroFlows.length
        ? kTourIntroFlows[i + 1]
        : PostTabInviteFlow.postGenesisPinchGlobal;
    state = state.copyWith(flow: next);
    _persist();
  }

  void markPostGenesisGlobalSearch() {
    if (state.flow != PostTabInviteFlow.postGenesisPinchGlobal) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.postGenesisGlobalSearch);
    _persist();
  }

  void markPostGenesisSearchDismiss() {
    if (state.flow != PostTabInviteFlow.postGenesisGlobalSearch) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.postGenesisSearchDismiss);
    _persist();
  }

  void markPostGenesisPinchLocalAfterSearch() {
    if (state.flow != PostTabInviteFlow.postGenesisSearchDismiss &&
        state.flow != PostTabInviteFlow.postGenesisGlobalSearch) {
      return;
    }
    state = state.copyWith(
      flow: PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
    );
    _persist();
  }

  /// Skip-this-step from the journey orchestrator. Advances the presenter
  /// flow without faking hatch or marking the post-hatch Attributes tour done.
  void skipSharedTourStep(OnboardingJourneyStep step) {
    switch (step) {
      case OnboardingJourneyStep.localMap:
        if (state.flow == PostTabInviteFlow.postGenesisAwaitHome ||
            isTourIntroFlow(state.flow)) {
          state = state.copyWith(
            flow: PostTabInviteFlow.postGenesisPinchGlobal,
          );
          _persist();
        }
        break;
      case OnboardingJourneyStep.pinchGlobal:
        if (state.flow == PostTabInviteFlow.postGenesisPinchGlobal ||
            isTourIntroFlow(state.flow)) {
          // The pinch did not register — take them to Global so the search
          // step that follows is on the map it talks about.
          ref
              .read(mapZoomLevelNotifierProvider.notifier)
              .setLevel(MapZoomLevel.global);
          state = state.copyWith(
            flow: PostTabInviteFlow.postGenesisGlobalSearch,
          );
          _persist();
        }
        break;
      case OnboardingJourneyStep.globalSearch:
        if (state.flow == PostTabInviteFlow.postGenesisGlobalSearch ||
            state.flow == PostTabInviteFlow.postGenesisSearchDismiss) {
          state = state.copyWith(
            flow: PostTabInviteFlow.postGenesisPinchLocalAfterSearch,
          );
          _persist();
        }
        break;
      case OnboardingJourneyStep.pinchLocal:
        // Back to Local first: the MiniApps swipe must never be taught over
        // the Global map.
        ref.read(mapZoomLevelNotifierProvider.notifier).enterHomeTab();
        beginMiniSwipeFromProductTour();
        break;
      case OnboardingJourneyStep.miniSwipe:
        if (state.flow == PostTabInviteFlow.miniSwipeDialog ||
            state.flow == PostTabInviteFlow.miniAwaitSwipe) {
          state = state.copyWith(flow: PostTabInviteFlow.miniCoaching);
          _persist();
        }
        break;
      case OnboardingJourneyStep.miniCoach:
        beginReturnHomeSwipe();
        break;
      case OnboardingJourneyStep.returnHome:
        completeProductTour();
        break;
      default:
        break;
    }
  }

  /// Map part of the tour is done (back on Local) — MiniApps comes next.
  void beginMiniSwipeFromProductTour() {
    if (state.flow != PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
        state.flow != PostTabInviteFlow.postGenesisAttributes &&
        state.flow != PostTabInviteFlow.attributesExit &&
        !shouldSkipToAttributesFromPrematurePinchLocal(state.flow)) {
      return;
    }
    state = state.copyWith(
      flow: PostTabInviteFlow.miniSwipeDialog,
      worldCoachDone: true,
      worldInviteCleared: true,
      miniInviteCleared: true,
    );
    _persist();
  }

  void onMiniSwipeDialogDismissed() {
    if (state.flow != PostTabInviteFlow.miniSwipeDialog) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.miniAwaitSwipe);
    _persist();
  }

  void markEnteringMiniCoach() {
    if (state.flow != PostTabInviteFlow.miniAwaitSwipe) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.miniCoaching);
    _persist();
  }

  /// MiniApps coach done → the building-blocks sheet.
  void beginMiniNodesIntro() {
    if (state.flow != PostTabInviteFlow.miniCoaching) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.miniNodesIntro);
    _persist();
  }

  /// Building-blocks sheet closed (or the MiniApps step skipped) → swipe
  /// back Home.
  void beginReturnHomeSwipe() {
    if (state.flow != PostTabInviteFlow.miniCoaching &&
        state.flow != PostTabInviteFlow.miniNodesIntro) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.postGenesisReturnHomeDialog);
    _persist();
  }

  void onReturnHomeSwipeDialogDismissed() {
    if (state.flow != PostTabInviteFlow.postGenesisReturnHomeDialog) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.postGenesisReturnHomeAwait);
    _persist();
  }

  void completeProductTour() {
    if (state.isProductTourDone && state.flow == PostTabInviteFlow.idle) {
      return;
    }
    state = state.copyWith(
      flow: PostTabInviteFlow.idle,
      worldCoachDone: true,
      miniCoachDone: true,
      worldInviteCleared: true,
      miniInviteCleared: true,
    );
    _persist();
    _ensureServerOnboardingComplete();
  }

  void markEnteringAttributesIntro() {
    if (state.flow != PostTabInviteFlow.attributesAwaitHome) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.attributesIntro);
    _persist();
  }

  void markAttributesScroll() {
    if (state.flow != PostTabInviteFlow.attributesIntro) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.attributesScroll);
    _persist();
  }

  void markAttributesExit() {
    if (state.flow != PostTabInviteFlow.attributesScroll &&
        state.flow != PostTabInviteFlow.attributesIntro) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.attributesExit);
    _persist();
  }

  void completeAttributesTour() {
    if (state.attributesCoachDone && state.flow == PostTabInviteFlow.idle) {
      return;
    }
    state = state.copyWith(
      flow: PostTabInviteFlow.idle,
      attributesCoachDone: true,
    );
    _persist();
    _ensureServerOnboardingComplete();
    _log.info('Attributes tour complete');
  }

  /// If the user exits mid-flow without finishing coach marks (e.g. route change).
  void abortActiveFlowToIdle() {
    if (state.flow == PostTabInviteFlow.idle) {
      return;
    }
    state = state.copyWith(flow: PostTabInviteFlow.idle);
    _persist();
  }
}
