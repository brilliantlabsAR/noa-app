import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/avatar/avatar_display.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/avatar/models/avatar_source.dart';

/// Area above the white card: the current-user avatar.
class GrowthHudTopSlot extends StatelessWidget {
  const GrowthHudTopSlot({super.key});

  @override
  Widget build(BuildContext context) {
    // Visibility / fly-up is owned by [GrowthHudCarouselOverlay].
    return const _StatsTopAvatar();
  }
}

class _StatsTopAvatar extends ConsumerWidget {
  const _StatsTopAvatar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cachedBytes = ref.watch(cachedAvatarBytesProvider).value;
    final avatarUrl = ref.watch(currentUserAvatarUrlProvider);
    final avatarCacheKey = ref.watch(currentUserAvatarCacheKeyProvider);
    // Same gate as the map avatar: before the hatch reveal the URL is the
    // hatched sprite, so falling back to it spoiled the reveal here.
    final exposeHatched = ref.watch(exposeHatchedAvatarBytesProvider);
    const size = GrowthHudLayoutConstants.statsTopAvatarSize;

    AvatarSource? source;
    if (cachedBytes != null && cachedBytes.isNotEmpty) {
      source = AvatarSource.bytes(cachedBytes);
    } else if (exposeHatched && avatarUrl != null && avatarUrl.isNotEmpty) {
      source = AvatarSource.url(avatarUrl);
    }

    return SizedBox(
      height: GrowthHudLayoutConstants.maxTopSlotHeight,
      width: double.infinity,
      child: Align(
        alignment: Alignment.bottomCenter,
        // No circular clip — the full sprite (head, wings, feet) must show.
        child: SizedBox(
          width: size,
          height: size,
          child: AvatarDisplay(
            source: source,
            cacheKey: avatarCacheKey,
            reservedTop: 0,
            reservedBottom: 0,
            heightFraction: 1,
            bottomBaselinePadding: 0,
            ignorePointers: true,
          ),
        ),
      ),
    );
  }
}
