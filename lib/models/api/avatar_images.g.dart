// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'avatar_images.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AvatarSizeUrls _$AvatarSizeUrlsFromJson(Map<String, dynamic> json) =>
    _AvatarSizeUrls(
      original: json['original'] as String? ?? '',
      thumbnail: json['thumbnail'] as String? ?? '',
      small: json['small'] as String? ?? '',
      medium: json['medium'] as String? ?? '',
      large: json['large'] as String? ?? '',
    );

Map<String, dynamic> _$AvatarSizeUrlsToJson(_AvatarSizeUrls instance) =>
    <String, dynamic>{
      'original': instance.original,
      'thumbnail': instance.thumbnail,
      'small': instance.small,
      'medium': instance.medium,
      'large': instance.large,
    };

_AvatarImages _$AvatarImagesFromJson(Map<String, dynamic> json) =>
    _AvatarImages(
      avatarId: json['avatarId'] as String? ?? '',
      avatarVersion: (json['avatarVersion'] as num?)?.toInt() ?? 0,
      avatars: json['avatars'] == null
          ? null
          : AvatarSizeUrls.fromJson(json['avatars'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$AvatarImagesToJson(_AvatarImages instance) =>
    <String, dynamic>{
      'avatarId': instance.avatarId,
      'avatarVersion': instance.avatarVersion,
      'avatars': instance.avatars,
    };

_AvatarPosesResponse _$AvatarPosesResponseFromJson(Map<String, dynamic> json) =>
    _AvatarPosesResponse(
      avatarId: json['avatarId'] as String? ?? '',
      avatarVersion: (json['avatarVersion'] as num?)?.toInt() ?? 0,
      avatars:
          (json['avatars'] as Map<String, dynamic>?)?.map(
            (k, e) =>
                MapEntry(k, AvatarSizeUrls.fromJson(e as Map<String, dynamic>)),
          ) ??
          const <String, AvatarSizeUrls>{},
    );

Map<String, dynamic> _$AvatarPosesResponseToJson(
  _AvatarPosesResponse instance,
) => <String, dynamic>{
  'avatarId': instance.avatarId,
  'avatarVersion': instance.avatarVersion,
  'avatars': instance.avatars,
};
