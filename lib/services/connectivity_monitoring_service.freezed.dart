// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'connectivity_monitoring_service.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ConnectivityState {

 bool get isConnected; NetworkType get networkType; ConnectivityQuality get quality; List<ConnectivityResult> get connectivityResults; int get connectionLostCount; DateTime? get lastConnectedAt; DateTime? get lastDisconnectedAt; String? get lastError;
/// Create a copy of ConnectivityState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ConnectivityStateCopyWith<ConnectivityState> get copyWith => _$ConnectivityStateCopyWithImpl<ConnectivityState>(this as ConnectivityState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ConnectivityState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ConnectivityState&&(identical(other.isConnected, _this.isConnected) || other.isConnected == _this.isConnected)&&(identical(other.networkType, _this.networkType) || other.networkType == _this.networkType)&&(identical(other.quality, _this.quality) || other.quality == _this.quality)&&const DeepCollectionEquality().equals(other.connectivityResults, _this.connectivityResults)&&(identical(other.connectionLostCount, _this.connectionLostCount) || other.connectionLostCount == _this.connectionLostCount)&&(identical(other.lastConnectedAt, _this.lastConnectedAt) || other.lastConnectedAt == _this.lastConnectedAt)&&(identical(other.lastDisconnectedAt, _this.lastDisconnectedAt) || other.lastDisconnectedAt == _this.lastDisconnectedAt)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError));
}


@override
int get hashCode {
  final _this = this as ConnectivityState;
  return Object.hash(runtimeType,_this.isConnected,_this.networkType,_this.quality,const DeepCollectionEquality().hash(_this.connectivityResults),_this.connectionLostCount,_this.lastConnectedAt,_this.lastDisconnectedAt,_this.lastError);
}

@override
String toString() {
  final _this = this as ConnectivityState;
  return 'ConnectivityState(isConnected: ${_this.isConnected}, networkType: ${_this.networkType}, quality: ${_this.quality}, connectivityResults: ${_this.connectivityResults}, connectionLostCount: ${_this.connectionLostCount}, lastConnectedAt: ${_this.lastConnectedAt}, lastDisconnectedAt: ${_this.lastDisconnectedAt}, lastError: ${_this.lastError})';
}


}

/// @nodoc
abstract mixin class $ConnectivityStateCopyWith<$Res>  {
  factory $ConnectivityStateCopyWith(ConnectivityState value, $Res Function(ConnectivityState) _then) = _$ConnectivityStateCopyWithImpl;
@useResult
$Res call({
 bool isConnected, NetworkType networkType, ConnectivityQuality quality, List<ConnectivityResult> connectivityResults, int connectionLostCount, DateTime? lastConnectedAt, DateTime? lastDisconnectedAt, String? lastError
});




}
/// @nodoc
class _$ConnectivityStateCopyWithImpl<$Res>
    implements $ConnectivityStateCopyWith<$Res> {
  _$ConnectivityStateCopyWithImpl(this._self, this._then);

  final ConnectivityState _self;
  final $Res Function(ConnectivityState) _then;

/// Create a copy of ConnectivityState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isConnected = null,Object? networkType = null,Object? quality = null,Object? connectivityResults = null,Object? connectionLostCount = null,Object? lastConnectedAt = freezed,Object? lastDisconnectedAt = freezed,Object? lastError = freezed,}) {
  return _then(ConnectivityState(
isConnected: null == isConnected ? _self.isConnected : isConnected // ignore: cast_nullable_to_non_nullable
as bool,networkType: null == networkType ? _self.networkType : networkType // ignore: cast_nullable_to_non_nullable
as NetworkType,quality: null == quality ? _self.quality : quality // ignore: cast_nullable_to_non_nullable
as ConnectivityQuality,connectivityResults: null == connectivityResults ? _self.connectivityResults : connectivityResults // ignore: cast_nullable_to_non_nullable
as List<ConnectivityResult>,connectionLostCount: null == connectionLostCount ? _self.connectionLostCount : connectionLostCount // ignore: cast_nullable_to_non_nullable
as int,lastConnectedAt: freezed == lastConnectedAt ? _self.lastConnectedAt : lastConnectedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastDisconnectedAt: freezed == lastDisconnectedAt ? _self.lastDisconnectedAt : lastDisconnectedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ConnectivityState].
extension ConnectivityStatePatterns on ConnectivityState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ConnectivityState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ConnectivityState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ConnectivityState value)  $default,){
final _that = this;
switch (_that) {
case _ConnectivityState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ConnectivityState value)?  $default,){
final _that = this;
switch (_that) {
case _ConnectivityState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isConnected,  NetworkType networkType,  ConnectivityQuality quality,  List<ConnectivityResult> connectivityResults,  int connectionLostCount,  DateTime? lastConnectedAt,  DateTime? lastDisconnectedAt,  String? lastError)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ConnectivityState() when $default != null:
return $default(_that.isConnected,_that.networkType,_that.quality,_that.connectivityResults,_that.connectionLostCount,_that.lastConnectedAt,_that.lastDisconnectedAt,_that.lastError);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isConnected,  NetworkType networkType,  ConnectivityQuality quality,  List<ConnectivityResult> connectivityResults,  int connectionLostCount,  DateTime? lastConnectedAt,  DateTime? lastDisconnectedAt,  String? lastError)  $default,) {final _that = this;
switch (_that) {
case _ConnectivityState():
return $default(_that.isConnected,_that.networkType,_that.quality,_that.connectivityResults,_that.connectionLostCount,_that.lastConnectedAt,_that.lastDisconnectedAt,_that.lastError);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isConnected,  NetworkType networkType,  ConnectivityQuality quality,  List<ConnectivityResult> connectivityResults,  int connectionLostCount,  DateTime? lastConnectedAt,  DateTime? lastDisconnectedAt,  String? lastError)?  $default,) {final _that = this;
switch (_that) {
case _ConnectivityState() when $default != null:
return $default(_that.isConnected,_that.networkType,_that.quality,_that.connectivityResults,_that.connectionLostCount,_that.lastConnectedAt,_that.lastDisconnectedAt,_that.lastError);case _:
  return null;

}
}

}

