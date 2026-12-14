// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'email_verification_verify_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EmailVerificationSubscriptionRefresh {

 String get status; int get matched; int get processed;
/// Create a copy of EmailVerificationSubscriptionRefresh
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmailVerificationSubscriptionRefreshCopyWith<EmailVerificationSubscriptionRefresh> get copyWith => _$EmailVerificationSubscriptionRefreshCopyWithImpl<EmailVerificationSubscriptionRefresh>(this as EmailVerificationSubscriptionRefresh, _$identity);

  /// Serializes this EmailVerificationSubscriptionRefresh to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EmailVerificationSubscriptionRefresh;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmailVerificationSubscriptionRefresh&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.matched, _this.matched) || other.matched == _this.matched)&&(identical(other.processed, _this.processed) || other.processed == _this.processed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmailVerificationSubscriptionRefresh;
  return Object.hash(runtimeType,_this.status,_this.matched,_this.processed);
}

@override
String toString() {
  final _this = this as EmailVerificationSubscriptionRefresh;
  return 'EmailVerificationSubscriptionRefresh(status: ${_this.status}, matched: ${_this.matched}, processed: ${_this.processed})';
}


}

/// @nodoc
abstract mixin class $EmailVerificationSubscriptionRefreshCopyWith<$Res>  {
  factory $EmailVerificationSubscriptionRefreshCopyWith(EmailVerificationSubscriptionRefresh value, $Res Function(EmailVerificationSubscriptionRefresh) _then) = _$EmailVerificationSubscriptionRefreshCopyWithImpl;
@useResult
$Res call({
 String status, int matched, int processed
});




}
/// @nodoc
class _$EmailVerificationSubscriptionRefreshCopyWithImpl<$Res>
    implements $EmailVerificationSubscriptionRefreshCopyWith<$Res> {
  _$EmailVerificationSubscriptionRefreshCopyWithImpl(this._self, this._then);

  final EmailVerificationSubscriptionRefresh _self;
  final $Res Function(EmailVerificationSubscriptionRefresh) _then;

/// Create a copy of EmailVerificationSubscriptionRefresh
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? matched = null,Object? processed = null,}) {
  return _then(EmailVerificationSubscriptionRefresh(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,matched: null == matched ? _self.matched : matched // ignore: cast_nullable_to_non_nullable
as int,processed: null == processed ? _self.processed : processed // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [EmailVerificationSubscriptionRefresh].
extension EmailVerificationSubscriptionRefreshPatterns on EmailVerificationSubscriptionRefresh {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EmailVerificationSubscriptionRefresh value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EmailVerificationSubscriptionRefresh value)  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EmailVerificationSubscriptionRefresh value)?  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String status,  int matched,  int processed)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh() when $default != null:
return $default(_that.status,_that.matched,_that.processed);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String status,  int matched,  int processed)  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh():
return $default(_that.status,_that.matched,_that.processed);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String status,  int matched,  int processed)?  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationSubscriptionRefresh() when $default != null:
return $default(_that.status,_that.matched,_that.processed);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EmailVerificationSubscriptionRefresh implements EmailVerificationSubscriptionRefresh {
  const _EmailVerificationSubscriptionRefresh({this.status = '', this.matched = 0, this.processed = 0});
  factory _EmailVerificationSubscriptionRefresh.fromJson(Map<String, dynamic> json) => _$EmailVerificationSubscriptionRefreshFromJson(json);

@override@JsonKey() final  String status;
@override@JsonKey() final  int matched;
@override@JsonKey() final  int processed;

/// Create a copy of EmailVerificationSubscriptionRefresh
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EmailVerificationSubscriptionRefreshCopyWith<_EmailVerificationSubscriptionRefresh> get copyWith => __$EmailVerificationSubscriptionRefreshCopyWithImpl<_EmailVerificationSubscriptionRefresh>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EmailVerificationSubscriptionRefreshToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EmailVerificationSubscriptionRefresh&&(identical(other.status, status) || other.status == status)&&(identical(other.matched, matched) || other.matched == matched)&&(identical(other.processed, processed) || other.processed == processed));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,status,matched,processed);
}

