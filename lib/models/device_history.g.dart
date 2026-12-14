// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'device_history.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_DeviceHistory _$DeviceHistoryFromJson(Map<String, dynamic> json) =>
    _DeviceHistory(
      id: json['id'] as String,
      name: json['name'] as String,
      macAddress: json['macAddress'] as String,
      lastConnected: DateTime.parse(json['lastConnected'] as String),
      type: json['type'] as String? ?? 'frame',
      firmwareVersion: json['firmwareVersion'] as String? ?? null,
      nickname: json['nickname'] as String? ?? null,
    );

Map<String, dynamic> _$DeviceHistoryToJson(_DeviceHistory instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'macAddress': instance.macAddress,
      'lastConnected': instance.lastConnected.toIso8601String(),
      'type': instance.type,
      'firmwareVersion': instance.firmwareVersion,
      'nickname': instance.nickname,
    };
