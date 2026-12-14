import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/settings_privacy_tour_step_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/onboarding/providers/coach_walkthrough_search_focus_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/onboarding/services/home_coach_mark_service.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';

/// Invisible host for the page tour (Home intro, maps, MiniApps) and the
/// Attributes tour. Shows one coach at a time, in order; every step ends on
/// a tap, the taught gesture, or a late SKIP.
class TabWalkthroughHost extends ConsumerStatefulWidget {
  const TabWalkthroughHost({super.key});

  @override
  ConsumerState<TabWalkthroughHost> createState() => _TabWalkthroughHostState();
}

class _TabWalkthroughHostState extends ConsumerState<TabWalkthroughHost> {
  static final _log = Logger('TabWalkthroughHost');

  /// Home hosts the live map and avatar.
  static const int _kHomeTabIndex = 0;
  static const int _kMiniAppsTabIndex = 1;

  late final PageController _pageController;
  int _pageAttachRetries = 0;
  static const int _kMaxPageAttachRetries = 120;
  VoidCallback? _pageTick;

  /// Intro step whose coach is on screen (or about to be). Cleared when the
  /// coach is closed without a tap so the same step shows again.
  PostTabInviteFlow? _tourIntroShownFor;
  bool _globalMapCoachScheduled = false;
  bool _globalSearchCoachScheduled = false;
  bool _searchDismissShown = false;
  bool _pinchLocalShown = false;
  bool _miniCoachScheduled = false;
  bool _pinchGlobalShown = false;
  bool _attributesHudIntroScheduled = false;
  bool _attributesScrollHintShown = false;
  bool _attributesExitHintShown = false;
  bool _tapAvatarHintShown = false;
  bool _attributesHudReopenScheduled = false;

  /// Held from initState: `ref` must not be read in dispose.
  late final SettingsPrivacyTourStepNotifier _privacyTourStep;

