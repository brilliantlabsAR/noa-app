import 'package:freezed_annotation/freezed_annotation.dart';

part 'email_verification_verify_response.freezed.dart';
part 'email_verification_verify_response.g.dart';

/// Nested Seal reconciliation summary from email verification verify.
@freezed
sealed class EmailVerificationSubscriptionRefresh
    with _$EmailVerificationSubscriptionRefresh {
  const factory EmailVerificationSubscriptionRefresh({
    @Default('') String status,
    @Default(0) int matched,
    @Default(0) int processed,
  }) = _EmailVerificationSubscriptionRefresh;

  factory EmailVerificationSubscriptionRefresh.fromJson(
    Map<String, dynamic> json,
  ) => _$EmailVerificationSubscriptionRefreshFromJson(json);
}

/// Response from `POST /api/auth/email/verification/verify/`.
@freezed
sealed class EmailVerificationVerifyResponse
    with _$EmailVerificationVerifyResponse {
  const factory EmailVerificationVerifyResponse({
    @Default('') String email,
    @Default(true) bool emailVerified,
    @Default('free') String plan,
    String? planExpiry,
    @Default(0) int claimedLocalSubscriptions,
    EmailVerificationSubscriptionRefresh? subscriptionRefresh,
  }) = _EmailVerificationVerifyResponse;

  factory EmailVerificationVerifyResponse.fromJson(Map<String, dynamic> json) =>
      _$EmailVerificationVerifyResponseFromJson(json);
}
