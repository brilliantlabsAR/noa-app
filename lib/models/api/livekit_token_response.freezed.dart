// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'livekit_token_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LiveKitTokenResponse {

 bool get ok; String get participantToken; String get roomName; String get participantName; String get agentName; String get serverUrl; String? get error;
/// Create a copy of LiveKitTokenResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LiveKitTokenResponseCopyWith<LiveKitTokenResponse> get copyWith => _$LiveKitTokenResponseCopyWithImpl<LiveKitTokenResponse>(this as LiveKitTokenResponse, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as LiveKitTokenResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LiveKitTokenResponse&&(identical(other.ok, _this.ok) || other.ok == _this.ok)&&(identical(other.participantToken, _this.participantToken) || other.participantToken == _this.participantToken)&&(identical(other.roomName, _this.roomName) || other.roomName == _this.roomName)&&(identical(other.participantName, _this.participantName) || other.participantName == _this.participantName)&&(identical(other.agentName, _this.agentName) || other.agentName == _this.agentName)&&(identical(other.serverUrl, _this.serverUrl) || other.serverUrl == _this.serverUrl)&&(identical(other.error, _this.error) || other.error == _this.error));
}


@override
int get hashCode {
  final _this = this as LiveKitTokenResponse;
  return Object.hash(runtimeType,_this.ok,_this.participantToken,_this.roomName,_this.participantName,_this.agentName,_this.serverUrl,_this.error);
}

@override
String toString() {
  final _this = this as LiveKitTokenResponse;
  return 'LiveKitTokenResponse(ok: ${_this.ok}, participantToken: ${_this.participantToken}, roomName: ${_this.roomName}, participantName: ${_this.participantName}, agentName: ${_this.agentName}, serverUrl: ${_this.serverUrl}, error: ${_this.error})';
}


}

/// @nodoc
abstract mixin class $LiveKitTokenResponseCopyWith<$Res>  {
  factory $LiveKitTokenResponseCopyWith(LiveKitTokenResponse value, $Res Function(LiveKitTokenResponse) _then) = _$LiveKitTokenResponseCopyWithImpl;
@useResult
$Res call({
 bool ok, String participantToken, String roomName, String participantName, String agentName, String serverUrl, String? error
});




}
/// @nodoc
class _$LiveKitTokenResponseCopyWithImpl<$Res>
    implements $LiveKitTokenResponseCopyWith<$Res> {
  _$LiveKitTokenResponseCopyWithImpl(this._self, this._then);

  final LiveKitTokenResponse _self;
  final $Res Function(LiveKitTokenResponse) _then;

/// Create a copy of LiveKitTokenResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? ok = null,Object? participantToken = null,Object? roomName = null,Object? participantName = null,Object? agentName = null,Object? serverUrl = null,Object? error = freezed,}) {
  return _then(LiveKitTokenResponse(
ok: null == ok ? _self.ok : ok // ignore: cast_nullable_to_non_nullable
as bool,participantToken: null == participantToken ? _self.participantToken : participantToken // ignore: cast_nullable_to_non_nullable
as String,roomName: null == roomName ? _self.roomName : roomName // ignore: cast_nullable_to_non_nullable
as String,participantName: null == participantName ? _self.participantName : participantName // ignore: cast_nullable_to_non_nullable
as String,agentName: null == agentName ? _self.agentName : agentName // ignore: cast_nullable_to_non_nullable
as String,serverUrl: null == serverUrl ? _self.serverUrl : serverUrl // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [LiveKitTokenResponse].
extension LiveKitTokenResponsePatterns on LiveKitTokenResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LiveKitTokenResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LiveKitTokenResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LiveKitTokenResponse value)  $default,){
final _that = this;
switch (_that) {
case _LiveKitTokenResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LiveKitTokenResponse value)?  $default,){
final _that = this;
switch (_that) {
case _LiveKitTokenResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool ok,  String participantToken,  String roomName,  String participantName,  String agentName,  String serverUrl,  String? error)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LiveKitTokenResponse() when $default != null:
return $default(_that.ok,_that.participantToken,_that.roomName,_that.participantName,_that.agentName,_that.serverUrl,_that.error);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool ok,  String participantToken,  String roomName,  String participantName,  String agentName,  String serverUrl,  String? error)  $default,) {final _that = this;
switch (_that) {
case _LiveKitTokenResponse():
return $default(_that.ok,_that.participantToken,_that.roomName,_that.participantName,_that.agentName,_that.serverUrl,_that.error);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool ok,  String participantToken,  String roomName,  String participantName,  String agentName,  String serverUrl,  String? error)?  $default,) {final _that = this;
switch (_that) {
case _LiveKitTokenResponse() when $default != null:
return $default(_that.ok,_that.participantToken,_that.roomName,_that.participantName,_that.agentName,_that.serverUrl,_that.error);case _:
  return null;

}
}

}

