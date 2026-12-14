// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'email_verification_status_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EmailVerificationStatusResponse {

 String get email; bool get emailVerified; bool get verificationRequired; bool get applePrivateRelay;
/// Create a copy of EmailVerificationStatusResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmailVerificationStatusResponseCopyWith<EmailVerificationStatusResponse> get copyWith => _$EmailVerificationStatusResponseCopyWithImpl<EmailVerificationStatusResponse>(this as EmailVerificationStatusResponse, _$identity);

  /// Serializes this EmailVerificationStatusResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EmailVerificationStatusResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmailVerificationStatusResponse&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.emailVerified, _this.emailVerified) || other.emailVerified == _this.emailVerified)&&(identical(other.verificationRequired, _this.verificationRequired) || other.verificationRequired == _this.verificationRequired)&&(identical(other.applePrivateRelay, _this.applePrivateRelay) || other.applePrivateRelay == _this.applePrivateRelay));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmailVerificationStatusResponse;
  return Object.hash(runtimeType,_this.email,_this.emailVerified,_this.verificationRequired,_this.applePrivateRelay);
}

@override
String toString() {
  final _this = this as EmailVerificationStatusResponse;
  return 'EmailVerificationStatusResponse(email: ${_this.email}, emailVerified: ${_this.emailVerified}, verificationRequired: ${_this.verificationRequired}, applePrivateRelay: ${_this.applePrivateRelay})';
}


}

/// @nodoc
abstract mixin class $EmailVerificationStatusResponseCopyWith<$Res>  {
  factory $EmailVerificationStatusResponseCopyWith(EmailVerificationStatusResponse value, $Res Function(EmailVerificationStatusResponse) _then) = _$EmailVerificationStatusResponseCopyWithImpl;
@useResult
$Res call({
 String email, bool emailVerified, bool verificationRequired, bool applePrivateRelay
});




}
/// @nodoc
class _$EmailVerificationStatusResponseCopyWithImpl<$Res>
    implements $EmailVerificationStatusResponseCopyWith<$Res> {
  _$EmailVerificationStatusResponseCopyWithImpl(this._self, this._then);

  final EmailVerificationStatusResponse _self;
  final $Res Function(EmailVerificationStatusResponse) _then;

/// Create a copy of EmailVerificationStatusResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? email = null,Object? emailVerified = null,Object? verificationRequired = null,Object? applePrivateRelay = null,}) {
  return _then(EmailVerificationStatusResponse(
email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,verificationRequired: null == verificationRequired ? _self.verificationRequired : verificationRequired // ignore: cast_nullable_to_non_nullable
as bool,applePrivateRelay: null == applePrivateRelay ? _self.applePrivateRelay : applePrivateRelay // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [EmailVerificationStatusResponse].
extension EmailVerificationStatusResponsePatterns on EmailVerificationStatusResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EmailVerificationStatusResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EmailVerificationStatusResponse value)  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EmailVerificationStatusResponse value)?  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String email,  bool emailVerified,  bool verificationRequired,  bool applePrivateRelay)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse() when $default != null:
return $default(_that.email,_that.emailVerified,_that.verificationRequired,_that.applePrivateRelay);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String email,  bool emailVerified,  bool verificationRequired,  bool applePrivateRelay)  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse():
return $default(_that.email,_that.emailVerified,_that.verificationRequired,_that.applePrivateRelay);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String email,  bool emailVerified,  bool verificationRequired,  bool applePrivateRelay)?  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationStatusResponse() when $default != null:
return $default(_that.email,_that.emailVerified,_that.verificationRequired,_that.applePrivateRelay);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EmailVerificationStatusResponse implements EmailVerificationStatusResponse {
  const _EmailVerificationStatusResponse({this.email = '', this.emailVerified = false, this.verificationRequired = false, this.applePrivateRelay = false});
  factory _EmailVerificationStatusResponse.fromJson(Map<String, dynamic> json) => _$EmailVerificationStatusResponseFromJson(json);

@override@JsonKey() final  String email;
@override@JsonKey() final  bool emailVerified;
@override@JsonKey() final  bool verificationRequired;
@override@JsonKey() final  bool applePrivateRelay;

/// Create a copy of EmailVerificationStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EmailVerificationStatusResponseCopyWith<_EmailVerificationStatusResponse> get copyWith => __$EmailVerificationStatusResponseCopyWithImpl<_EmailVerificationStatusResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EmailVerificationStatusResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EmailVerificationStatusResponse&&(identical(other.email, email) || other.email == email)&&(identical(other.emailVerified, emailVerified) || other.emailVerified == emailVerified)&&(identical(other.verificationRequired, verificationRequired) || other.verificationRequired == verificationRequired)&&(identical(other.applePrivateRelay, applePrivateRelay) || other.applePrivateRelay == applePrivateRelay));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,email,emailVerified,verificationRequired,applePrivateRelay);
}

@override
String toString() {
    return 'EmailVerificationStatusResponse(email: $email, emailVerified: $emailVerified, verificationRequired: $verificationRequired, applePrivateRelay: $applePrivateRelay)';
}


}

/// @nodoc
abstract mixin class _$EmailVerificationStatusResponseCopyWith<$Res> implements $EmailVerificationStatusResponseCopyWith<$Res> {
  factory _$EmailVerificationStatusResponseCopyWith(_EmailVerificationStatusResponse value, $Res Function(_EmailVerificationStatusResponse) _then) = __$EmailVerificationStatusResponseCopyWithImpl;
@override @useResult
$Res call({
 String email, bool emailVerified, bool verificationRequired, bool applePrivateRelay
});




}
/// @nodoc
class __$EmailVerificationStatusResponseCopyWithImpl<$Res>
    implements _$EmailVerificationStatusResponseCopyWith<$Res> {
  __$EmailVerificationStatusResponseCopyWithImpl(this._self, this._then);

  final _EmailVerificationStatusResponse _self;
  final $Res Function(_EmailVerificationStatusResponse) _then;

/// Create a copy of EmailVerificationStatusResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? email = null,Object? emailVerified = null,Object? verificationRequired = null,Object? applePrivateRelay = null,}) {
  return _then(_EmailVerificationStatusResponse(
email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,verificationRequired: null == verificationRequired ? _self.verificationRequired : verificationRequired // ignore: cast_nullable_to_non_nullable
as bool,applePrivateRelay: null == applePrivateRelay ? _self.applePrivateRelay : applePrivateRelay // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
