// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'email_otp_request_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EmailOtpRequestResponse {

 String get detail; String get email; String get status; bool get otpRequired; bool get emailSent;
/// Create a copy of EmailOtpRequestResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmailOtpRequestResponseCopyWith<EmailOtpRequestResponse> get copyWith => _$EmailOtpRequestResponseCopyWithImpl<EmailOtpRequestResponse>(this as EmailOtpRequestResponse, _$identity);

  /// Serializes this EmailOtpRequestResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EmailOtpRequestResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmailOtpRequestResponse&&(identical(other.detail, _this.detail) || other.detail == _this.detail)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.otpRequired, _this.otpRequired) || other.otpRequired == _this.otpRequired)&&(identical(other.emailSent, _this.emailSent) || other.emailSent == _this.emailSent));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmailOtpRequestResponse;
  return Object.hash(runtimeType,_this.detail,_this.email,_this.status,_this.otpRequired,_this.emailSent);
}

@override
String toString() {
  final _this = this as EmailOtpRequestResponse;
  return 'EmailOtpRequestResponse(detail: ${_this.detail}, email: ${_this.email}, status: ${_this.status}, otpRequired: ${_this.otpRequired}, emailSent: ${_this.emailSent})';
}


}

/// @nodoc
abstract mixin class $EmailOtpRequestResponseCopyWith<$Res>  {
  factory $EmailOtpRequestResponseCopyWith(EmailOtpRequestResponse value, $Res Function(EmailOtpRequestResponse) _then) = _$EmailOtpRequestResponseCopyWithImpl;
@useResult
$Res call({
 String detail, String email, String status, bool otpRequired, bool emailSent
});




}
/// @nodoc
class _$EmailOtpRequestResponseCopyWithImpl<$Res>
    implements $EmailOtpRequestResponseCopyWith<$Res> {
  _$EmailOtpRequestResponseCopyWithImpl(this._self, this._then);

  final EmailOtpRequestResponse _self;
  final $Res Function(EmailOtpRequestResponse) _then;

/// Create a copy of EmailOtpRequestResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? detail = null,Object? email = null,Object? status = null,Object? otpRequired = null,Object? emailSent = null,}) {
  return _then(EmailOtpRequestResponse(
detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,otpRequired: null == otpRequired ? _self.otpRequired : otpRequired // ignore: cast_nullable_to_non_nullable
as bool,emailSent: null == emailSent ? _self.emailSent : emailSent // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [EmailOtpRequestResponse].
extension EmailOtpRequestResponsePatterns on EmailOtpRequestResponse {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EmailOtpRequestResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EmailOtpRequestResponse() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EmailOtpRequestResponse value)  $default,){
final _that = this;
switch (_that) {
case _EmailOtpRequestResponse():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EmailOtpRequestResponse value)?  $default,){
final _that = this;
switch (_that) {
case _EmailOtpRequestResponse() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String detail,  String email,  String status,  bool otpRequired,  bool emailSent)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EmailOtpRequestResponse() when $default != null:
return $default(_that.detail,_that.email,_that.status,_that.otpRequired,_that.emailSent);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String detail,  String email,  String status,  bool otpRequired,  bool emailSent)  $default,) {final _that = this;
switch (_that) {
case _EmailOtpRequestResponse():
return $default(_that.detail,_that.email,_that.status,_that.otpRequired,_that.emailSent);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String detail,  String email,  String status,  bool otpRequired,  bool emailSent)?  $default,) {final _that = this;
switch (_that) {
case _EmailOtpRequestResponse() when $default != null:
return $default(_that.detail,_that.email,_that.status,_that.otpRequired,_that.emailSent);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EmailOtpRequestResponse implements EmailOtpRequestResponse {
  const _EmailOtpRequestResponse({this.detail = '', this.email = '', this.status = '', this.otpRequired = true, this.emailSent = false});
  factory _EmailOtpRequestResponse.fromJson(Map<String, dynamic> json) => _$EmailOtpRequestResponseFromJson(json);

@override@JsonKey() final  String detail;
@override@JsonKey() final  String email;
@override@JsonKey() final  String status;
@override@JsonKey() final  bool otpRequired;
@override@JsonKey() final  bool emailSent;

/// Create a copy of EmailOtpRequestResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EmailOtpRequestResponseCopyWith<_EmailOtpRequestResponse> get copyWith => __$EmailOtpRequestResponseCopyWithImpl<_EmailOtpRequestResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EmailOtpRequestResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EmailOtpRequestResponse&&(identical(other.detail, detail) || other.detail == detail)&&(identical(other.email, email) || other.email == email)&&(identical(other.status, status) || other.status == status)&&(identical(other.otpRequired, otpRequired) || other.otpRequired == otpRequired)&&(identical(other.emailSent, emailSent) || other.emailSent == emailSent));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,detail,email,status,otpRequired,emailSent);
}

@override
String toString() {
    return 'EmailOtpRequestResponse(detail: $detail, email: $email, status: $status, otpRequired: $otpRequired, emailSent: $emailSent)';
}


}

/// @nodoc
abstract mixin class _$EmailOtpRequestResponseCopyWith<$Res> implements $EmailOtpRequestResponseCopyWith<$Res> {
  factory _$EmailOtpRequestResponseCopyWith(_EmailOtpRequestResponse value, $Res Function(_EmailOtpRequestResponse) _then) = __$EmailOtpRequestResponseCopyWithImpl;
@override @useResult
$Res call({
 String detail, String email, String status, bool otpRequired, bool emailSent
});




}
/// @nodoc
class __$EmailOtpRequestResponseCopyWithImpl<$Res>
    implements _$EmailOtpRequestResponseCopyWith<$Res> {
  __$EmailOtpRequestResponseCopyWithImpl(this._self, this._then);

  final _EmailOtpRequestResponse _self;
  final $Res Function(_EmailOtpRequestResponse) _then;

/// Create a copy of EmailOtpRequestResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? detail = null,Object? email = null,Object? status = null,Object? otpRequired = null,Object? emailSent = null,}) {
  return _then(_EmailOtpRequestResponse(
detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,otpRequired: null == otpRequired ? _self.otpRequired : otpRequired // ignore: cast_nullable_to_non_nullable
as bool,emailSent: null == emailSent ? _self.emailSent : emailSent // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
