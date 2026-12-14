// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_verification_status_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_EmailVerificationStatusResponse _$EmailVerificationStatusResponseFromJson(
  Map<String, dynamic> json,
) => _EmailVerificationStatusResponse(
  email: json['email'] as String? ?? '',
  emailVerified: json['emailVerified'] as bool? ?? false,
  verificationRequired: json['verificationRequired'] as bool? ?? false,
  applePrivateRelay: json['applePrivateRelay'] as bool? ?? false,
);

Map<String, dynamic> _$EmailVerificationStatusResponseToJson(
  _EmailVerificationStatusResponse instance,
) => <String, dynamic>{
  'email': instance.email,
  'emailVerified': instance.emailVerified,
  'verificationRequired': instance.verificationRequired,
  'applePrivateRelay': instance.applePrivateRelay,
};
