import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/game/providers/play_hub_open_request_provider.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';

/// 👾 Play + 🛠️ MiniApps + ⏺️ Memory, stacked in one capsule just above the
/// bottom bar (the same pattern as Apple Maps' map controls). ⏺️ starts a
/// memory note like the Halo button or ▶ in Settings, and saves it when
/// tapped again; it is Home only.
///
/// MiniApps used to be reachable only by swiping, so people who skipped the
/// tour never knew it was there. On MiniApps the 🛠️ becomes 🏠 to go back.
/// Home now shows these as candy tiles in its dock ([HomeDock]) and MiniApps
/// has its 🏠 tile in the search bar, so the column itself is no longer
/// placed; its hide rules below are still shared.
/// The capsule steps aside while typing, chatting, in Genesis, and
/// while setup or a tour owns the screen. 👾 waits for the first run to
/// finish, like the old header button did.
class HomeActionCapsule extends ConsumerWidget {
  const HomeActionCapsule({super.key, required this.onHome});

  /// True on the Home page, false on MiniApps.
  final bool onHome;

  static const double width = 52;
  static const double cellHeight = 50;
  static const double _radius = width / 2;

  /// Space between the capsule and the bar below it.
  static const double gapAboveBar = 10;

  /// Height above the bar's slot that content must stay clear of on Home:
  /// the dock's 👋 and its "type" line (20), the "Swipe up to type" hint
  /// (26) and the "Getting started" chip (50), plus a little air.
  static const double homeReserve = 104;

  /// True while something owns the screen or the bar. Shared with the Home
  /// "Getting started" chip that sits beside the capsule.
  static bool hiddenFor(BuildContext context, WidgetRef ref) =>
      _capsuleHidden(context, ref);

  /// The Home dock's ⏺️ and 👥 🛠️: the same, except they stay while Noa's
  /// chat is open, so they are never out of reach while it talks.
  static bool dockHiddenFor(BuildContext context, WidgetRef ref) =>
      _capsuleHidden(context, ref, withChat: false);

  /// The Lab's 🏠 tile beside the search field: the same, except it stays
  /// while the keyboard is up (it sits in the bar, not above it).
  static bool miniAppsHomeHiddenFor(BuildContext context, WidgetRef ref) =>
      _capsuleHidden(context, ref, withKeyboard: false);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = _capsuleHidden(context, ref);
    final showPlay = onHome && !hidden && !_firstRunBlocksPlay(ref);

    final Widget content;
    if (hidden) {
      content = const SizedBox.shrink(key: ValueKey('capsule_hidden'));
    } else {
      content = _Capsule(
        key: const ValueKey('capsule'),
        children: [
          if (showPlay)
            _CapsuleButton(
              key: ref.watch(coachMarkKeysProvider).playButtonKey,
              glyph: '👥',
              label: 'People',
              onTap: () =>
                  ref.read(playHubOpenRequestProvider.notifier).request(),
            ),
          _CapsuleButton(
            glyph: onHome ? '🛠️' : '🏠',
            label: onHome ? 'MiniApps' : 'Home',
            onTap: () => ref
                .read(pageControllerNavigatorProvider.notifier)
                .animateToPage(
                  onHome
                      ? HeaderBrandConstants.miniAppPageIndex
                      : HeaderBrandConstants.homePageIndex,
                ),
          ),
          if (onHome)
            HomeNoteButton(
              builder: (glyph, label, dimmed, onTap) => _CapsuleButton(
                glyph: glyph,
                label: label,
                dimmed: dimmed,
                onTap: onTap,
              ),
            ),
        ],
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: content,
    );
  }

  /// Anything that owns the screen or the bar: the capsule gets out of the way.
  static bool _capsuleHidden(
    BuildContext context,
    WidgetRef ref, {
    bool withChat = true,
    bool withKeyboard = true,
  }) {
    if (withKeyboard && MediaQuery.viewInsetsOf(context).bottom > 0) {
      return true;
    }
    final chatFullscreen =
        withChat &&
        ref.watch(
          chatOverlayNotifierProvider.select(
            (s) =>
                s.state == ChatOverlayState.expanded ||
                s.state == ChatOverlayState.transitioning,
          ),
        );
    final genesisUp = ref.watch(
      chatOverlayNotifierProvider.select(
        (s) =>
            s.showingQuestionnaire ||
            s.pendingGenesisCheck ||
            s.genesisHatchRevealPending ||
            s.genesisHatchMeetPrompt != null ||
            (s.cinematicText?.trim().isNotEmpty ?? false),
      ),
    );
    final evolutionActive =
        ref.watch(
          evolutionNotifierProvider.select((s) => s.isConversationActive),
        ) ||
        ref.watch(
          namePromptNotifierProvider.select((s) => s.isConversationActive),
        );
    final wizardActive = ref.watch(
      challengeWizardProvider.select((s) => s.isActive),
    );
    final setupCoachActive = ref.watch(
      noaTutorialProvider.select((t) => t.isActive),
    );
    final tourActive = ref.watch(
      postTabWalkthroughProvider.select((w) => w.isPostTabWalkthroughActive),
    );
    final locationGateUp = ref.watch(
      locationGateProvider.select((g) => g.showsGateUi),
    );
    return chatFullscreen ||
        locationGateUp ||
        genesisUp ||
        evolutionActive ||
        wizardActive ||
        setupCoachActive ||
        tourActive;
  }

