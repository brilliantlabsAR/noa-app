import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/game/providers/play_hub_pending_provider.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_chats_tab.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_connections_tab.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_friends_tab.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_tabs.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/widgets/global/overlay_sheet_chrome.dart';
import 'package:noa/widgets/global/tile_origin_transition.dart';

final _log = Logger('PlayHubSheet');

/// The People sheet: everything about other people (friends with live
/// matches on top, chats, connections and the circle). Making an NPC is
/// freeing a shadow now, so there is no create form here.
///
/// [hostRef] belongs to the header, which outlives the sheet — a friend's
/// card and a match open through it after the sheet has closed.
Future<void> showPlayHubSheet(BuildContext context, WidgetRef hostRef) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // Grows out of the dock's People tile as it opens (and back into it).
    builder: (sheetContext) => TileOriginTransition(
      animation:
          ModalRoute.of(sheetContext)?.animation ?? kAlwaysCompleteAnimation,
      originKey: hostRef.read(coachMarkKeysProvider).playButtonKey,
      // A drag on the sheet drives the route animation: no fade under it.
      holdWhileRouteActive: true,
      child: PlayHubSheet(
        onOpenFriend: (friend) =>
            _openFriendCard(sheetContext, hostRef, friend),
        onChallenge: (friend) =>
            unawaited(_challenge(sheetContext, hostRef, friend)),
        onOpenMatch: (match) => _openMatch(sheetContext, hostRef, match),
      ),
    ),
  );
}

/// Tapping a friend's name opens the same card as tapping their avatar on
/// the map, over whatever page is showing; their Challenge chip still starts
/// a challenge straight away.
void _openFriendCard(
  BuildContext sheetContext,
  WidgetRef hostRef,
  FriendSearchUser friend,
) {
  _log.info('[PLAY_HUB] friend card ${friend.userId}');
  Navigator.of(sheetContext).pop();
  hostRef
      .read(mapMarkerUiProvider.notifier)
      .openFriendCard(
        userId: friend.userId,
        name: friend.displayName,
        avatarUrl: friend.avatar,
      );
}

Future<void> _challenge(
  BuildContext sheetContext,
  WidgetRef hostRef,
  FriendSearchUser friend,
) async {
  final allowed = await hostRef.ensureGenesisCompletedForFeature();
  if (!allowed || !sheetContext.mounted) {
    return;
  }
  _log.info('[PLAY_HUB] challenge ${friend.userId}');
  Navigator.of(sheetContext).pop();
  // Same as challenging from a map profile: the opponent's avatar is
  // selected on the map behind the wizard.
  hostRef.read(mapProfileTapProvider.notifier).tap(friend);
  hostRef
      .read(challengeWizardProvider.notifier)
      .start(
        ChallengeOpponentData(
          userId: friend.userId,
          name: friend.displayName,
          avatarUrl: friend.avatar,
        ),
      );
}

void _openMatch(BuildContext sheetContext, WidgetRef hostRef, PvpMatch match) {
  if (!match.needsPlayer) {
    // Nothing to play yet: open their card instead, so the player can
    // still message them while the match waits.
    _openFriendCard(sheetContext, hostRef, match.opponent);
    return;
  }
  Navigator.of(sheetContext).pop();
  unawaited(openPvpMatch(hostRef, match));
}

class PlayHubSheet extends ConsumerStatefulWidget {
  const PlayHubSheet({
    super.key,
    required this.onOpenFriend,
    required this.onChallenge,
    required this.onOpenMatch,
  });

  final ValueChanged<FriendSearchUser> onOpenFriend;
  final ValueChanged<FriendSearchUser> onChallenge;
  final ValueChanged<PvpMatch> onOpenMatch;

  /// Share of the screen height the body takes.
  static const double bodyHeightFraction = 0.62;

  @override
  ConsumerState<PlayHubSheet> createState() => _PlayHubSheetState();
}

class _PlayHubSheetState extends ConsumerState<PlayHubSheet> {
  /// Grab handle + title + a little air above the panel.
  static const double _chromeHeight = 120;

  /// Opens on the first tab with something new (a message, a request),
  /// else Friends.
  late PlayHubTab _tab = _firstWithDot();

  PlayHubTab _firstWithDot() {
    if (ref.read(playHubFriendsPendingProvider)) {
      return PlayHubTab.friends;
    }
    if (ref.read(playHubChatsPendingProvider)) {
      return PlayHubTab.chats;
    }
    if (ref.read(playHubConnectionsPendingProvider)) {
      return PlayHubTab.connections;
    }
    return PlayHubTab.friends;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Fixed height, but never taller than the room above the keyboard
    // (friend search) — header strip + handle take ~120.
    final room =
        media.size.height -
        media.viewInsets.bottom -
        media.padding.top -
        _chromeHeight;
    final bodyHeight = (media.size.height * PlayHubSheet.bodyHeightFraction)
        .clamp(0.0, room < 160 ? 160.0 : room);
    // The keyboard inset sits inside the panel: outside it, the panel ended
    // at the keyboard's top edge and the dark barrier showed through the
    // keyboard's rounded corners (iOS 26).
    return Align(
      alignment: Alignment.bottomCenter,
      child: OverlaySheetChrome(
        shrinkWrap: true,
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: PlayHubTabs(
                      selected: _tab,
                      onSelected: (tab) => setState(() => _tab = tab),
                    ),
                  ),
                  SizedBox(
                    height: bodyHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      // Same tab cross-fade the hub had before (none with
                      // Reduce Motion).
                      child: AnimatedSwitcher(
                        duration: media.disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: KeyedSubtree(
                          key: ValueKey(_tab),
                          child: switch (_tab) {
                            PlayHubTab.friends => PlayHubFriendsTab(
                              onOpenFriend: widget.onOpenFriend,
                              onChallenge: widget.onChallenge,
                              onOpenMatch: widget.onOpenMatch,
                            ),
                            PlayHubTab.chats => const PlayHubChatsTab(),
                            PlayHubTab.connections =>
                              const PlayHubConnectionsTab(),
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
