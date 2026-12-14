import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';

part 'avatar_images.freezed.dart';
part 'avatar_images.g.dart';

/// Sized signed URLs for one avatar asset.
@freezed
sealed class AvatarSizeUrls with _$AvatarSizeUrls {
  const AvatarSizeUrls._();

  const factory AvatarSizeUrls({
    @Default('') String original,
    @Default('') String thumbnail,
    @Default('') String small,
    @Default('') String medium,
    @Default('') String large,
  }) = _AvatarSizeUrls;

  factory AvatarSizeUrls.fromJson(Map<String, dynamic> json) =>
      _$AvatarSizeUrlsFromJson(json);

  /// Medium URL when present.
  String? get resolvedMedium {
    final url = medium.trim();
    if (url.isEmpty) {
      return null;
    }
    return url;
  }
}

/// Avatar id/version plus sized signed URLs.
@freezed
sealed class AvatarImages with _$AvatarImages {
  const AvatarImages._();

  const factory AvatarImages({
    @Default('') String avatarId,
    @Default(0) int avatarVersion,
    AvatarSizeUrls? avatars,
  }) = _AvatarImages;

  factory AvatarImages.fromJson(Map<String, dynamic> json) =>
      _$AvatarImagesFromJson(_normalizeAvatarImagesJson(json));

  /// `avatarId@version` (not the signed URL).
  String? get cacheKey => buildAvatarCacheKey(avatarId, avatarVersion);

  String? get mediumUrl => avatars?.resolvedMedium;
}

/// Poses from `GET /api/users/me/avatar-poses/`.
@freezed
sealed class AvatarPosesResponse with _$AvatarPosesResponse {
  const AvatarPosesResponse._();

  const factory AvatarPosesResponse({
    @Default('') String avatarId,
    @Default(0) int avatarVersion,
    @Default(<String, AvatarSizeUrls>{}) Map<String, AvatarSizeUrls> avatars,
  }) = _AvatarPosesResponse;

  factory AvatarPosesResponse.fromJson(Map<String, dynamic> json) =>
      _$AvatarPosesResponseFromJson(_normalizeAvatarPosesJson(json));

  String? get cacheKey => buildAvatarCacheKey(avatarId, avatarVersion);

  /// Halo happy-burst: `happy_bust.medium`.
  String? get happyBustMediumUrl {
    final pose = avatars['happy_bust'];
    return pose?.resolvedMedium;
  }

  String? get happyBustCacheKey =>
      buildHappyBustCacheKey(avatarId, avatarVersion);
}

Map<String, dynamic> _normalizeAvatarImagesJson(Map<String, dynamic> json) {
  final out = Map<String, dynamic>.from(json);
  final id = out['avatarId'];
  if (id != null) {
    out['avatarId'] = id.toString().trim();
  }
  final ver = out['avatarVersion'];
  if (ver is num) {
    out['avatarVersion'] = ver.toInt();
  } else if (ver != null) {
    out['avatarVersion'] = int.tryParse(ver.toString()) ?? 0;
  }
  return out;
}

Map<String, dynamic> _normalizeAvatarPosesJson(Map<String, dynamic> json) {
  final out = _normalizeAvatarImagesJson(json);
  final rawAvatars = out['avatars'];
  if (rawAvatars is Map) {
    final mapped = <String, dynamic>{};
    for (final entry in rawAvatars.entries) {
      final key = entry.key.toString();
      final value = entry.value;
      if (value is Map<String, dynamic>) {
        mapped[key] = value;
      } else if (value is Map) {
        mapped[key] = Map<String, dynamic>.from(value);
      }
    }
    out['avatars'] = mapped;
  }
  return out;
}
