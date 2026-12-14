// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'agent.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AgentRecord _$AgentRecordFromJson(Map<String, dynamic> json) => _AgentRecord(
  id: json[r'$id'] as String,
  name: json['name'] as String,
  description: json['description'] as String?,
  isDefault: json['isDefault'] as bool? ?? false,
  isActive: json['isActive'] as bool? ?? true,
  createdAt: json[r'$createdAt'] as String,
  updatedAt: json[r'$updatedAt'] as String,
);

Map<String, dynamic> _$AgentRecordToJson(_AgentRecord instance) =>
    <String, dynamic>{
      r'$id': instance.id,
      'name': instance.name,
      'description': instance.description,
      'isDefault': instance.isDefault,
      'isActive': instance.isActive,
      r'$createdAt': instance.createdAt,
      r'$updatedAt': instance.updatedAt,
    };
