// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_location.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ProfileLocation _$ProfileLocationFromJson(Map<String, dynamic> json) =>
    _ProfileLocation(
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$ProfileLocationToJson(_ProfileLocation instance) =>
    <String, dynamic>{
      'latitude': instance.latitude,
      'longitude': instance.longitude,
    };
