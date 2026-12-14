import 'package:freezed_annotation/freezed_annotation.dart';

part 'email_verification_status_response.freezed.dart';
part 'email_verification_status_response.g.dart';

/// Response from `GET /api/auth/email/verification/status/`.
@freezed
sealed class EmailVerificationStatusResponse
    with _$EmailVerificationStatusResponse {
  const factory EmailVerificationStatusResponse({
    @Default('') String email,
    @Default(false) bool emailVerified,
    @Default(false) bool verificationRequired,
    @Default(false) bool applePrivateRelay,
  }) = _EmailVerificationStatusResponse;

  factory EmailVerificationStatusResponse.fromJson(Map<String, dynamic> json) =>
      _$EmailVerificationStatusResponseFromJson(json);
}
