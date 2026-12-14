import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/widgets/noa_avatar.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';

/// Resolved portrait for map markers and friend profile overlay.
class WorldMarkerAvatar {
  const WorldMarkerAvatar({this.networkUrl, this.cacheKey, this.assetPath});

  final String? networkUrl;
  final String? cacheKey;
  final String? assetPath;

  bool get useAsset => assetPath != null && assetPath!.isNotEmpty;

  bool get useNetwork {
    final url = networkUrl?.trim() ?? '';
    final key = cacheKey?.trim() ?? '';
    return url.isNotEmpty && key.isNotEmpty;
  }
}

/// Network URL vs embryo asset for map / discover portraits.
///
/// Use [avatarUrl] when present; embryo only if there's no photo.
/// Prefer backend [avatarId]+[avatarVersion]; fall back to `user:{id}@url`
/// (or npc slug) so missing id/version still paints the network portrait.
///
/// NPC map pins pass [npcThumbUrl]/[npcThumbId] (256 px `avatar_thumb`): when
/// present the pin draws from it under its own key, so the full-size
/// [avatarUrl] cached for the profile card is never replaced by the small one.
WorldMarkerAvatar resolveWorldMarkerAvatar({
  required bool isGenesisCompleted,
  required int genesisOnboardingStep,
  String? avatarUrl,
  String? avatarId,
  int? avatarVersion,
  String? userId,
  bool isNpc = false,
  String? npcSlug,
  String? npcThumbUrl,
  String? npcThumbId,
}) {
  if (isNpc) {
    final thumb = resolveNpcThumbMarkerAvatar(
      thumbUrl: npcThumbUrl,
      thumbId: npcThumbId,
      npcSlug: npcSlug,
    );
    if (thumb != null) {
      return thumb;
    }
  }

  final url = avatarUrl?.trim();
  if (url != null && url.isNotEmpty) {
    // Prefer backend id@version; fall back to stable user/npc key so a missing
    // avatarId does not leave the pin stuck on embryo/loader forever.
    final key =
        resolveMapMarkerCacheKey(
          avatarId: avatarId,
          avatarVersion: avatarVersion,
          isNpc: isNpc,
          npcSlug: npcSlug,
        ) ??
        () {
          final uid = userId?.trim() ?? '';
          if (uid.isNotEmpty) {
            return 'user:$uid@url';
          }
          if (isNpc) {
            final slug = (npcSlug ?? '').trim();
            if (slug.isNotEmpty) {
              return 'npc:$slug@url';
            }
          }
          return null;
        }();
    return WorldMarkerAvatar(networkUrl: url, cacheKey: key);
  }

  if (!isGenesisCompleted) {
    final step = genesisOnboardingStep.clamp(
      0,
      AvatarConstants.maxEmbryoStageAssetIndex,
    );
    return WorldMarkerAvatar(assetPath: AvatarConstants.embryoAsset(step));
  }

  // Named/hatched but URL not in yet — loader, not embryo (NPCs keep stage_0).
  if (isNpc) {
    return const WorldMarkerAvatar(
      assetPath: 'assets/images/embryo/stage_0.png',
    );
  }
  return const WorldMarkerAvatar();
}

/// The NPC pin's 256 px thumbnail, or null to fall back to the full avatar.
///
/// Keyed by the unsigned bucket path (`thumb:{avatar_thumb_id}`), never the
/// signed URL, which is re-signed on every publish.
WorldMarkerAvatar? resolveNpcThumbMarkerAvatar({
  String? thumbUrl,
  String? thumbId,
  String? npcSlug,
}) {
  final url = thumbUrl?.trim() ?? '';
  if (url.isEmpty) {
    return null;
  }
  final id = thumbId?.trim() ?? '';
  if (id.isNotEmpty) {
    return WorldMarkerAvatar(networkUrl: url, cacheKey: 'thumb:$id');
  }
  final slug = npcSlug?.trim().toLowerCase() ?? '';
  if (slug.isNotEmpty) {
    return WorldMarkerAvatar(networkUrl: url, cacheKey: 'npc:$slug@thumb');
  }
  return null;
}

/// NPC slug for synthetic keys: avatarName → username → userId.
String? npcMapAvatarSlug({
  String? avatarName,
  String? username,
  String? userId,
}) {
  for (final raw in [avatarName, username, userId]) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
  }
  return null;
}

/// Small discover portrait for typeahead rows (same rules as map markers).
class WorldDiscoverRowAvatar extends StatelessWidget {
  const WorldDiscoverRowAvatar({
    super.key,
    required this.isGenesisCompleted,
    required this.genesisOnboardingStep,
    this.avatarUrl,
    this.avatarId,
    this.avatarVersion,
    this.userId,
    this.isNpc = false,
    this.npcSlug,
    this.size = 28,
  });

  final bool isGenesisCompleted;
  final int genesisOnboardingStep;
  final String? avatarUrl;
  final String? avatarId;
  final int? avatarVersion;
  final String? userId;
  final bool isNpc;
  final String? npcSlug;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveWorldMarkerAvatar(
      isGenesisCompleted: isGenesisCompleted,
      genesisOnboardingStep: genesisOnboardingStep,
      avatarUrl: avatarUrl,
      avatarId: avatarId,
      avatarVersion: avatarVersion,
      userId: userId,
      isNpc: isNpc,
      npcSlug: npcSlug,
    );

    if (resolved.useAsset) {
      return Image.asset(
        resolved.assetPath!,
        width: size,
        height: size,
        // The embryo art is 2048 px: decode it at the size drawn, not
        // 16 MB per picture for a row icon.
        cacheWidth: _decodePx(context),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    }

    final url = resolved.networkUrl?.trim() ?? '';
    final key = resolved.cacheKey?.trim() ?? '';
    if (url.isNotEmpty && key.isNotEmpty) {
      return NoaAvatar(
        url: url,
        cacheKey: key,
        size: size,
        fit: BoxFit.contain,
      );
    }

    // URL but no cacheKey, or hatched with URL still loading: loader, not embryo.
    if (url.isNotEmpty || (isGenesisCompleted && !isNpc)) {
      return NoaAvatarLoader(width: size, height: size);
    }

    return _fallback(context);
  }

  /// Physical pixels for [size] on this screen.
  int _decodePx(BuildContext context) =>
      (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 1024);

  Widget _fallback(BuildContext context) {
    return Image.asset(
      'assets/images/embryo/stage_0.png',
      width: size,
      height: size,
      cacheWidth: _decodePx(context),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }
}
