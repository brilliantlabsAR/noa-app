import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/home/widgets/home_chat_input.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/widgets/getting_started_chip.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/game/providers/play_hub_open_request_provider.dart';
import 'package:noa/features/game/providers/play_hub_pending_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/widgets/global/home_action_capsule.dart';
import 'package:noa/widgets/candy/candy.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';
import 'package:noa/widgets/global/home_halo_tile.dart';
import 'package:noa/widgets/global/home_talk_tile.dart';

/// Home's bottom: five candy tiles with labels, Memory ⏺️ · Talk 👋 ·
/// Halo 👓 (Settings) · Play 👾 · Apps 🛠️. No text bar: people talk to Noa. Swiping
/// up on 👋 (or tapping the small line on it)
/// turns the dock into a text box: on Local to type to Noa (for when they
/// can't speak), on Global the friend search with its suggestions, as the
/// Global bar was. Typing to Noa stays open while she answers; the dock
/// comes back on ✕, picking a friend, or closing the keyboard with nothing
/// typed.
///
/// Only for Home when nothing else owns the bar. Genesis, evolution and the
/// MiniApps search keep [HomeChatInput]; encounters and NPC talks draw their
/// own input.
class HomeDock extends ConsumerStatefulWidget {
  const HomeDock({super.key});

  /// Space from the line on 👋 to the disc: the line's tap target.
  static const double grabHeight = 16;

  @override
  ConsumerState<HomeDock> createState() => _HomeDockState();
}

class _HomeDockState extends ConsumerState<HomeDock> {
  bool _typing = false;
  double _dragDy = 0;
  late bool _hintSeen = _readHintSeen();

  static bool _readHintSeen() {
    try {
      return AppStorage.instance.getBool(StorageKeys.homeTypeHintSeen) ?? false;
    } catch (_) {
      return false;
    }
  }

