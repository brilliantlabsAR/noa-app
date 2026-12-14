// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_version_check_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AppVersionCheckResponse _$AppVersionCheckResponseFromJson(
  Map<String, dynamic> json,
) => _AppVersionCheckResponse(
  forceUpdate: json['force_update'] as bool? ?? false,
  softUpdate: json['soft_update'] as bool? ?? false,
  minSupportedVersion: json['min_supported_version'] as String? ?? '',
  minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 0,
  latestVersion: json['latest_version'] as String? ?? '',
  latestBuild: (json['latest_build'] as num?)?.toInt() ?? 0,
  updateUrl: json['update_url'] as String? ?? '',
  message: json['message'] as String? ?? '',
);

Map<String, dynamic> _$AppVersionCheckResponseToJson(
  _AppVersionCheckResponse instance,
) => <String, dynamic>{
  'force_update': instance.forceUpdate,
  'soft_update': instance.softUpdate,
  'min_supported_version': instance.minSupportedVersion,
  'min_supported_build': instance.minSupportedBuild,
  'latest_version': instance.latestVersion,
  'latest_build': instance.latestBuild,
  'update_url': instance.updateUrl,
  'message': instance.message,
};