  /// Play waits until the first-run guide reaches its closing step.
  static bool firstRunBlocksPlay(WidgetRef ref) => _firstRunBlocksPlay(ref);

  static bool _firstRunBlocksPlay(WidgetRef ref) {
    return ref.watch(
      firstRunGuideProvider.select(
        (g) =>
            g.hydrated &&
            !g.step.awaitsNpcTalk &&
            g.step != FirstRunGuideStep.done,
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Light see-through glass: the map shows through and the emoji keep
    // their own colours instead of sitting on a dark slab.
    final dividerColor = Colors.black.withValues(alpha: 0.08);
    return Container(
      width: HomeActionCapsule.width,
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(HomeActionCapsule._radius),
        border: Border.all(
          color: AppColors.surfaceCardLight.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: dividerColor),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Draws the memory button: its glyph, label, whether it is dimmed, and the
/// tap ([HomeNoteButton] owns what the tap does).
typedef HomeNoteButtonBuilder = Widget Function(
  String glyph,
  String label,
  bool dimmed,
  VoidCallback onTap,
);

/// ⏺️ starts a memory note; ⏹️ saves the one in progress. Dimmed while no
/// session is up or Noa is mid-conversation; a tap then says why. The look
/// comes from [builder] (the MiniApps capsule, or the Home dock's tile).
class HomeNoteButton extends ConsumerWidget {
  const HomeNoteButton({super.key, required this.builder});

  final HomeNoteButtonBuilder builder;

  /// ⏹️ flips to ⏺️ within a frame of the tap, so a double tap on Stop would
  /// start a new note while the last one is still being saved.
  static DateTime? _lastStopAt;
  static const Duration _startAfterStopGuard = Duration(milliseconds: 1500);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noteActive = ref.watch(isNoteTakingActiveProvider);
    final readiness = ref.watch(noaSessionReadinessProvider);
    final sessionUp =
        readiness.isSessionReady &&
        !readiness.isStarting &&
        ref.watch(liveKitRoomStatusProvider) == RoomConnectionStatus.connected;
    final phase = ref.watch(conversationCoordinatorProvider);
    final talking =
        ref.watch(agentSpeakingProvider) ||
        (phase != ConversationPhase.idle &&
            phase != ConversationPhase.timedOut);
    final vas = ref.read(voiceActivityServiceProvider.notifier);

    if (noteActive) {
      return builder('⏹️', 'Save', false, () {
        _lastStopAt = DateTime.now();
        vas.finishNoteTakingFromButton();
      });
    }
    return builder('⏺️', 'Memory', !sessionUp || talking, () {
      final stoppedAt = _lastStopAt;
      if (stoppedAt != null &&
          DateTime.now().difference(stoppedAt) < _startAfterStopGuard) {
        showAppToast('Saving your last note…');
        return;
      }
      if (!sessionUp) {
        showAppToast('Start Noa first, then tap ⏺️ to capture a memory.');
        return;
      }
      if (talking) {
        showAppToast('Finish talking with Noa first, then tap ⏺️.');
        return;
      }
      unawaited(
        vas.startNoteTakingFromButton(reason: 'home_capsule').then((block) {
          // Never a silent tap: say why no note opened.
          final why = switch (block) {
            null => null,
            NoteStartBlock.warmingUp =>
              "Noa's ears are still waking up. Try again in a moment.",
            NoteStartBlock.voiceError =>
              "Voice isn't running. Restart Noa, then tap ⏺️.",
            NoteStartBlock.panelOpen => 'Close the open panel, then tap ⏺️.',
            NoteStartBlock.reconnecting =>
              'Reconnecting. Try again in a moment.',
          };
          if (why != null) {
            showAppToast(why);
          }
        }),
      );
    });
  }
}

class _CapsuleButton extends StatelessWidget {
  const _CapsuleButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.dimmed = false,
  });

  final String glyph;

  /// Shown faded; still tappable so the tap can explain why.
  final bool dimmed;

  /// Spoken by VoiceOver / TalkBack and shown on long-press.
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: HomeActionCapsule.width,
            height: HomeActionCapsule.cellHeight,
            child: Center(
              child: Opacity(
                // Light see-through capsule: lower than this blends into the
                // map, but still reads as off next to the full-colour buttons.
                opacity: dimmed ? 0.7 : 1,
                child: Text(
                  glyph,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, height: 1),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