@override
String toString() {
    return 'EmailVerificationSubscriptionRefresh(status: $status, matched: $matched, processed: $processed)';
}


}

/// @nodoc
abstract mixin class _$EmailVerificationSubscriptionRefreshCopyWith<$Res> implements $EmailVerificationSubscriptionRefreshCopyWith<$Res> {
  factory _$EmailVerificationSubscriptionRefreshCopyWith(_EmailVerificationSubscriptionRefresh value, $Res Function(_EmailVerificationSubscriptionRefresh) _then) = __$EmailVerificationSubscriptionRefreshCopyWithImpl;
@override @useResult
$Res call({
 String status, int matched, int processed
});




}
/// @nodoc
class __$EmailVerificationSubscriptionRefreshCopyWithImpl<$Res>
    implements _$EmailVerificationSubscriptionRefreshCopyWith<$Res> {
  __$EmailVerificationSubscriptionRefreshCopyWithImpl(this._self, this._then);

  final _EmailVerificationSubscriptionRefresh _self;
  final $Res Function(_EmailVerificationSubscriptionRefresh) _then;

/// Create a copy of EmailVerificationSubscriptionRefresh
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? matched = null,Object? processed = null,}) {
  return _then(_EmailVerificationSubscriptionRefresh(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,matched: null == matched ? _self.matched : matched // ignore: cast_nullable_to_non_nullable
as int,processed: null == processed ? _self.processed : processed // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$EmailVerificationVerifyResponse {

 String get email; bool get emailVerified; String get plan; String? get planExpiry; int get claimedLocalSubscriptions; EmailVerificationSubscriptionRefresh? get subscriptionRefresh;
/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EmailVerificationVerifyResponseCopyWith<EmailVerificationVerifyResponse> get copyWith => _$EmailVerificationVerifyResponseCopyWithImpl<EmailVerificationVerifyResponse>(this as EmailVerificationVerifyResponse, _$identity);

  /// Serializes this EmailVerificationVerifyResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EmailVerificationVerifyResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EmailVerificationVerifyResponse&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.emailVerified, _this.emailVerified) || other.emailVerified == _this.emailVerified)&&(identical(other.plan, _this.plan) || other.plan == _this.plan)&&(identical(other.planExpiry, _this.planExpiry) || other.planExpiry == _this.planExpiry)&&(identical(other.claimedLocalSubscriptions, _this.claimedLocalSubscriptions) || other.claimedLocalSubscriptions == _this.claimedLocalSubscriptions)&&(identical(other.subscriptionRefresh, _this.subscriptionRefresh) || other.subscriptionRefresh == _this.subscriptionRefresh));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EmailVerificationVerifyResponse;
  return Object.hash(runtimeType,_this.email,_this.emailVerified,_this.plan,_this.planExpiry,_this.claimedLocalSubscriptions,_this.subscriptionRefresh);
}

@override
String toString() {
  final _this = this as EmailVerificationVerifyResponse;
  return 'EmailVerificationVerifyResponse(email: ${_this.email}, emailVerified: ${_this.emailVerified}, plan: ${_this.plan}, planExpiry: ${_this.planExpiry}, claimedLocalSubscriptions: ${_this.claimedLocalSubscriptions}, subscriptionRefresh: ${_this.subscriptionRefresh})';
}


}

/// @nodoc
abstract mixin class $EmailVerificationVerifyResponseCopyWith<$Res>  {
  factory $EmailVerificationVerifyResponseCopyWith(EmailVerificationVerifyResponse value, $Res Function(EmailVerificationVerifyResponse) _then) = _$EmailVerificationVerifyResponseCopyWithImpl;
@useResult
$Res call({
 String email, bool emailVerified, String plan, String? planExpiry, int claimedLocalSubscriptions, EmailVerificationSubscriptionRefresh? subscriptionRefresh
});


$EmailVerificationSubscriptionRefreshCopyWith<$Res>? get subscriptionRefresh;

}
/// @nodoc
class _$EmailVerificationVerifyResponseCopyWithImpl<$Res>
    implements $EmailVerificationVerifyResponseCopyWith<$Res> {
  _$EmailVerificationVerifyResponseCopyWithImpl(this._self, this._then);

  final EmailVerificationVerifyResponse _self;
  final $Res Function(EmailVerificationVerifyResponse) _then;

/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? email = null,Object? emailVerified = null,Object? plan = null,Object? planExpiry = freezed,Object? claimedLocalSubscriptions = null,Object? subscriptionRefresh = freezed,}) {
  return _then(EmailVerificationVerifyResponse(
email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,planExpiry: freezed == planExpiry ? _self.planExpiry : planExpiry // ignore: cast_nullable_to_non_nullable
as String?,claimedLocalSubscriptions: null == claimedLocalSubscriptions ? _self.claimedLocalSubscriptions : claimedLocalSubscriptions // ignore: cast_nullable_to_non_nullable
as int,subscriptionRefresh: freezed == subscriptionRefresh ? _self.subscriptionRefresh : subscriptionRefresh // ignore: cast_nullable_to_non_nullable
as EmailVerificationSubscriptionRefresh?,
  ));
}
/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EmailVerificationSubscriptionRefreshCopyWith<$Res>? get subscriptionRefresh {
    if (_self.subscriptionRefresh == null) {
    return null;
  }

  return $EmailVerificationSubscriptionRefreshCopyWith<$Res>(_self.subscriptionRefresh!, (value) {
    return _then(_self.copyWith(subscriptionRefresh: value));
  });
}
}


