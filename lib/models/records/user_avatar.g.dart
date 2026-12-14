// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_avatar.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_UserAvatar _$UserAvatarFromJson(Map<String, dynamic> json) => _UserAvatar(
  id: json[r'$id'] as String,
  userId: json['userId'] as String,
  fileId: json['fileId'] as String,
  bucketId: json['bucketId'] as String? ?? 'avatars',
  isGenesis: json['isGenesis'] as bool? ?? false,
  animalId: json['animalId'] as String?,
  personalityType: json['personalityType'] as String?,
  activityContext: json['activityContext'] as String?,
  createdAt: json[r'$createdAt'] as String,
  updatedAt: json[r'$updatedAt'] as String,
);

Map<String, dynamic> _$UserAvatarToJson(_UserAvatar instance) =>
    <String, dynamic>{
      r'$id': instance.id,
      'userId': instance.userId,
      'fileId': instance.fileId,
      'bucketId': instance.bucketId,
      'isGenesis': instance.isGenesis,
      'animalId': instance.animalId,
      'personalityType': instance.personalityType,
      'activityContext': instance.activityContext,
      r'$createdAt': instance.createdAt,
      r'$updatedAt': instance.updatedAt,
    };
