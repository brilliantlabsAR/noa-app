// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_otp_request_response.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_EmailOtpRequestResponse _$EmailOtpRequestResponseFromJson(
  Map<String, dynamic> json,
) => _EmailOtpRequestResponse(
  detail: json['detail'] as String? ?? '',
  email: json['email'] as String? ?? '',
  status: json['status'] as String? ?? '',
  otpRequired: json['otpRequired'] as bool? ?? true,
  emailSent: json['emailSent'] as bool? ?? false,
);

Map<String, dynamic> _$EmailOtpRequestResponseToJson(
  _EmailOtpRequestResponse instance,
) => <String, dynamic>{
  'detail': instance.detail,
  'email': instance.email,
  'status': instance.status,
  'otpRequired': instance.otpRequired,
  'emailSent': instance.emailSent,
};