/// Adds pattern-matching-related methods to [EmailVerificationVerifyResponse].
extension EmailVerificationVerifyResponsePatterns on EmailVerificationVerifyResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EmailVerificationVerifyResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EmailVerificationVerifyResponse value)  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EmailVerificationVerifyResponse value)?  $default,){
final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String email,  bool emailVerified,  String plan,  String? planExpiry,  int claimedLocalSubscriptions,  EmailVerificationSubscriptionRefresh? subscriptionRefresh)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse() when $default != null:
return $default(_that.email,_that.emailVerified,_that.plan,_that.planExpiry,_that.claimedLocalSubscriptions,_that.subscriptionRefresh);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String email,  bool emailVerified,  String plan,  String? planExpiry,  int claimedLocalSubscriptions,  EmailVerificationSubscriptionRefresh? subscriptionRefresh)  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse():
return $default(_that.email,_that.emailVerified,_that.plan,_that.planExpiry,_that.claimedLocalSubscriptions,_that.subscriptionRefresh);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String email,  bool emailVerified,  String plan,  String? planExpiry,  int claimedLocalSubscriptions,  EmailVerificationSubscriptionRefresh? subscriptionRefresh)?  $default,) {final _that = this;
switch (_that) {
case _EmailVerificationVerifyResponse() when $default != null:
return $default(_that.email,_that.emailVerified,_that.plan,_that.planExpiry,_that.claimedLocalSubscriptions,_that.subscriptionRefresh);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EmailVerificationVerifyResponse implements EmailVerificationVerifyResponse {
  const _EmailVerificationVerifyResponse({this.email = '', this.emailVerified = true, this.plan = 'free', this.planExpiry, this.claimedLocalSubscriptions = 0, this.subscriptionRefresh});
  factory _EmailVerificationVerifyResponse.fromJson(Map<String, dynamic> json) => _$EmailVerificationVerifyResponseFromJson(json);

@override@JsonKey() final  String email;
@override@JsonKey() final  bool emailVerified;
@override@JsonKey() final  String plan;
@override final  String? planExpiry;
@override@JsonKey() final  int claimedLocalSubscriptions;
@override final  EmailVerificationSubscriptionRefresh? subscriptionRefresh;

/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EmailVerificationVerifyResponseCopyWith<_EmailVerificationVerifyResponse> get copyWith => __$EmailVerificationVerifyResponseCopyWithImpl<_EmailVerificationVerifyResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EmailVerificationVerifyResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EmailVerificationVerifyResponse&&(identical(other.email, email) || other.email == email)&&(identical(other.emailVerified, emailVerified) || other.emailVerified == emailVerified)&&(identical(other.plan, plan) || other.plan == plan)&&(identical(other.planExpiry, planExpiry) || other.planExpiry == planExpiry)&&(identical(other.claimedLocalSubscriptions, claimedLocalSubscriptions) || other.claimedLocalSubscriptions == claimedLocalSubscriptions)&&(identical(other.subscriptionRefresh, subscriptionRefresh) || other.subscriptionRefresh == subscriptionRefresh));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,email,emailVerified,plan,planExpiry,claimedLocalSubscriptions,subscriptionRefresh);
}

