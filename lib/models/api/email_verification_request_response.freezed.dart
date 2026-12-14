// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'email_verification_request_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EmailVerificationRequestResponse {

 String get status; String get detail; String get email; bool get emailSent;
/// Create a copy of EmailVerificationRequestResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmailVerificationRequestResponseCopyWith<EmailVerificationRequestResponse> get copyWith => _$EmailVerificationRequestResponseCopyWithImpl<EmailVerificationRequestResponse>(this as EmailVerificationRequestResponse, _$identity);

  /// Serializes this EmailVerificationRequestResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EmailVerificationRequestResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmailVerificationRequestResponse&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.detail, _this.detail) || other.detail == _this.detail)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.emailSent, _this.emailSent) || other.emailSent == _this.emailSent));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmailVerificationRequestResponse;
  return Object.hash(runtimeType,_this.status,_this.detail,_this.email,_this.emailSent);
}

@override
String toString() {
  final _this = this as EmailVerificationRequestResponse;
  return 'EmailVerificationRequestResponse(status: ${_this.status}, detail: ${_this.detail}, email: ${_this.email}, emailSent: ${_this.emailSent})';
}


}

/// @nodoc
abstract mixin class $EmailVerificationRequestResponseCopyWith<$Res>  {
  factory $EmailVerificationRequestResponseCopyWith(EmailVerificationRequestResponse value, $Res Function(EmailVerificationRequestResponse) _then) = _$EmailVerificationRequestResponseCopyWithImpl;
@useResult
$Res call({
 String status, String detail, String email, bool emailSent
});




}
/// @nodoc
class _$EmailVerificationRequestResponseCopyWithImpl<$Res>
    implements $EmailVerificationRequestResponseCopyWith<$Res> {
  _$EmailVerificationRequestResponseCopyWithImpl(this._self, this._then);

  final EmailVerificationRequestResponse _self;
  final $Res Function(EmailVerificationRequestResponse) _then;

/// Create a copy of EmailVerificationRequestResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? detail = null,Object? email = null,Object? emailSent = null,}) {
  return _then(EmailVerificationRequestResponse(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailSent: null == emailSent ? _self.emailSent : emailSent // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [EmailVerificationRequestResponse].
extension EmailVerificationRequestResponsePatterns on EmailVerificationRequestResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EmailVerificationRequestResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EmailVerificationRequestResponse value)  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EmailVerificationRequestResponse value)?  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String status,  String detail,  String email,  bool emailSent)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse() when $default != null:
return $default(_that.status,_that.detail,_that.email,_that.emailSent);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String status,  String detail,  String email,  bool emailSent)  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse():
return $default(_that.status,_that.detail,_that.email,_that.emailSent);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String status,  String detail,  String email,  bool emailSent)?  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationRequestResponse() when $default != null:
return $default(_that.status,_that.detail,_that.email,_that.emailSent);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EmailVerificationRequestResponse implements EmailVerificationRequestResponse {
  const _EmailVerificationRequestResponse({this.status = '', this.detail = '', this.email = '', this.emailSent = false});
  factory _EmailVerificationRequestResponse.fromJson(Map<String, dynamic> json) => _$EmailVerificationRequestResponseFromJson(json);

@override@JsonKey() final  String status;
@override@JsonKey() final  String detail;
@override@JsonKey() final  String email;
@override@JsonKey() final  bool emailSent;

/// Create a copy of EmailVerificationRequestResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EmailVerificationRequestResponseCopyWith<_EmailVerificationRequestResponse> get copyWith => __$EmailVerificationRequestResponseCopyWithImpl<_EmailVerificationRequestResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EmailVerificationRequestResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EmailVerificationRequestResponse&&(identical(other.status, status) || other.status == status)&&(identical(other.detail, detail) || other.detail == detail)&&(identical(other.email, email) || other.email == email)&&(identical(other.emailSent, emailSent) || other.emailSent == emailSent));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,status,detail,email,emailSent);
}

@override
String toString() {
    return 'EmailVerificationRequestResponse(status: $status, detail: $detail, email: $email, emailSent: $emailSent)';
}


}

/// @nodoc
abstract mixin class _$EmailVerificationRequestResponseCopyWith<$Res> implements $EmailVerificationRequestResponseCopyWith<$Res> {
  factory _$EmailVerificationRequestResponseCopyWith(_EmailVerificationRequestResponse value, $Res Function(_EmailVerificationRequestResponse) _then) = __$EmailVerificationRequestResponseCopyWithImpl;
@override @useResult
$Res call({
 String status, String detail, String email, bool emailSent
});




}
/// @nodoc
class __$EmailVerificationRequestResponseCopyWithImpl<$Res>
    implements _$EmailVerificationRequestResponseCopyWith<$Res> {
  __$EmailVerificationRequestResponseCopyWithImpl(this._self, this._then);

  final _EmailVerificationRequestResponse _self;
  final $Res Function(_EmailVerificationRequestResponse) _then;

/// Create a copy of EmailVerificationRequestResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? detail = null,Object? email = null,Object? emailSent = null,}) {
  return _then(_EmailVerificationRequestResponse(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,detail: null == detail ? _self.detail : detail // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailSent: null == emailSent ? _self.emailSent : emailSent // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