  void _startTyping() {
    if (_typing) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _typing = true;
      _hintSeen = true;
    });
    try {
      unawaited(
        AppStorage.instance.setBool(StorageKeys.homeTypeHintSeen, true),
      );
    } catch (_) {
      // Storage not ready: the hint just shows again next time.
    }
    // Like tapping the old bar: the kept transcript comes back, if any.
    ref.read(chatOverlayNotifierProvider.notifier).reopenTranscript();
  }

  bool _onGlobal() =>
      ref.watch(mapZoomLevelNotifierProvider) == MapZoomLevel.global;

  void _stopTyping() {
    if (!_typing || !mounted) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _typing = false);
  }

  @override
  Widget build(BuildContext context) {
    // The setup tutorial owns Home (it hid the Talk to Noa bar too), except
    // on its "open Settings" steps: then the dock shows its Halo tile alone.
    if (ref.watch(
      noaTutorialProvider.select((t) => t.isActive && !t.spotlightsHaloTile),
    )) {
      return const SizedBox.shrink();
    }
    if (_typing) {
      return Row(
        // ✕ stays level with the box when Global's suggestions grow above.
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _CloseButton(onTap: _stopTyping),
          const SizedBox(width: 8),
          Expanded(
            // Global (everyone on the map): friend search, as its bar was.
            // Local: Noa.
            child: HomeChatInput(
              isMapMode: _onGlobal(),
              autofocus: true,
              onTypingDone: _stopTyping,
            ),
          ),
        ],
      );
    }

    final pillsHidden = HomeActionCapsule.dockHiddenFor(context, ref);
    final peopleLocked = HomeActionCapsule.firstRunBlocksPlay(ref);
    // Setup's "open Settings" steps: only the Halo tile, spotlit; nothing
    // else on the dock (no talking or typing mid-setup).
    final haloOnly = ref.watch(
      noaTutorialProvider.select((s) => s.spotlightsHaloTile),
    );
    // The tour's Settings step spotlights the Halo tile too.
    final haloShown =
        haloOnly ||
        ref.watch(
          postTabWalkthroughProvider.select(
            (w) => w.flow == PostTabInviteFlow.postGenesisSettings,
          ),
        );
    final chatOpen = ref.watch(
      chatOverlayNotifierProvider.select(
        (s) => s.state != ChatOverlayState.hidden,
      ),
    );
    final showHint = !_hintSeen && !pillsHidden && !chatOpen && !haloOnly;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(bottom: HomeActionCapsule.gapAboveBar),
            child: GettingStartedChip(onHome: true),
          ),
        ),
        if (showHint)
          Center(
            child: _TypeHint(
              text: _onGlobal()
                  ? '↑ Tap or swipe up to search friends'
                  : '↑ Tap or swipe up to type',
              onTap: _startTyping,
            ),
          ),
        // Lowered so the tiles' tops sit where the old 👋 disc's did: Noa's
        // chat lines keep the same clearance above them. Swiping up anywhere
        // on the dock types (the line in the middle shows it).
        Transform.translate(
          offset: const Offset(0, _tileDrop + 6),
          child: GestureDetector(
            onVerticalDragStart: (_) => _dragDy = 0,
            onVerticalDragUpdate: (d) => _dragDy += d.delta.dy,
            onVerticalDragEnd: (d) {
              final fling = (d.primaryVelocity ?? 0) < -250;
              // Not while the side tiles are hidden (a recording or a
              // screen owns the dock): a thumb drift must not open typing.
              if (!pillsHidden && (fling || _dragDy < -24)) {
                _startTyping();
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (haloOnly)
                  const SizedBox(height: HomeDock.grabHeight)
                else
                  _grabLine(),
                // Five tiles are ~330 px wide: narrow phones shrink the row
                // instead of overflowing it.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Side(
                        hidden: pillsHidden,
                        child: HomeNoteButton(
                          builder: (glyph, label, dimmed, onTap) =>
                              HomeCandyTile(
                                color: AppColors.candyYellow,
                                // Drawn, not the emoji: Android's ⏺️ is an orange box.
                                label: label,
                                semanticLabel: label == 'Save'
                                    ? 'Save memory'
                                    : 'Capture a memory',
                                dimmed: dimmed,
                                onTap: onTap,
                                child: _RecordIcon(recording: glyph == '⏹️'),
                              ),
                        ),
                      ),
                      const SizedBox(width: _gap),
                      _Side(hidden: haloOnly, child: const HomeTalkTile()),
                      const SizedBox(width: _gap),
                      // Halo in the middle, Apps on the far right.
                      _Side(
                        hidden: pillsHidden && !haloShown,
                        child: const HomeHaloTile(),
                      ),
                      const SizedBox(width: _gap),
                      // Locked during the first run: dimmed in its place
                      // (no gap in the row), and a tap says why.
                      _Side(
                        hidden: pillsHidden,
                        child: HomeCandyTile(
                          key: ref.watch(coachMarkKeysProvider).playButtonKey,
                          color: AppColors.candyBlue,
                          glyph: '👥',
                          label: 'People',
                          semanticLabel: peopleLocked
                              ? 'People, unlocks after your first steps '
                                    'with Noa'
                              : 'People: friends, chats and connections',
                          dimmed: peopleLocked,
                          // Something waiting in Friends, Chats or
                          // Connections (a message, a request, the circle).
                          dot:
                              !peopleLocked &&
                              ref.watch(playHubPendingProvider),
                          onTap: peopleLocked
                              ? () => showAppToast(_peopleLockedHint)
                              : () => ref
                                    .read(playHubOpenRequestProvider.notifier)
                                    .request(),
                        ),
                      ),
                      const SizedBox(width: _gap),
                      _Side(
                        hidden: pillsHidden,
                        child: HomeCandyTile(
                          color: AppColors.candyGreen,
                          glyph: '🛠️',
                          label: 'Apps',
                          semanticLabel: 'MiniApps',
                          onTap: () => ref
                              .read(pageControllerNavigatorProvider.notifier)
                              .animateToPage(
                                HeaderBrandConstants.miniAppPageIndex,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Space between tiles.
  static const double _gap = 10;

  /// Tap on 👥 while the first run still locks it.
  static const String _peopleLockedHint =
      'Hatch your Noa and finish the first steps to unlock 👥 People.';

  /// How much taller the tiles are than the old 56 px disc.
  static const double _tileDrop = HomeCandyTile.height - 56;

  /// The small line in the middle above the tiles: tap it (or swipe up on
  /// the dock) to type.
  Widget _grabLine() {
    return Semantics(
      button: true,
      label: _onGlobal() ? 'Search friends' : 'Type to Noa',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _startTyping,
        child: SizedBox(
          width: 64,
          height: HomeDock.grabHeight,
          child: Center(
            child: Container(
              width: 28,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Memory tile's icon: a red record dot in a white ring, or a red stop
/// square while a memory is being captured.
class _RecordIcon extends StatelessWidget {
  const _RecordIcon({required this.recording});

  final bool recording;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.overlayBubbleBorder, width: 1.5),
      ),
      child: Center(
        child: Container(
          width: recording ? 10 : 13,
          height: recording ? 10 : 13,
          decoration: BoxDecoration(
            color: AppColors.micError,
            shape: recording ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: recording ? BorderRadius.circular(2) : null,
          ),
        ),
      ),
    );
  }
}

/// A tile faded out while something owns the screen (👋 stays, except on
/// setup's Halo-only steps). It keeps its place, so nothing jumps sideways.
class _Side extends StatelessWidget {
  const _Side({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: hidden ? 0 : 1,
          child: child,
        ),
      ),
    );
  }
}

/// "↑ Tap or swipe up to type" (Global: "to search friends") above the dock
/// until the player has done it once. People tap a hint, so the hint itself
/// opens the text box too.
class _TypeHint extends StatelessWidget {
  const _TypeHint({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // Same 26 px footprint as before (HomeActionCapsule.homeReserve
        // counts on it); the sides are wider than the pill for a finger.
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceCardLight.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              text,
              style: AppTypography.bodySmall(
                context,
                fontSize: 11,
                color: AppColors.textPrimaryLight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ✕ left of the text box: back to the dock without sending.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Part of the text box for tap-outside: the tap must reach ✕ and not
    // just close the keyboard. A cream candy square, like the field.
    return TextFieldTapRegion(
      child: CandyButton(
        color: CandyStyle.cream,
        width: CandyStyle.faceHeight,
        semanticLabel: 'Close the text box',
        onTap: onTap,
        child: const Icon(Icons.close_rounded, size: 24),
      ),
    );
  }
}