@override
String toString() {
    return 'EmailVerificationVerifyResponse(email: $email, emailVerified: $emailVerified, plan: $plan, planExpiry: $planExpiry, claimedLocalSubscriptions: $claimedLocalSubscriptions, subscriptionRefresh: $subscriptionRefresh)';
}


}

/// @nodoc
abstract mixin class _$EmailVerificationVerifyResponseCopyWith<$Res> implements $EmailVerificationVerifyResponseCopyWith<$Res> {
  factory _$EmailVerificationVerifyResponseCopyWith(_EmailVerificationVerifyResponse value, $Res Function(_EmailVerificationVerifyResponse) _then) = __$EmailVerificationVerifyResponseCopyWithImpl;
@override @useResult
$Res call({
 String email, bool emailVerified, String plan, String? planExpiry, int claimedLocalSubscriptions, EmailVerificationSubscriptionRefresh? subscriptionRefresh
});


@override $EmailVerificationSubscriptionRefreshCopyWith<$Res>? get subscriptionRefresh;

}
/// @nodoc
class __$EmailVerificationVerifyResponseCopyWithImpl<$Res>
    implements _$EmailVerificationVerifyResponseCopyWith<$Res> {
  __$EmailVerificationVerifyResponseCopyWithImpl(this._self, this._then);

  final _EmailVerificationVerifyResponse _self;
  final $Res Function(_EmailVerificationVerifyResponse) _then;

/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? email = null,Object? emailVerified = null,Object? plan = null,Object? planExpiry = freezed,Object? claimedLocalSubscriptions = null,Object? subscriptionRefresh = freezed,}) {
  return _then(_EmailVerificationVerifyResponse(
email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,planExpiry: freezed == planExpiry ? _self.planExpiry : planExpiry // ignore: cast_nullable_to_non_nullable
as String?,claimedLocalSubscriptions: null == claimedLocalSubscriptions ? _self.claimedLocalSubscriptions : claimedLocalSubscriptions // ignore: cast_nullable_to_non_nullable
as int,subscriptionRefresh: freezed == subscriptionRefresh ? _self.subscriptionRefresh : subscriptionRefresh // ignore: cast_nullable_to_non_nullable
as EmailVerificationSubscriptionRefresh?,
  ));
}

/// Create a copy of EmailVerificationVerifyResponse
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$EmailVerificationSubscriptionRefreshCopyWith<$Res>? get subscriptionRefresh {
    if (_self.subscriptionRefresh == null) {
    return null;
  }

  return $EmailVerificationSubscriptionRefreshCopyWith<$Res>(_self.subscriptionRefresh!, (value) {
    return _then(_self.copyWith(subscriptionRefresh: value));
  });
}
}

// dart format on