  @override
  void initState() {
    super.initState();
    _privacyTourStep = ref.read(settingsPrivacyTourStepProvider.notifier);
    _pageController = ref.read(pageControllerProvider);
    _pageTick = _onPageTick;
    _pageController.addListener(_pageTick!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _onPageTick();
      }
    });
  }

  @override
  void dispose() {
    _pageController.removeListener(_pageTick!);
    // Never leave the Settings AI section pinned open past this host.
    _privacyTourStep.set(false);
    super.dispose();
  }

  void _resetPhaseFlags() {
    _tourIntroShownFor = null;
    _globalMapCoachScheduled = false;
    _globalSearchCoachScheduled = false;
    _searchDismissShown = false;
    _pinchLocalShown = false;
    _miniCoachScheduled = false;
    _pinchGlobalShown = false;
    _attributesHudIntroScheduled = false;
    _attributesScrollHintShown = false;
    _attributesExitHintShown = false;
    _tapAvatarHintShown = false;
    _attributesHudReopenScheduled = false;
  }

  void _scheduleAttributesHudReopen() {
    if (_attributesHudReopenScheduled || !mounted) {
      return;
    }
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (!walkthrough.hydrated ||
        walkthrough.isPostTabWalkthroughComplete ||
        walkthrough.attributesCoachDone) {
      return;
    }
    if (!isAttributesHudTourFlow(walkthrough.flow)) {
      return;
    }
    _attributesHudReopenScheduled = true;
    Future<void>.delayed(kTourUiSettle, () {
      _attributesHudReopenScheduled = false;
      if (!mounted) {
        return;
      }
      final flow = ref.read(postTabWalkthroughProvider).flow;
      if (!isAttributesHudTourFlow(flow)) {
        return;
      }
      ref.read(growthHudOpenProvider.notifier).open();
      _rePresentAttributesHudStep(flow);
    });
  }

  void _rePresentAttributesHudStep(PostTabInviteFlow flow) {
    if (!mounted) {
      return;
    }
    HomeCoachMarkService.dismissActiveCoach();
    HomeCoachMarkService.dismissActiveSwipeHint();
    switch (flow) {
      case PostTabInviteFlow.attributesIntro:
        _attributesHudIntroScheduled = false;
        _kickAttributesHudIntro();
      case PostTabInviteFlow.attributesScroll:
        _bypassAttributesScrollToSwipe();
      case PostTabInviteFlow.attributesExit:
        _attributesExitHintShown = false;
        _showAttributesExitHint();
      default:
        break;
    }
  }

  void _onPageTick() {
    if (!mounted) {
      return;
    }
    if (!kTutorialOnboardingEnabled) {
      return;
    }
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (!walkthrough.hydrated || walkthrough.isPostTabWalkthroughComplete) {
      return;
    }
    var flow = walkthrough.flow;
    final page = _pageController.page;
    if (page == null) {
      // PageView not attached yet (cold start) — try again next frame so a
      // resumed step never waits for a user gesture to appear.
      if (_pageAttachRetries < _kMaxPageAttachRetries) {
        _pageAttachRetries++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _onPageTick();
          }
        });
      }
      return;
    }
    _pageAttachRetries = 0;

    final settled = (page - page.round()).abs() <= 0.02;
    // Reaching the tab is the lesson — the hint may already be gone (a coach
    // or sheet removed it, or a cold start missed its entry edge).
    if (flow == PostTabInviteFlow.miniSwipeDialog &&
        settled &&
        page.round() == _kMiniAppsTabIndex) {
      HomeCoachMarkService.dismissActiveSwipeHint();
      ref
          .read(postTabWalkthroughProvider.notifier)
          .onMiniSwipeDialogDismissed();
      flow = ref.read(postTabWalkthroughProvider).flow;
    }
    if (flow == PostTabInviteFlow.postGenesisReturnHomeDialog &&
        settled &&
        page.round() == _kHomeTabIndex) {
      HomeCoachMarkService.dismissActiveSwipeHint();
      ref
          .read(postTabWalkthroughProvider.notifier)
          .onReturnHomeSwipeDialogDismissed();
      flow = ref.read(postTabWalkthroughProvider).flow;
    }

    if ((page - page.round()).abs() > 0.02) {
      return;
    }
    final idx = page.round();

    // A swipe step with no hint on screen is a dead end — draw it again.
    if ((flow == PostTabInviteFlow.miniSwipeDialog &&
            idx != _kMiniAppsTabIndex) ||
        (flow == PostTabInviteFlow.postGenesisReturnHomeDialog &&
            idx != _kHomeTabIndex)) {
      _presentSwipeHintIfMissing(flow);
    }

    if (flow == PostTabInviteFlow.postGenesisAwaitHome &&
        idx == _kHomeTabIndex) {
      ref.read(postTabWalkthroughProvider.notifier).markEnteringTourWelcome();
      flow = ref.read(postTabWalkthroughProvider).flow;
    }

    // Also the cold-start resume path: the same intro step shows again.
    if (isTourIntroFlow(flow)) {
      if (idx == _kHomeTabIndex) {
        _presentTourIntro(settle: kTourUiSettle);
      } else if (_pageController.hasClients) {
        // Tab swipes are locked on intro steps — never leave them stranded
        // on another tab; the tick on arrival shows the step.
        unawaited(
          _pageController.animateToPage(
            _kHomeTabIndex,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          ),
        );
      }
      return;
    }

    if (flow == PostTabInviteFlow.miniAwaitSwipe &&
        idx == _kMiniAppsTabIndex &&
        !_miniCoachScheduled) {
      _miniCoachScheduled = true;
      ref.read(postTabWalkthroughProvider.notifier).markEnteringMiniCoach();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _kickMiniCoachMarks();
      });
    }

    if (flow == PostTabInviteFlow.postGenesisReturnHomeAwait &&
        idx == _kHomeTabIndex) {
      _finishProductTour();
    }

    if (flow == PostTabInviteFlow.attributesAwaitHome &&
        idx == _kHomeTabIndex &&
        !_tapAvatarHintShown) {
      _tapAvatarHintShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _showTapAvatarForAttributesHint();
      });
    }
  }

  Future<void> _showTapAvatarForAttributesHint() async {
    if (!mounted) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.attributesAwaitHome) {
      return;
    }
    if (ref.read(growthHudOpenProvider)) {
      ref.read(growthHudOpenProvider.notifier).close();
    }
    final keys = ref.read(coachMarkKeysProvider);
    // After the hatch the map draws "me" as a native pin and the hero layer
    // (avatarKey) is hidden — spotlight the box over that pin instead.
    final target = ref.read(heroAvatarLayerVisibleProvider)
        ? keys.avatarKey
        : keys.selfPinSpotlightKey;
    final avatarReady = await HomeCoachMarkService.waitForTargetLayoutStable(
      target,
      minWidth: 20,
      minHeight: 20,
      maxAttempts: 20,
    );
    if (!mounted) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.attributesAwaitHome) {
      return;
    }
    if (avatarReady) {
      await HomeCoachMarkService.showTapAvatarForAttributesCoach(
        context: context,
        keys: keys,
        targetKey: target,
        hatched: _isAvatarHatched(),
        // The spotlight eats the tap — open Attributes for it.
        onAvatarTapped: () {
          if (mounted &&
              ref.read(postTabWalkthroughProvider).flow ==
                  PostTabInviteFlow.attributesAwaitHome) {
            ref.read(growthHudOpenProvider.notifier).open();
          }
        },
        onDismissed: _showOpenAttributesFallbackHint,
      );
      return;
    }
    _showOpenAttributesFallbackHint();
  }

  /// Passthrough "tap your embryo" hint: the real tap target stays live
  /// under it, and SKIP shows up if the tap never lands.
  void _showOpenAttributesFallbackHint() {
    if (!mounted) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
            PostTabInviteFlow.attributesAwaitHome ||
        ref.read(growthHudOpenProvider)) {
      return;
    }
    HomeCoachMarkService.showAttributesHudActionHint(
      context: context,
      title: 'Open Attributes',
      description: HomeCoachMarkService.attributesTapAvatarCopy(
        hatched: _isAvatarHatched(),
      ),
      onSkip: _skipAttributesTour,
    );
  }

  bool _isAvatarHatched() {
    return profileGenesisNamingComplete(ref.read(profileProvider).value);
  }

  /// Late SKIP on any Attributes hint: end the Attributes tour and move on.
  void _skipAttributesTour() {
    if (!mounted) {
      return;
    }
    final flow = ref.read(postTabWalkthroughProvider).flow;
    if (!kAttributesTourFlows.contains(flow)) {
      return;
    }
    _log.info('Attributes tour skipped at $flow');
    _finishAttributesTour();
    _closeGrowthHudIfOpen();
  }

  void _beginAttributesHudIntroFromTap() {
    if (_attributesHudIntroScheduled) {
      return;
    }
    _attributesHudIntroScheduled = true;
    HomeCoachMarkService.dismissActiveCoach();
    HomeCoachMarkService.dismissActiveSwipeHint();
    ref.read(postTabWalkthroughProvider.notifier).markEnteringAttributesIntro();
    _kickAttributesHudIntro();
  }

  void _closeGrowthHudIfOpen() {
    if (ref.read(growthHudOpenProvider)) {
      ref.read(growthHudOpenProvider.notifier).close();
    }
  }

  /// Nothing else may own the screen while a map intro coach is up.
  bool _tourSurfaceReady() {
    if (ref.read(settingsOverlayOpenProvider) ||
        ref.read(growthHudOpenProvider) ||
        ref.read(locationGateProvider).blocksApp ||
        !OnboardingConsentGates.isReady(
          ref.read(permissionConsentNotifierProvider),
        ) ||
        ref.read(chatOverlayNotifierProvider).showingQuestionnaire) {
      return false;
    }
    final page = _pageController.hasClients ? _pageController.page : null;
    return page != null &&
        (page - page.round()).abs() <= 0.02 &&
        page.round() == _kHomeTabIndex;
  }

  /// Shows the coach for the current tap intro step (Welcome, Settings). A tap moves exactly one step on; a coach closed by
  /// something else shows again once the screen is free.
  void _presentTourIntro({Duration settle = _kTourIntroStepGap}) {
    if (!mounted) {
      return;
    }
    final flow = ref.read(postTabWalkthroughProvider).flow;
    if (!isTourIntroFlow(flow) || _tourIntroShownFor == flow) {
      return;
    }
    if (!_tourSurfaceReady()) {
      return;
    }
    _tourIntroShownFor = flow;

    void release() {
      if (_tourIntroShownFor == flow) {
        _tourIntroShownFor = null;
      }
    }

    void next() {
      if (!mounted) {
        return;
      }
      ref.read(postTabWalkthroughProvider.notifier).advanceTourIntro(flow);
    }

    void showAgain() {
      if (!mounted) {
        return;
      }
      release();
      _presentTourIntro(settle: kTourUiSettle);
    }

    Future<void>.delayed(settle, () async {
      if (!mounted) {
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow != flow ||
          !_tourSurfaceReady()) {
        release();
        return;
      }
      final keys = ref.read(coachMarkKeysProvider);
      switch (flow) {
        case PostTabInviteFlow.postGenesisWelcome:
          await HomeCoachMarkService.showWelcomeHomeCoach(
            context: context,
            keys: keys,
            onContinue: next,
            onInterrupted: showAgain,
          );
        case PostTabInviteFlow.postGenesisSettings:
          await HomeCoachMarkService.showSettingsIntroCoach(
            context: context,
            keys: keys,
            onContinue: next,
            onInterrupted: showAgain,
            onOpenSettings: _openSettingsWithPrivacyCoach,
          );
        default:
          release();
      }
    });
  }

  /// Tour Settings step, Halo tile tapped: open Settings and explain the
  /// on-device models (Privacy). The tour resumes when Settings closes.
  void _openSettingsWithPrivacyCoach() {
    if (!mounted) {
      return;
    }
    final settings = ref.read(settingsOverlayOpenProvider.notifier);
    final privacyStep = ref.read(settingsPrivacyTourStepProvider.notifier);
    // Before opening, so the AI model section is in the first layout.
    privacyStep.set(true);
    settings.openWithTargetPx(2000);
    unawaited(() async {
      await settings.waitUntilOpenReady();
      if (!mounted || !ref.read(settingsOverlayOpenProvider)) {
        privacyStep.set(false);
        return;
      }
      await HomeCoachMarkService.showSettingsPrivacyCoach(
        context: context,
        keys: ref.read(coachMarkKeysProvider),
        onDone: _endSettingsPrivacyStep,
      );
    }());
  }

  /// Privacy coach tapped (or skipped): still downloading, the section stays
  /// as it is; all ready, it goes and Settings returns to the Halo panel.
  void _endSettingsPrivacyStep() {
    if (!mounted) {
      return;
    }
    final allReady = ref.read(modelPrefetchUiProvider).isComplete;
    final sectionContext = ref
        .read(coachMarkKeysProvider)
        .aiModelsSectionKey
        .currentContext;
    ref.read(settingsPrivacyTourStepProvider.notifier).set(false);
    if (!allReady || sectionContext == null || !sectionContext.mounted) {
      return;
    }
    final position = Scrollable.maybeOf(sectionContext)?.position;
    unawaited(
      position?.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ) ??
          Future<void>.value(),
    );
  }

  void _showPinchGlobalPhase() {
    if (!mounted || _pinchGlobalShown) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.postGenesisPinchGlobal) {
      return;
    }
    // Do not teach pinch while Settings is open.
    if (ref.read(settingsOverlayOpenProvider)) {
      return;
    }
    // Never teach over the Genesis questionnaire.
    if (ref.read(chatOverlayNotifierProvider).showingQuestionnaire) {
      return;
    }
    _pinchGlobalShown = true;
    _closeGrowthHudIfOpen();
    HomeCoachMarkService.dismissActiveCoach();

    if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
      _advanceFromPinchGlobal();
      return;
    }

    HomeCoachMarkService.showWorldPinchGlobalHint(context: context);
  }

  void _advanceFromPinchGlobal() {
    if (!mounted) {
      return;
    }
    // Only advance after a real Global pinch — never force the zoom level.
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    if (_globalMapCoachScheduled) {
      return;
    }
    _globalMapCoachScheduled = true;
    HomeCoachMarkService.dismissActiveSwipeHint();
    _closeGrowthHudIfOpen();
    Future<void>.delayed(kTourUiSettle, () {
      if (!mounted) {
        return;
      }
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
        _globalMapCoachScheduled = false;
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow !=
          PostTabInviteFlow.postGenesisPinchGlobal) {
        return;
      }
      final keys = ref.read(coachMarkKeysProvider);
      HomeCoachMarkService.showGlobalMapCoach(
        context: context,
        keys: keys,
        onFinish: () {
          if (!mounted) {
            return;
          }
          ref
              .read(postTabWalkthroughProvider.notifier)
              .markPostGenesisGlobalSearch();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _showGlobalSearchPhase();
            }
          });
        },
      );
    });
  }

  void _showGlobalSearchPhase() {
    if (!mounted || _globalSearchCoachScheduled) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.postGenesisGlobalSearch) {
      return;
    }
    if (ref.read(settingsOverlayOpenProvider)) {
      return;
    }
    _globalSearchCoachScheduled = true;
    // Home has no friend search bar any more (friends are under 👾): the
    // step moves straight on to pinching back in.
    ref
        .read(postTabWalkthroughProvider.notifier)
        .markPostGenesisPinchLocalAfterSearch();
    Future<void>.delayed(kTourUiSettle, () {
      if (mounted) {
        _showPinchLocalAfterSearchPhase();
      }
    });
  }

  void _showSearchDismissPhase() {
    if (!mounted || _searchDismissShown) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.postGenesisSearchDismiss) {
      return;
    }
    _searchDismissShown = true;
    // A tour saved mid-search before the bar went away: nothing to dismiss,
    // move on to pinching back in.
    ref
        .read(postTabWalkthroughProvider.notifier)
        .markPostGenesisPinchLocalAfterSearch();
    Future<void>.delayed(kTourUiSettle, () {
      if (mounted) {
        _showPinchLocalAfterSearchPhase();
      }
    });
  }

  void _showPinchLocalAfterSearchPhase() {
    if (!mounted || _pinchLocalShown) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.postGenesisPinchLocalAfterSearch) {
      return;
    }
    _pinchLocalShown = true;
    _closeGrowthHudIfOpen();
    HomeCoachMarkService.dismissActiveCoach();
    // Already on Local (pinched back early, or a cold start) — never ask to
    // pinch back to the map they are already on.
    if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.local) {
      _advanceFromPinchLocal();
      return;
    }
    HomeCoachMarkService.showWorldPinchLocalHint(context: context);
  }

  /// Back on Local after the Global lesson — MiniApps is next.
  void _advanceFromPinchLocal() {
    if (!mounted) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.postGenesisPinchLocalAfterSearch) {
      return;
    }
    HomeCoachMarkService.dismissActiveSwipeHint();
    Future<void>.delayed(kTourUiSettle, () {
      if (!mounted) {
        return;
      }
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow !=
          PostTabInviteFlow.postGenesisPinchLocalAfterSearch) {
        return;
      }
      ref
          .read(postTabWalkthroughProvider.notifier)
          .beginMiniSwipeFromProductTour();
    });
  }

  /// Swipe hint for [flow] ("Swipe to MiniApps" / back Home), unless one is
  /// already up or something else owns the screen (that blocker's close
  /// re-checks via [_onPageTick]).
  void _presentSwipeHintIfMissing(PostTabInviteFlow flow) {
    if (!mounted ||
        ref.read(postTabWalkthroughProvider).flow != flow ||
        HomeCoachMarkService.hasActiveSwipeHintOverlay ||
        HomeCoachMarkService.isAnyCoachShowing ||
        ref.read(settingsOverlayOpenProvider) ||
        ref.read(chatOverlayNotifierProvider).showingQuestionnaire) {
      return;
    }
    void onFinish() {
      if (!mounted) {
        return;
      }
      ref.read(onboardingJourneyProvider.notifier).skipCurrentStep();
    }

    _log.info('[TOUR] swipe hint shown flow=${flow.name}');
    if (flow == PostTabInviteFlow.miniSwipeDialog) {
      HomeCoachMarkService.showMiniSwipeHint(
        context: context,
        pageController: _pageController,
        onFinish: onFinish,
      );
    } else {
      HomeCoachMarkService.showReturnHomeSwipeHint(
        context: context,
        pageController: _pageController,
        onFinish: onFinish,
      );
    }
  }

  void _recoverFromPrematurePinchLocal() {
    if (!mounted) {
      return;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return;
    }
    final flow = ref.read(postTabWalkthroughProvider).flow;
    // Never skip Global map / Search just because Local was reached. Re-teach
    // pinch-to-Global if the user pinched back too early.
    if (flow != PostTabInviteFlow.postGenesisPinchGlobal) {
      return;
    }
    if (_globalMapCoachScheduled) {
      return;
    }
    HomeCoachMarkService.dismissActiveCoach();
    HomeCoachMarkService.dismissActiveSwipeHint();
    _pinchGlobalShown = false;
    _showPinchGlobalPhase();
  }

  /// Gap between two tap intro steps — the next spotlight follows the tap
  /// without a dead beat of plain map.
  static const Duration _kTourIntroStepGap = Duration(milliseconds: 350);

  void _kickAttributesHudIntro() {
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      if (!mounted) {
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow !=
          PostTabInviteFlow.attributesIntro) {
        _attributesHudIntroScheduled = false;
        return;
      }
      if (ref.read(settingsOverlayOpenProvider)) {
        _attributesHudIntroScheduled = false;
        return;
      }
      ref.read(growthHudOpenProvider.notifier).open();
      _presentAttributesHudIntro(attempt: 0);
    });
  }

  void _presentAttributesHudIntro({required int attempt}) {
    Future<void>.delayed(Duration(milliseconds: attempt == 0 ? 420 : 180), () {
      if (!mounted) {
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow !=
          PostTabInviteFlow.attributesIntro) {
        return;
      }
      if (!ref.read(growthHudOpenProvider)) {
        ref.read(growthHudOpenProvider.notifier).open();
      }
      final keys = ref.read(coachMarkKeysProvider);
      if (keys.growthHudCardKey.currentContext == null && attempt < 8) {
        _presentAttributesHudIntro(attempt: attempt + 1);
        return;
      }
      HomeCoachMarkService.showAttributesHudIntroCoach(
        context: context,
        keys: keys,
        onFinish: () {
          if (!mounted) {
            return;
          }
          ref.read(postTabWalkthroughProvider.notifier).markAttributesExit();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _showAttributesExitHint();
            }
          });
        },
      );
    });
  }

  /// Scroll-Attributes teaching removed — jump straight to the exit hint.
  void _bypassAttributesScrollToSwipe() {
    if (!mounted) {
      return;
    }
    final flow = ref.read(postTabWalkthroughProvider).flow;
    if (flow != PostTabInviteFlow.attributesIntro &&
        flow != PostTabInviteFlow.attributesScroll) {
      return;
    }
    HomeCoachMarkService.dismissActiveSwipeHint();
    _attributesScrollHintShown = true;
    ref.read(postTabWalkthroughProvider.notifier).markAttributesExit();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _showAttributesExitHint();
      }
    });
  }

  void _showAttributesExitHint() {
    if (!mounted || _attributesExitHintShown) {
      return;
    }
    if (ref.read(postTabWalkthroughProvider).flow !=
        PostTabInviteFlow.attributesExit) {
      return;
    }
    if (!ref.read(growthHudOpenProvider)) {
      _finishAttributesTour();
      return;
    }
    _attributesExitHintShown = true;
    HomeCoachMarkService.showAttributesHudActionHint(
      context: context,
      title: 'Close Attributes',
      description:
          'Drag the card down or tap outside to close. You can reopen anytime '
          'by tapping your avatar on the map.',
      swipeDirection: AxisDirection.down,
      onSkip: _skipAttributesTour,
    );
  }

  void _finishAttributesTour() {
    if (!mounted) {
      return;
    }
    HomeCoachMarkService.dismissActiveSwipeHint();
    HomeCoachMarkService.dismissActiveCoach();
    _resetPhaseFlags();
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (!walkthrough.miniCoachDone) {
      ref
          .read(postTabWalkthroughProvider.notifier)
          .beginMiniSwipeFromProductTour();
      return;
    }
    ref.read(postTabWalkthroughProvider.notifier).completeAttributesTour();
    ref.read(chatOverlayNotifierProvider.notifier).ensureLocalCollapsedBubble();
  }

  void _finishProductTour() {
    if (!mounted) {
      return;
    }
    HomeCoachMarkService.dismissActiveSwipeHint();
    _resetPhaseFlags();
    ref.read(postTabWalkthroughProvider.notifier).completeProductTour();
  }

  void _kickMiniCoachMarks() {
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) {
        return;
      }
      if (ref.read(postTabWalkthroughProvider).flow !=
          PostTabInviteFlow.miniCoaching) {
        _miniCoachScheduled = false;
        return;
      }
      final keys = ref.read(coachMarkKeysProvider);
      HomeCoachMarkService.showMiniAppsWalkthrough(
        context: context,
        keys: keys,
        onRequestSearchFocusBump: () {
          ref.read(coachWalkthroughSearchFocusBumpProvider.notifier).bump();
        },
        onFinish: () {
          _miniCoachScheduled = false;
          // The MiniApps page shows the building-blocks sheet next.
          ref.read(postTabWalkthroughProvider.notifier).beginMiniNodesIntro();
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!kTutorialOnboardingEnabled) {
      return const SizedBox.shrink();
    }

    final walkthroughWatch = ref.watch(postTabWalkthroughProvider);
    if (walkthroughWatch.isPostTabWalkthroughComplete) {
      return const SizedBox.shrink();
    }

    ref.listen<bool>(
      chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
      (prev, next) {
        if (!mounted || prev == next) {
          return;
        }
        if (next) {
          HomeCoachMarkService.dismissActiveSwipeHint();
          HomeCoachMarkService.dismissActiveCoach();
        } else {
          // The hint it removed comes back once the questionnaire closes.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _onPageTick();
            }
          });
        }
      },
    );

    ref.listen<MapZoomLevel>(mapZoomLevelNotifierProvider, (prev, next) {
      if (!mounted) {
        return;
      }
      final flow = ref.read(postTabWalkthroughProvider).flow;
      if (flow == PostTabInviteFlow.postGenesisPinchGlobal &&
          next == MapZoomLevel.global) {
        _advanceFromPinchGlobal();
      }
      if (flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
          next == MapZoomLevel.local) {
        _advanceFromPinchLocal();
      }
      // Pinched to Local then straight back to Global inside the settle
      // window: the advance aborted and dismissed the hint — show it again.
      if (flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
          next == MapZoomLevel.global &&
          prev == MapZoomLevel.local &&
          !HomeCoachMarkService.hasActiveSwipeHintOverlay) {
        HomeCoachMarkService.showWorldPinchLocalHint(context: context);
      }
      if (next == MapZoomLevel.local) {
        _recoverFromPrematurePinchLocal();
      }
    });

    // A blocker left the screen (location card, permission sheet) — show the
    // intro step that was waiting for it.
    ref.listen<bool>(locationGateProvider.select((s) => s.blocksApp), (
      prev,
      next,
    ) {
      if (mounted && prev == true && !next) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _onPageTick();
          }
        });
      }
    });
    ref.listen<bool>(
      permissionConsentNotifierProvider.select(OnboardingConsentGates.isReady),
      (prev, next) {
        if (mounted && prev != true && next) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _onPageTick();
            }
          });
        }
      },
    );

    ref.listen<int>(mapPinchCommitTickProvider, (prev, next) {
      if (!mounted || prev == next) {
        return;
      }
      final flow = ref.read(postTabWalkthroughProvider).flow;
      if (flow == PostTabInviteFlow.postGenesisPinchGlobal &&
          ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
        _advanceFromPinchGlobal();
      }
      if (flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
          ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.local) {
        _advanceFromPinchLocal();
      }
      if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.local) {
        _recoverFromPrematurePinchLocal();
      }
    });

    ref.listen<bool>(settingsOverlayOpenProvider, (prev, next) {
      if (!mounted || next) {
        return;
      }
      ref.read(settingsPrivacyTourStepProvider.notifier).set(false);
      final flow = ref.read(postTabWalkthroughProvider).flow;
      if (isTourIntroFlow(flow)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _presentTourIntro(settle: kTourUiSettle);
          }
        });
      } else if (flow == PostTabInviteFlow.postGenesisPinchGlobal &&
          !_pinchGlobalShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showPinchGlobalPhase();
          }
        });
      } else if (flow == PostTabInviteFlow.postGenesisGlobalSearch &&
          !_globalSearchCoachScheduled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showGlobalSearchPhase();
          }
        });
      } else if (flow == PostTabInviteFlow.postGenesisAwaitHome ||
          flow == PostTabInviteFlow.miniSwipeDialog ||
          flow == PostTabInviteFlow.postGenesisReturnHomeDialog) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _onPageTick();
          }
        });
      } else if (flow == PostTabInviteFlow.attributesIntro &&
          !_attributesHudIntroScheduled) {
        _attributesHudIntroScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _kickAttributesHudIntro();
          }
        });
      } else if (flow == PostTabInviteFlow.attributesScroll &&
          !_attributesScrollHintShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _bypassAttributesScrollToSwipe();
          }
        });
      } else if (flow == PostTabInviteFlow.attributesExit &&
          !_attributesExitHintShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showAttributesExitHint();
          }
        });
      }
    });

    ref.listen<PostTabWalkthroughState>(postTabWalkthroughProvider, (
      prev,
      next,
    ) {
      if (!mounted) {
        return;
      }

      if (next.flow == PostTabInviteFlow.attributesAwaitHome &&
          prev?.flow != PostTabInviteFlow.attributesAwaitHome &&
          !_tapAvatarHintShown) {
        _tapAvatarHintShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showTapAvatarForAttributesHint();
          }
        });
      }

      // Tap moved one intro step on — show the next one.
      if (isTourIntroFlow(next.flow) && prev?.flow != next.flow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _presentTourIntro();
          }
        });
      }

      if (next.flow == PostTabInviteFlow.postGenesisGlobalSearch &&
          prev?.flow == PostTabInviteFlow.postGenesisPinchGlobal) {
        HomeCoachMarkService.dismissActiveSwipeHint();
        _pinchGlobalShown = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showGlobalSearchPhase();
          }
        });
      }

      if (next.flow == PostTabInviteFlow.miniSwipeDialog &&
          prev?.flow != PostTabInviteFlow.miniSwipeDialog) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          final c = _pageController;
          if (c.hasClients &&
              c.page != null &&
              (c.page! - c.page!.round()).abs() <= 0.02 &&
              c.page!.round() == _kMiniAppsTabIndex) {
            ref
                .read(postTabWalkthroughProvider.notifier)
                .onMiniSwipeDialogDismissed();
            return;
          }
          _presentSwipeHintIfMissing(PostTabInviteFlow.miniSwipeDialog);
        });
      }

      if (next.flow == PostTabInviteFlow.postGenesisReturnHomeDialog &&
          prev?.flow != PostTabInviteFlow.postGenesisReturnHomeDialog) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          final c = _pageController;
          if (c.hasClients &&
              c.page != null &&
              (c.page! - c.page!.round()).abs() <= 0.02 &&
              c.page!.round() == _kHomeTabIndex) {
            ref
                .read(postTabWalkthroughProvider.notifier)
                .onReturnHomeSwipeDialogDismissed();
            return;
          }
          _presentSwipeHintIfMissing(
            PostTabInviteFlow.postGenesisReturnHomeDialog,
          );
        });
      }

      if (next.flow == PostTabInviteFlow.idle) {
        HomeCoachMarkService.dismissActiveSwipeHint();
        HomeCoachMarkService.dismissActiveCoach();
        _resetPhaseFlags();
      }

      if (next.flow == PostTabInviteFlow.miniCoaching &&
          prev?.flow != PostTabInviteFlow.miniCoaching &&
          !_miniCoachScheduled) {
        _miniCoachScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          final c = _pageController;
          if (c.hasClients &&
              (c.page == null || c.page!.round() != _kMiniAppsTabIndex)) {
            c.animateToPage(
              _kMiniAppsTabIndex,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
          _kickMiniCoachMarks();
        });
      }

      if (next.flow == PostTabInviteFlow.postGenesisPinchGlobal &&
          prev?.flow != PostTabInviteFlow.postGenesisPinchGlobal) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showPinchGlobalPhase();
          }
        });
      }
      if (next.flow == PostTabInviteFlow.postGenesisGlobalSearch &&
          prev?.flow != PostTabInviteFlow.postGenesisGlobalSearch &&
          !_globalSearchCoachScheduled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showGlobalSearchPhase();
          }
        });
      }
      if (next.flow == PostTabInviteFlow.postGenesisSearchDismiss &&
          prev?.flow != PostTabInviteFlow.postGenesisSearchDismiss &&
          !_searchDismissShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showSearchDismissPhase();
          }
        });
      }
      if (next.flow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
          prev?.flow != PostTabInviteFlow.postGenesisPinchLocalAfterSearch &&
          !_pinchLocalShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showPinchLocalAfterSearchPhase();
          }
        });
      }
      if (next.flow == PostTabInviteFlow.attributesIntro &&
          prev?.flow != PostTabInviteFlow.attributesIntro &&
          !_attributesHudIntroScheduled) {
        _attributesHudIntroScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _kickAttributesHudIntro();
          }
        });
      }
      if (next.flow == PostTabInviteFlow.attributesScroll &&
          prev?.flow != PostTabInviteFlow.attributesScroll &&
          !_attributesScrollHintShown) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _bypassAttributesScrollToSwipe();
          }
        });
      }
      // attributesExit: no auto-show here. The step that enters it shows
      // "Close Attributes" itself.

      final becameHydrated = next.hydrated && (prev?.hydrated != true);
      final enteredHomeAwait =
          (next.flow == PostTabInviteFlow.postGenesisAwaitHome &&
              prev?.flow != PostTabInviteFlow.postGenesisAwaitHome) ||
          (next.flow == PostTabInviteFlow.attributesAwaitHome &&
              prev?.flow != PostTabInviteFlow.attributesAwaitHome);
      final enteredMiniAwait =
          next.flow == PostTabInviteFlow.miniAwaitSwipe &&
          prev?.flow != PostTabInviteFlow.miniAwaitSwipe;
      final enteredReturnAwait =
          next.flow == PostTabInviteFlow.postGenesisReturnHomeAwait &&
          prev?.flow != PostTabInviteFlow.postGenesisReturnHomeAwait;
      if (becameHydrated ||
          enteredHomeAwait ||
          enteredMiniAwait ||
          enteredReturnAwait) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _onPageTick();
          }
        });
      }
    });

    ref.listen<bool>(growthHudOpenProvider, (prev, next) {
      if (!mounted) {
        return;
      }
      final walkthrough = ref.read(postTabWalkthroughProvider);
      if (walkthrough.isPostTabWalkthroughComplete ||
          walkthrough.attributesCoachDone) {
        return;
      }
      final flow = walkthrough.flow;
      if (next && flow == PostTabInviteFlow.attributesAwaitHome) {
        HomeCoachMarkService.dismissActiveCoach();
        _beginAttributesHudIntroFromTap();
        return;
      }
      if (!next && flow == PostTabInviteFlow.attributesAwaitHome) {
        HomeCoachMarkService.dismissActiveCoach();
        return;
      }
      if (!next && isAttributesHudTourFlow(flow)) {
        if (flow == PostTabInviteFlow.attributesExit) {
          _finishAttributesTour();
          return;
        }
        HomeCoachMarkService.dismissActiveSwipeHint();
        HomeCoachMarkService.dismissActiveCoach();
        _scheduleAttributesHudReopen();
      }
    });

    return const SizedBox.shrink();
  }
}
