// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_session_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AuthSessionResponse _$AuthSessionResponseFromJson(Map<String, dynamic> json) =>
    _AuthSessionResponse(
      user: UserProfileDetail.fromJson(json['user'] as Map<String, dynamic>),
      access: json['access'] as String,
      refresh: json['refresh'] as String,
      accessExpiresAt: (json['accessExpiresAt'] as num?)?.toInt(),
      refreshExpiresAt: (json['refreshExpiresAt'] as num?)?.toInt(),
    );

Map<String, dynamic> _$AuthSessionResponseToJson(
  _AuthSessionResponse instance,
) => <String, dynamic>{
  'user': instance.user,
  'access': instance.access,
  'refresh': instance.refresh,
  'accessExpiresAt': instance.accessExpiresAt,
  'refreshExpiresAt': instance.refreshExpiresAt,
};
