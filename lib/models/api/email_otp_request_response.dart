import 'package:freezed_annotation/freezed_annotation.dart';

part 'email_otp_request_response.freezed.dart';
part 'email_otp_request_response.g.dart';

/// Response from `POST /api/auth/login/email/`.
@freezed
sealed class EmailOtpRequestResponse with _$EmailOtpRequestResponse {
  const factory EmailOtpRequestResponse({
    @Default('') String detail,
    @Default('') String email,
    @Default('') String status,
    @Default(true) bool otpRequired,
    @Default(false) bool emailSent,
  }) = _EmailOtpRequestResponse;

  factory EmailOtpRequestResponse.fromJson(Map<String, dynamic> json) =>
      _$EmailOtpRequestResponseFromJson(json);
}