/// @nodoc


class _ConnectivityState extends ConnectivityState {
  const _ConnectivityState({this.isConnected = false, this.networkType = NetworkType.none, this.quality = ConnectivityQuality.offline,  List<ConnectivityResult> connectivityResults = const [], this.connectionLostCount = 0, this.lastConnectedAt, this.lastDisconnectedAt, this.lastError}): _connectivityResults = connectivityResults,super._();
  

@override@JsonKey() final  bool isConnected;
@override@JsonKey() final  NetworkType networkType;
@override@JsonKey() final  ConnectivityQuality quality;
 final  List<ConnectivityResult> _connectivityResults;
@override@JsonKey() List<ConnectivityResult> get connectivityResults {
  if (_connectivityResults is EqualUnmodifiableListView) return _connectivityResults;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_connectivityResults);
}

@override@JsonKey() final  int connectionLostCount;
@override final  DateTime? lastConnectedAt;
@override final  DateTime? lastDisconnectedAt;
@override final  String? lastError;

/// Create a copy of ConnectivityState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ConnectivityStateCopyWith<_ConnectivityState> get copyWith => __$ConnectivityStateCopyWithImpl<_ConnectivityState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ConnectivityState&&(identical(other.isConnected, isConnected) || other.isConnected == isConnected)&&(identical(other.networkType, networkType) || other.networkType == networkType)&&(identical(other.quality, quality) || other.quality == quality)&&const DeepCollectionEquality().equals(other.connectivityResults, _connectivityResults)&&(identical(other.connectionLostCount, connectionLostCount) || other.connectionLostCount == connectionLostCount)&&(identical(other.lastConnectedAt, lastConnectedAt) || other.lastConnectedAt == lastConnectedAt)&&(identical(other.lastDisconnectedAt, lastDisconnectedAt) || other.lastDisconnectedAt == lastDisconnectedAt)&&(identical(other.lastError, lastError) || other.lastError == lastError));
}


@override
int get hashCode {
    return Object.hash(runtimeType,isConnected,networkType,quality,const DeepCollectionEquality().hash(_connectivityResults),connectionLostCount,lastConnectedAt,lastDisconnectedAt,lastError);
}

@override
String toString() {
    return 'ConnectivityState(isConnected: $isConnected, networkType: $networkType, quality: $quality, connectivityResults: $connectivityResults, connectionLostCount: $connectionLostCount, lastConnectedAt: $lastConnectedAt, lastDisconnectedAt: $lastDisconnectedAt, lastError: $lastError)';
}


}

/// @nodoc
abstract mixin class _$ConnectivityStateCopyWith<$Res> implements $ConnectivityStateCopyWith<$Res> {
  factory _$ConnectivityStateCopyWith(_ConnectivityState value, $Res Function(_ConnectivityState) _then) = __$ConnectivityStateCopyWithImpl;
@override @useResult
$Res call({
 bool isConnected, NetworkType networkType, ConnectivityQuality quality, List<ConnectivityResult> connectivityResults, int connectionLostCount, DateTime? lastConnectedAt, DateTime? lastDisconnectedAt, String? lastError
});




}
/// @nodoc
class __$ConnectivityStateCopyWithImpl<$Res>
    implements _$ConnectivityStateCopyWith<$Res> {
  __$ConnectivityStateCopyWithImpl(this._self, this._then);

  final _ConnectivityState _self;
  final $Res Function(_ConnectivityState) _then;

/// Create a copy of ConnectivityState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isConnected = null,Object? networkType = null,Object? quality = null,Object? connectivityResults = null,Object? connectionLostCount = null,Object? lastConnectedAt = freezed,Object? lastDisconnectedAt = freezed,Object? lastError = freezed,}) {
  return _then(_ConnectivityState(
isConnected: null == isConnected ? _self.isConnected : isConnected // ignore: cast_nullable_to_non_nullable
as bool,networkType: null == networkType ? _self.networkType : networkType // ignore: cast_nullable_to_non_nullable
as NetworkType,quality: null == quality ? _self.quality : quality // ignore: cast_nullable_to_non_nullable
as ConnectivityQuality,connectivityResults: null == connectivityResults ? _self._connectivityResults : connectivityResults // ignore: cast_nullable_to_non_nullable
as List<ConnectivityResult>,connectionLostCount: null == connectionLostCount ? _self.connectionLostCount : connectionLostCount // ignore: cast_nullable_to_non_nullable
as int,lastConnectedAt: freezed == lastConnectedAt ? _self.lastConnectedAt : lastConnectedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastDisconnectedAt: freezed == lastDisconnectedAt ? _self.lastDisconnectedAt : lastDisconnectedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
