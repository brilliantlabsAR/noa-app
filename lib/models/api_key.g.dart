// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api_key.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ApiKey _$ApiKeyFromJson(Map<String, dynamic> json) => _ApiKey(
  id: json[r'$id'] as String,
  apiKey: json['apiKey'] as String,
  userId: json['userId'] as String,
  active: json['active'] as bool? ?? true,
  hits: (json['hits'] as num?)?.toInt() ?? 0,
  lastUsed: json['lastUsed'] as String?,
  createdAt: json[r'$createdAt'] as String?,
  updatedAt: json[r'$updatedAt'] as String?,
);

Map<String, dynamic> _$ApiKeyToJson(_ApiKey instance) => <String, dynamic>{
  r'$id': instance.id,
  'apiKey': instance.apiKey,
  'userId': instance.userId,
  'active': instance.active,
  'hits': instance.hits,
  'lastUsed': instance.lastUsed,
  r'$createdAt': instance.createdAt,
  r'$updatedAt': instance.updatedAt,
};
