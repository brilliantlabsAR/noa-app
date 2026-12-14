import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/play_hub_open_request_provider.dart';
import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/characters_coach_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/services/home_coach_mark_service.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';

/// Invisible host for the one-time post-hatch coach (after naming, the
/// Attributes tour and the "tutorial finished" bubble): "+" (Play). The
/// "Characters" spotlight that followed is retired — the map has no system
/// NPCs any more. Waits while anything else owns the screen.
class CharactersCoachHost extends ConsumerStatefulWidget {
  const CharactersCoachHost({super.key});

  @override
  ConsumerState<CharactersCoachHost> createState() =>
      _CharactersCoachHostState();
}

class _CharactersCoachHostState extends ConsumerState<CharactersCoachHost> {
  /// Home hosts the live map.
  static const int _kHomeTabIndex = 0;

  /// Re-check while blocked by something not watched here (a tab swipe or
  /// another coach on screen). Ends once the coach is seen.
  static const Duration _kRetryEvery = Duration(seconds: 2);

  bool _showing = false;
  Timer? _retryTimer;

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  bool _screenFree() {
    final profile = ref.read(profileProvider).value;
    if (!profileGenesisNamingComplete(profile)) {
      return false;
    }
    // From the "tutorial finished" step on — that bubble says characters are
    // out, so the spotlight shows them (Got it is easy to miss after a chat).
    final guideStep = ref.read(firstRunGuideProvider).step;
    if (guideStep != FirstRunGuideStep.meetNpc &&
        guideStep != FirstRunGuideStep.meetNpcLater &&
        guideStep != FirstRunGuideStep.done) {
      return false;
    }
    // Post-hatch order: Attributes tour finishes first.
    final walkthrough = ref.read(postTabWalkthroughProvider);
    if (walkthrough.flow != PostTabInviteFlow.idle ||
        (kTutorialOnboardingEnabled &&
            !walkthrough.isPostTabWalkthroughComplete)) {
      return false;
    }
    final chat = ref.read(chatOverlayNotifierProvider);
    if (chat.showingQuestionnaire ||
        chat.genesisHatchRevealPending ||
        chat.genesisHatchMeetPrompt != null ||
        chat.state == ChatOverlayState.expanded) {
      return false;
    }
    if (ref.read(settingsOverlayOpenProvider) ||
        ref.read(growthHudOpenProvider) ||
        ref.read(locationGateProvider).blocksApp ||
        !OnboardingConsentGates.isReady(
          ref.read(permissionConsentNotifierProvider),
        )) {
      return false;
    }
    if (ref.read(encounterControllerProvider).status != EncounterStatus.idle) {
      return false;
    }
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
      return false;
    }
    if (HomeCoachMarkService.isAnyCoachShowing) {
      return false;
    }
    // A sheet (e.g. the Play hub opened from the "+" coach) is on top.
    if (ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final pages = ref.read(pageControllerProvider);
    final page = pages.hasClients ? pages.page : null;
    return page != null &&
        (page - page.round()).abs() <= 0.02 &&
        page.round() == _kHomeTabIndex;
  }

  void _retryLater() {
    _retryTimer?.cancel();
    _retryTimer = Timer(_kRetryEvery, _maybeShow);
  }

  void _maybeShow() {
    if (!mounted || _showing) {
      return;
    }
    final coach = ref.read(charactersCoachProvider);
    if (!coach.wantsPlay) {
      // The "Characters" spotlight is retired (no system NPCs on the map any
      // more): once Play is through, close it out so the map stops
      // measuring NPCs for it.
      if (coach.wanted) {
        ref.read(charactersCoachProvider.notifier).markSeen();
      }
      _retryTimer?.cancel();
      return;
    }
    if (!_screenFree()) {
      _retryLater();
      return;
    }
    _retryTimer?.cancel();
    _showPlayCoach();
  }

  void _showPlayCoach() {
    _showing = true;
    unawaited(
      HomeCoachMarkService.showPlayCoach(
        context: context,
        keys: ref.read(coachMarkKeysProvider),
        onContinue: () {
          _showing = false;
          ref.read(charactersCoachProvider.notifier)
            ..markPlaySeen()
            // Characters is retired: nothing follows Play.
            ..markSeen();
        },
        // A tap on "+" itself opens the Play hub, like the real button.
        onOpenPlayHub: () =>
            ref.read(playHubOpenRequestProvider.notifier).request(),
        onInterrupted: () {
          _showing = false;
          _retryLater();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // While the window is open: Play to show, or (Play already through on
    // an older build) the retired Characters step to close out.
    final wanted = ref.watch(charactersCoachProvider.select((s) => s.wanted));
    // Re-check when the usual blockers clear.
    ref.watch(firstRunGuideProvider.select((g) => g.step));
    ref.watch(postTabWalkthroughProvider.select((w) => w.flow));
    ref.watch(settingsOverlayOpenProvider);
    ref.watch(growthHudOpenProvider);
    ref.watch(mapZoomLevelNotifierProvider);
    ref.watch(encounterControllerProvider.select((e) => e.status));
    if (wanted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShow());
    }
    return const SizedBox.shrink();
  }
}
