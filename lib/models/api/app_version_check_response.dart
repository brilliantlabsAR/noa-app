import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_version_check_response.freezed.dart';
part 'app_version_check_response.g.dart';

/// Response from `GET /api/v1/app/version-check`.
@freezed
sealed class AppVersionCheckResponse with _$AppVersionCheckResponse {
  const factory AppVersionCheckResponse({
    @JsonKey(name: 'force_update') @Default(false) bool forceUpdate,
    @JsonKey(name: 'soft_update') @Default(false) bool softUpdate,
    @JsonKey(name: 'min_supported_version')
    @Default('')
    String minSupportedVersion,
    @JsonKey(name: 'min_supported_build') @Default(0) int minSupportedBuild,
    @JsonKey(name: 'latest_version') @Default('') String latestVersion,
    @JsonKey(name: 'latest_build') @Default(0) int latestBuild,
    @JsonKey(name: 'update_url') @Default('') String updateUrl,
    @Default('') String message,
  }) = _AppVersionCheckResponse;

  factory AppVersionCheckResponse.fromJson(Map<String, dynamic> json) =>
      _$AppVersionCheckResponseFromJson(json);
}
