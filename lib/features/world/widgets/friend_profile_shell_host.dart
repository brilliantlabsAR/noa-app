import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/services/pvp_challenge_entry.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/widgets/friend_profile_overlay.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Mounts [FriendProfileOverlay] in the shell OverlayPortal (above chat input).
///
/// State stays in [mapMarkerUiProvider.openProfile]. Map-layer cleanup on close
/// is handled by [WorldPage] listening for profile → null.
class FriendProfileShellHost extends ConsumerWidget {
  const FriendProfileShellHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Any full-screen flow (encounter, wizard, …) replaces the card,
    // whatever started it.
    ref.listen<ActiveOverlayKind>(activeOverlayKindProvider, (_, next) {
      if (next != ActiveOverlayKind.none &&
          ref.read(mapMarkerUiProvider).openProfile != null) {
        ref.read(mapMarkerUiProvider.notifier).closeProfile();
      }
    });
    final profile = ref.watch(mapMarkerUiProvider.select((s) => s.openProfile));
    if (profile == null) {
      return const SizedBox.shrink();
    }
    final origin = ref.watch(
      mapMarkerUiProvider.select((s) => s.overlayOrigin),
    );

    final originRect = ref.watch(
      mapMarkerUiProvider.select((s) => s.originRectFor(profile.userId)),
    );

    return Positioned.fill(
      child: FriendProfileOverlay(
        key: ValueKey('profile_${profile.userId}'),
        profile: profile,
        scaleOrigin: origin,
        originRect: originRect,
        onClose: () {
          ref.read(mapMarkerUiProvider.notifier).closeProfile();
        },
        onChallenge: () async {
          final allowed = await ref.ensureGenesisCompletedForFeature();
          if (!allowed) {
            return;
          }
          final open = ref.read(mapMarkerUiProvider).openProfile ?? profile;
          ref
              .read(mapMarkerUiProvider.notifier)
              .closeProfile(clearSelection: false);
          ref
              .read(challengeWizardProvider.notifier)
              .start(
                ChallengeOpponentData(
                  userId: open.userId,
                  name: open.name,
                  avatarUrl: open.avatarUrl,
                ),
              );
        },
        onMessage: (p) {
          ref
              .read(mapMarkerUiProvider.notifier)
              .closeProfile(clearSelection: false);
          ref
              .read(postsTalkControllerProvider.notifier)
              .openDmWith(
                userId: p.userId,
                name: p.name,
                avatarUrl: p.avatarUrl,
              );
        },
        onOpenChallenge: (p) async {
          ref.read(mapMarkerUiProvider.notifier).closeProfile();
          final relation = ref.read(pvpRelationsProvider)[p.userId];
          final bool opened;
          if (relation != null &&
              relation.isActionable &&
              (relation.challengeId?.isNotEmpty ?? false)) {
            // A fresh read decides; its "nothing to do" is final (no older
            // snapshot is opened after it).
            opened = await openPvpFromRelation(
              ref,
              relation: relation,
              friendUserId: p.userId,
              friendName: p.name,
              friendAvatarUrl: p.avatarUrl,
            );
          } else {
            opened = await openPvpFromFriendLastChallenge(
              ref,
              friendUserId: p.userId,
              friendName: p.name,
              friendAvatarUrl: p.avatarUrl,
              preview: p.lastChallenge,
              lastChallengeDataRaw: p.lastChallengeDataRaw,
            );
          }
          if (!opened) {
            // A fresh "nothing to do" already updated the relation; one still
            // actionable means the read failed.
            final now = ref.read(pvpRelationsProvider)[p.userId];
            if (now?.isActionable ?? false) {
              LocalNotification.showError(
                "Couldn't open the match. Please try again.",
              );
            } else {
              LocalNotification.showInfo(
                'Nothing to play with ${p.name} right now.',
              );
            }
          }
        },
      ),
    );
  }
}
