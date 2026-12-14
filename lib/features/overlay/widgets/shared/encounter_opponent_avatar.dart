import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/services/game/pve_npc_avatar.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';
import 'package:noa/widgets/remote_network_image.dart';

/// Opponent portrait for encounters — remote [npc_avatar_url] or bundled asset.
class EncounterOpponentAvatar extends StatelessWidget {
  const EncounterOpponentAvatar({
    super.key,
    required this.avatarUrl,
    this.fallbackUrl,
    this.isNpc = false,
    this.fit = BoxFit.contain,
    this.filterQuality = FilterQuality.none,
    this.fallback,
    this.width,
    this.height,
  });

  final String avatarUrl;

  /// Second portrait (the NPC's map pin) tried when [avatarUrl] is empty or
  /// fails to load.
  final String? fallbackUrl;

  /// NPCs never show the embryo — that art means a player who has not
  /// hatched. With no loadable image an NPC slot keeps the loader.
  final bool isNpc;

  final BoxFit fit;
  final FilterQuality filterQuality;
  final Widget? fallback;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final image = _buildImage();
    if (width != null || height != null) {
      return image;
    }
    // Unsized = the big avatar slot. Take the slot's full width like a
    // full-size portrait does, so a smaller file (a 128/256 px user-card
    // variant) is scaled up instead of drawn at its own tiny pixel size.
    return SizedBox(width: double.infinity, child: image);
  }

  Widget _buildImage() {
    if (isNpc) {
      return _buildNpcImage();
    }
    final resolved = avatarUrl.trim().isNotEmpty
        ? avatarUrl.trim()
        : AvatarConstants.pvcNpcDefaultAvatarAsset;

    if (isLocalAvatarAssetPath(resolved)) {
      return Image.asset(
        resolved,
        fit: fit,
        filterQuality: filterQuality,
        width: width,
        height: height,
        errorBuilder: (_, _, _) {
          return Image.asset(
            AvatarConstants.pvcNpcDefaultAvatarAsset,
            fit: fit,
            filterQuality: filterQuality,
            width: width,
            height: height,
          );
        },
      );
    }

    return RemoteNetworkImage(
      url: resolved,
      fit: fit,
      filterQuality: filterQuality,
      width: width,
      height: height,
      placeholder: NoaAvatarLoader(width: width, height: height),
      fallback:
          fallback ??
          Image.asset(
            AvatarConstants.pvcNpcDefaultAvatarAsset,
            fit: fit,
            filterQuality: filterQuality,
            width: width,
            height: height,
          ),
    );
  }

  Widget _buildNpcImage() {
    final urls = <String>{
      for (final url in [avatarUrl, fallbackUrl ?? ''])
        if (url.trim().isNotEmpty && !isLocalAvatarAssetPath(url.trim()))
          url.trim(),
    }.toList(growable: false);
    Widget image = NoaAvatarLoader(width: width, height: height);
    for (final url in urls.reversed) {
      image = RemoteNetworkImage(
        url: url,
        fit: fit,
        filterQuality: filterQuality,
        width: width,
        height: height,
        placeholder: NoaAvatarLoader(width: width, height: height),
        fallback: image,
      );
    }
    return image;
  }
}
