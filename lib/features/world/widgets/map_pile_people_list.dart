import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_pile_members_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';
import 'package:noa/features/world/widgets/map_friend_typeahead.dart';
import 'package:noa/widgets/global/home_action_capsule.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Everyone in the pile whose "+N" circle was tapped (a Global pile, or the
/// Local circle round you), in the same rows as the friend search list. A
/// row opens that player's profile (or NPC's card on Local). Sits above the
/// dock; any change of zoom level closes it.
class MapPilePeopleList extends ConsumerWidget {
  const MapPilePeopleList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A list belongs to the level it opened on: a Local circle's rows mean
    // nothing on Global, and a Global pile's nothing on Local.
    ref.listen<MapZoomLevel>(mapZoomLevelNotifierProvider, (previous, level) {
      if (previous != level) {
        ref.read(mapPileMembersProvider.notifier).close();
      }
    });
    final members = ref.watch(mapPileMembersProvider);

    final media = MediaQuery.of(context);
    final bottomPad =
        media.padding.bottom +
        GrowthHudLayoutConstants.chatInputBottomMargin +
        GrowthHudLayoutConstants.chatInputBarHeight +
        12 +
        HomeActionCapsule.homeReserve;
    // Small phones: never taller than 40% of the screen.
    final maxHeight = (media.size.height * 0.4).clamp(160.0, 320.0);

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomPad + media.viewInsets.bottom,
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SizeTransition(
              sizeFactor: animation,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          );
        },
        child: members == null
            ? const SizedBox.shrink(key: ValueKey('map-pile-list-hidden'))
            : MapFriendTypeahead(
                key: ValueKey('map-pile-list-${members.pile.cellId}'),
                query: '',
                suggestions: members.users,
                loading: members.users.isEmpty && members.loading,
                maxHeight: maxHeight,
                header: _Header(total: members.total),
                footer: _footerFor(context, ref, members),
                onNearEnd: members.error == null
                    ? ref.read(mapPileMembersProvider.notifier).loadMore
                    : null,
                onUserTap: (user) {
                  final localCircle =
                      members.pile.cellId == LocalPeerSlots.pileCellId;
                  ref.read(mapPileMembersProvider.notifier).close();
                  if (localCircle) {
                    ref.read(mapLocalPileTapProvider.notifier).tap(user);
                  } else {
                    ref.read(mapProfileTapProvider.notifier).tap(user);
                  }
                },
              ),
      ),
    );
  }

  Widget? _footerFor(
    BuildContext context,
    WidgetRef ref,
    MapPileMembersState members,
  ) {
    final error = members.error;
    if (error == MapPileMembersError.appUpdate) {
      return const _FooterText('Update Noa to see everyone here.');
    }
    if (error == MapPileMembersError.failed) {
      return _FooterText(
        "Couldn't load everyone. Tap to try again.",
        onTap: ref.read(mapPileMembersProvider.notifier).loadMore,
      );
    }
    if (members.loading && members.users.isNotEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
        ),
      );
    }
    return null;
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.total});

  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 4, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              total == 1 ? '1 person here' : '$total people here',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WorldTheme.clusterSheetTitle(context),
            ),
          ),
          // A small cream candy ✕, like the header's; 44 px tap area.
          Padding(
            padding: const EdgeInsets.all(4),
            child: CandyButton(
              color: CandyStyle.cream,
              width: 34,
              faceHeight: 34,
              radius: 10,
              semanticLabel: 'Close',
              onTap: ref.read(mapPileMembersProvider.notifier).close,
              child: const Icon(Icons.close_rounded, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterText extends StatelessWidget {
  const _FooterText(this.text, {this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(text, style: WorldTheme.clusterSheetSubtitle(context)),
      ),
    );
  }
}
