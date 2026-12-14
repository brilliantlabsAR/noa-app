// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_evolution.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ProfileEvolution _$ProfileEvolutionFromJson(Map<String, dynamic> json) =>
    _ProfileEvolution(
      pendingQuestionId: (json['pendingQuestionId'] as num?)?.toInt() ?? 0,
      evolutionLevel: (json['evolutionLevel'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'pending',
    );

Map<String, dynamic> _$ProfileEvolutionToJson(_ProfileEvolution instance) =>
    <String, dynamic>{
      'pendingQuestionId': instance.pendingQuestionId,
      'evolutionLevel': instance.evolutionLevel,
      'status': instance.status,
    };
