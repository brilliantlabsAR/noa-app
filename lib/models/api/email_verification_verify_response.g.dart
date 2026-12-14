// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_verification_verify_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_EmailVerificationSubscriptionRefresh
_$EmailVerificationSubscriptionRefreshFromJson(Map<String, dynamic> json) =>
    _EmailVerificationSubscriptionRefresh(
      status: json['status'] as String? ?? '',
      matched: (json['matched'] as num?)?.toInt() ?? 0,
      processed: (json['processed'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$EmailVerificationSubscriptionRefreshToJson(
  _EmailVerificationSubscriptionRefresh instance,
) => <String, dynamic>{
  'status': instance.status,
  'matched': instance.matched,
  'processed': instance.processed,
};

_EmailVerificationVerifyResponse _$EmailVerificationVerifyResponseFromJson(
  Map<String, dynamic> json,
) => _EmailVerificationVerifyResponse(
  email: json['email'] as String? ?? '',
  emailVerified: json['emailVerified'] as bool? ?? true,
  plan: json['plan'] as String? ?? 'free',
  planExpiry: json['planExpiry'] as String?,
  claimedLocalSubscriptions:
      (json['claimedLocalSubscriptions'] as num?)?.toInt() ?? 0,
  subscriptionRefresh: json['subscriptionRefresh'] == null
      ? null
      : EmailVerificationSubscriptionRefresh.fromJson(
          json['subscriptionRefresh'] as Map<String, dynamic>,
        ),
);

Map<String, dynamic> _$EmailVerificationVerifyResponseToJson(
  _EmailVerificationVerifyResponse instance,
) => <String, dynamic>{
  'email': instance.email,
  'emailVerified': instance.emailVerified,
  'plan': instance.plan,
  'planExpiry': instance.planExpiry,
  'claimedLocalSubscriptions': instance.claimedLocalSubscriptions,
  'subscriptionRefresh': instance.subscriptionRefresh,
};
