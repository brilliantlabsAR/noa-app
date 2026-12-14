// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'device_history.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$DeviceHistory {

 String get id; String get name; String get macAddress; DateTime get lastConnected; String get type; String? get firmwareVersion; String? get nickname;
/// Create a copy of DeviceHistory
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DeviceHistoryCopyWith<DeviceHistory> get copyWith => _$DeviceHistoryCopyWithImpl<DeviceHistory>(this as DeviceHistory, _$identity);

  /// Serializes this DeviceHistory to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as DeviceHistory;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DeviceHistory&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.macAddress, _this.macAddress) || other.macAddress == _this.macAddress)&&(identical(other.lastConnected, _this.lastConnected) || other.lastConnected == _this.lastConnected)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.firmwareVersion, _this.firmwareVersion) || other.firmwareVersion == _this.firmwareVersion)&&(identical(other.nickname, _this.nickname) || other.nickname == _this.nickname));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as DeviceHistory;
  return Object.hash(runtimeType,_this.id,_this.name,_this.macAddress,_this.lastConnected,_this.type,_this.firmwareVersion,_this.nickname);
}

@override
String toString() {
  final _this = this as DeviceHistory;
  return 'DeviceHistory(id: ${_this.id}, name: ${_this.name}, macAddress: ${_this.macAddress}, lastConnected: ${_this.lastConnected}, type: ${_this.type}, firmwareVersion: ${_this.firmwareVersion}, nickname: ${_this.nickname})';
}


}

/// @nodoc
abstract mixin class $DeviceHistoryCopyWith<$Res>  {
  factory $DeviceHistoryCopyWith(DeviceHistory value, $Res Function(DeviceHistory) _then) = _$DeviceHistoryCopyWithImpl;
@useResult
$Res call({
 String id, String name, String macAddress, DateTime lastConnected, String type, String? firmwareVersion, String? nickname
});




}
/// @nodoc
class _$DeviceHistoryCopyWithImpl<$Res>
    implements $DeviceHistoryCopyWith<$Res> {
  _$DeviceHistoryCopyWithImpl(this._self, this._then);

  final DeviceHistory _self;
  final $Res Function(DeviceHistory) _then;

/// Create a copy of DeviceHistory
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? macAddress = null,Object? lastConnected = null,Object? type = null,Object? firmwareVersion = freezed,Object? nickname = freezed,}) {
  return _then(DeviceHistory(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,macAddress: null == macAddress ? _self.macAddress : macAddress // ignore: cast_nullable_to_non_nullable
as String,lastConnected: null == lastConnected ? _self.lastConnected : lastConnected // ignore: cast_nullable_to_non_nullable
as DateTime,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,firmwareVersion: freezed == firmwareVersion ? _self.firmwareVersion : firmwareVersion // ignore: cast_nullable_to_non_nullable
as String?,nickname: freezed == nickname ? _self.nickname : nickname // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [DeviceHistory].
extension DeviceHistoryPatterns on DeviceHistory {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DeviceHistory value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DeviceHistory() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DeviceHistory value)  $default,){
final _that = this;
switch (_that) {
case _DeviceHistory():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DeviceHistory value)?  $default,){
final _that = this;
switch (_that) {
case _DeviceHistory() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String macAddress,  DateTime lastConnected,  String type,  String? firmwareVersion,  String? nickname)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DeviceHistory() when $default != null:
return $default(_that.id,_that.name,_that.macAddress,_that.lastConnected,_that.type,_that.firmwareVersion,_that.nickname);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String macAddress,  DateTime lastConnected,  String type,  String? firmwareVersion,  String? nickname)  $default,) {final _that = this;
switch (_that) {
case _DeviceHistory():
return $default(_that.id,_that.name,_that.macAddress,_that.lastConnected,_that.type,_that.firmwareVersion,_that.nickname);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String macAddress,  DateTime lastConnected,  String type,  String? firmwareVersion,  String? nickname)?  $default,) {final _that = this;
switch (_that) {
case _DeviceHistory() when $default != null:
return $default(_that.id,_that.name,_that.macAddress,_that.lastConnected,_that.type,_that.firmwareVersion,_that.nickname);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _DeviceHistory implements DeviceHistory {
  const _DeviceHistory({required this.id, required this.name, required this.macAddress, required this.lastConnected, this.type = 'frame', this.firmwareVersion = null, this.nickname = null});
  factory _DeviceHistory.fromJson(Map<String, dynamic> json) => _$DeviceHistoryFromJson(json);

@override final  String id;
@override final  String name;
@override final  String macAddress;
@override final  DateTime lastConnected;
@override@JsonKey() final  String type;
@override@JsonKey() final  String? firmwareVersion;
@override@JsonKey() final  String? nickname;

/// Create a copy of DeviceHistory
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DeviceHistoryCopyWith<_DeviceHistory> get copyWith => __$DeviceHistoryCopyWithImpl<_DeviceHistory>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$DeviceHistoryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DeviceHistory&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.macAddress, macAddress) || other.macAddress == macAddress)&&(identical(other.lastConnected, lastConnected) || other.lastConnected == lastConnected)&&(identical(other.type, type) || other.type == type)&&(identical(other.firmwareVersion, firmwareVersion) || other.firmwareVersion == firmwareVersion)&&(identical(other.nickname, nickname) || other.nickname == nickname));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,macAddress,lastConnected,type,firmwareVersion,nickname);
}

@override
String toString() {
    return 'DeviceHistory(id: $id, name: $name, macAddress: $macAddress, lastConnected: $lastConnected, type: $type, firmwareVersion: $firmwareVersion, nickname: $nickname)';
}


}

/// @nodoc
abstract mixin class _$DeviceHistoryCopyWith<$Res> implements $DeviceHistoryCopyWith<$Res> {
  factory _$DeviceHistoryCopyWith(_DeviceHistory value, $Res Function(_DeviceHistory) _then) = __$DeviceHistoryCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String macAddress, DateTime lastConnected, String type, String? firmwareVersion, String? nickname
});




}
/// @nodoc
class __$DeviceHistoryCopyWithImpl<$Res>
    implements _$DeviceHistoryCopyWith<$Res> {
  __$DeviceHistoryCopyWithImpl(this._self, this._then);

  final _DeviceHistory _self;
  final $Res Function(_DeviceHistory) _then;

/// Create a copy of DeviceHistory
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? macAddress = null,Object? lastConnected = null,Object? type = null,Object? firmwareVersion = freezed,Object? nickname = freezed,}) {
  return _then(_DeviceHistory(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,macAddress: null == macAddress ? _self.macAddress : macAddress // ignore: cast_nullable_to_non_nullable
as String,lastConnected: null == lastConnected ? _self.lastConnected : lastConnected // ignore: cast_nullable_to_non_nullable
as DateTime,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,firmwareVersion: freezed == firmwareVersion ? _self.firmwareVersion : firmwareVersion // ignore: cast_nullable_to_non_nullable
as String?,nickname: freezed == nickname ? _self.nickname : nickname // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