/// @nodoc


class _LiveKitTokenResponse extends LiveKitTokenResponse {
  const _LiveKitTokenResponse({this.ok = false, this.participantToken = '', this.roomName = '', this.participantName = '', this.agentName = '', this.serverUrl = '', this.error}): super._();
  

@override@JsonKey() final  bool ok;
@override@JsonKey() final  String participantToken;
@override@JsonKey() final  String roomName;
@override@JsonKey() final  String participantName;
@override@JsonKey() final  String agentName;
@override@JsonKey() final  String serverUrl;
@override final  String? error;

/// Create a copy of LiveKitTokenResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LiveKitTokenResponseCopyWith<_LiveKitTokenResponse> get copyWith => __$LiveKitTokenResponseCopyWithImpl<_LiveKitTokenResponse>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LiveKitTokenResponse&&(identical(other.ok, ok) || other.ok == ok)&&(identical(other.participantToken, participantToken) || other.participantToken == participantToken)&&(identical(other.roomName, roomName) || other.roomName == roomName)&&(identical(other.participantName, participantName) || other.participantName == participantName)&&(identical(other.agentName, agentName) || other.agentName == agentName)&&(identical(other.serverUrl, serverUrl) || other.serverUrl == serverUrl)&&(identical(other.error, error) || other.error == error));
}


@override
int get hashCode {
    return Object.hash(runtimeType,ok,participantToken,roomName,participantName,agentName,serverUrl,error);
}

@override
String toString() {
    return 'LiveKitTokenResponse(ok: $ok, participantToken: $participantToken, roomName: $roomName, participantName: $participantName, agentName: $agentName, serverUrl: $serverUrl, error: $error)';
}


}

/// @nodoc
abstract mixin class _$LiveKitTokenResponseCopyWith<$Res> implements $LiveKitTokenResponseCopyWith<$Res> {
  factory _$LiveKitTokenResponseCopyWith(_LiveKitTokenResponse value, $Res Function(_LiveKitTokenResponse) _then) = __$LiveKitTokenResponseCopyWithImpl;
@override @useResult
$Res call({
 bool ok, String participantToken, String roomName, String participantName, String agentName, String serverUrl, String? error
});




}
/// @nodoc
class __$LiveKitTokenResponseCopyWithImpl<$Res>
    implements _$LiveKitTokenResponseCopyWith<$Res> {
  __$LiveKitTokenResponseCopyWithImpl(this._self, this._then);

  final _LiveKitTokenResponse _self;
  final $Res Function(_LiveKitTokenResponse) _then;

/// Create a copy of LiveKitTokenResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? ok = null,Object? participantToken = null,Object? roomName = null,Object? participantName = null,Object? agentName = null,Object? serverUrl = null,Object? error = freezed,}) {
  return _then(_LiveKitTokenResponse(
ok: null == ok ? _self.ok : ok // ignore: cast_nullable_to_non_nullable
as bool,participantToken: null == participantToken ? _self.participantToken : participantToken // ignore: cast_nullable_to_non_nullable
as String,roomName: null == roomName ? _self.roomName : roomName // ignore: cast_nullable_to_non_nullable
as String,participantName: null == participantName ? _self.participantName : participantName // ignore: cast_nullable_to_non_nullable
as String,agentName: null == agentName ? _self.agentName : agentName // ignore: cast_nullable_to_non_nullable
as String,serverUrl: null == serverUrl ? _self.serverUrl : serverUrl // ignore: cast_nullable_to_non_nullable
as String,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
