// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'avatar_source.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

StorageFileAvatarSource _$StorageFileAvatarSourceFromJson(
  Map<String, dynamic> json,
) => StorageFileAvatarSource(
  bucketId: json['bucketId'] as String,
  fileId: json['fileId'] as String,
  $type: json['runtimeType'] as String?,
);

Map<String, dynamic> _$StorageFileAvatarSourceToJson(
  StorageFileAvatarSource instance,
) => <String, dynamic>{
  'bucketId': instance.bucketId,
  'fileId': instance.fileId,
  'runtimeType': instance.$type,
};

UrlAvatarSource _$UrlAvatarSourceFromJson(Map<String, dynamic> json) =>
    UrlAvatarSource(
      json['url'] as String,
      $type: json['runtimeType'] as String?,
    );

Map<String, dynamic> _$UrlAvatarSourceToJson(UrlAvatarSource instance) =>
    <String, dynamic>{'url': instance.url, 'runtimeType': instance.$type};

BytesAvatarSource _$BytesAvatarSourceFromJson(Map<String, dynamic> json) =>
    BytesAvatarSource(
      const Uint8ListConverter().fromJson(json['bytes'] as String),
      $type: json['runtimeType'] as String?,
    );

Map<String, dynamic> _$BytesAvatarSourceToJson(BytesAvatarSource instance) =>
    <String, dynamic>{
      'bytes': const Uint8ListConverter().toJson(instance.bytes),
      'runtimeType': instance.$type,
    };

AssetAvatarSource _$AssetAvatarSourceFromJson(Map<String, dynamic> json) =>
    AssetAvatarSource(
      json['assetPath'] as String,
      $type: json['runtimeType'] as String?,
    );

Map<String, dynamic> _$AssetAvatarSourceToJson(AssetAvatarSource instance) =>
    <String, dynamic>{
      'assetPath': instance.assetPath,
      'runtimeType': instance.$type,
    };
