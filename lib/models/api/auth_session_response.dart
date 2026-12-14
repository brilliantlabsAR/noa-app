import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/models/api/user_profile_detail.dart';

part 'auth_session_response.freezed.dart';
part 'auth_session_response.g.dart';

/// Response from OTP verify and OAuth login (`EmailOTPVerifyResponse`).
@freezed
sealed class AuthSessionResponse with _$AuthSessionResponse {
  const AuthSessionResponse._();

  const factory AuthSessionResponse({
    required UserProfileDetail user,
    required String access,
    required String refresh,
    int? accessExpiresAt,
    int? refreshExpiresAt,
  }) = _AuthSessionResponse;

  factory AuthSessionResponse.fromJson(Map<String, dynamic> json) =>
      _$AuthSessionResponseFromJson(json);

  DateTime? get accessExpiresAtDateTime {
    final epoch = accessExpiresAt;
    if (epoch == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true);
  }
}
