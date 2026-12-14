import 'package:freezed_annotation/freezed_annotation.dart';

part 'email_verification_request_response.freezed.dart';
part 'email_verification_request_response.g.dart';

/// Response from `POST /api/auth/email/verification/request/`.
@freezed
sealed class EmailVerificationRequestResponse
    with _$EmailVerificationRequestResponse {
  const factory EmailVerificationRequestResponse({
    @Default('') String status,
    @Default('') String detail,
    @Default('') String email,
    @Default(false) bool emailSent,
  }) = _EmailVerificationRequestResponse;

  factory EmailVerificationRequestResponse.fromJson(
    Map<String, dynamic> json,
  ) => _$EmailVerificationRequestResponseFromJson(json);
}
