// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_verification_request_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_EmailVerificationRequestResponse _$EmailVerificationRequestResponseFromJson(
  Map<String, dynamic> json,
) => _EmailVerificationRequestResponse(
  status: json['status'] as String? ?? '',
  detail: json['detail'] as String? ?? '',
  email: json['email'] as String? ?? '',
  emailSent: json['emailSent'] as bool? ?? false,
);

Map<String, dynamic> _$EmailVerificationRequestResponseToJson(
  _EmailVerificationRequestResponse instance,
) => <String, dynamic>{
  'status': instance.status,
  'detail': instance.detail,
  'email': instance.email,
  'emailSent': instance.emailSent,
};
