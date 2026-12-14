// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'dfu_service.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$DfuState {

 bool get isDfuTransition; String? get originalDeviceId; String? get originalDeviceName; BrilliantDeviceType? get originalDeviceType; String? get originalFirmwareVersion; String? get dfuDeviceId; bool get scanningForDfu; double get firmwareUpdateProgress; String? get currentFirmwarePhase;
/// Create a copy of DfuState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DfuStateCopyWith<DfuState> get copyWith => _$DfuStateCopyWithImpl<DfuState>(this as DfuState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as DfuState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DfuState&&(identical(other.isDfuTransition, _this.isDfuTransition) || other.isDfuTransition == _this.isDfuTransition)&&(identical(other.originalDeviceId, _this.originalDeviceId) || other.originalDeviceId == _this.originalDeviceId)&&(identical(other.originalDeviceName, _this.originalDeviceName) || other.originalDeviceName == _this.originalDeviceName)&&(identical(other.originalDeviceType, _this.originalDeviceType) || other.originalDeviceType == _this.originalDeviceType)&&(identical(other.originalFirmwareVersion, _this.originalFirmwareVersion) || other.originalFirmwareVersion == _this.originalFirmwareVersion)&&(identical(other.dfuDeviceId, _this.dfuDeviceId) || other.dfuDeviceId == _this.dfuDeviceId)&&(identical(other.scanningForDfu, _this.scanningForDfu) || other.scanningForDfu == _this.scanningForDfu)&&(identical(other.firmwareUpdateProgress, _this.firmwareUpdateProgress) || other.firmwareUpdateProgress == _this.firmwareUpdateProgress)&&(identical(other.currentFirmwarePhase, _this.currentFirmwarePhase) || other.currentFirmwarePhase == _this.currentFirmwarePhase));
}


@override
int get hashCode {
  final _this = this as DfuState;
  return Object.hash(runtimeType,_this.isDfuTransition,_this.originalDeviceId,_this.originalDeviceName,_this.originalDeviceType,_this.originalFirmwareVersion,_this.dfuDeviceId,_this.scanningForDfu,_this.firmwareUpdateProgress,_this.currentFirmwarePhase);
}

@override
String toString() {
  final _this = this as DfuState;
  return 'DfuState(isDfuTransition: ${_this.isDfuTransition}, originalDeviceId: ${_this.originalDeviceId}, originalDeviceName: ${_this.originalDeviceName}, originalDeviceType: ${_this.originalDeviceType}, originalFirmwareVersion: ${_this.originalFirmwareVersion}, dfuDeviceId: ${_this.dfuDeviceId}, scanningForDfu: ${_this.scanningForDfu}, firmwareUpdateProgress: ${_this.firmwareUpdateProgress}, currentFirmwarePhase: ${_this.currentFirmwarePhase})';
}


}

/// @nodoc
abstract mixin class $DfuStateCopyWith<$Res>  {
  factory $DfuStateCopyWith(DfuState value, $Res Function(DfuState) _then) = _$DfuStateCopyWithImpl;
@useResult
$Res call({
 bool isDfuTransition, String? originalDeviceId, String? originalDeviceName, BrilliantDeviceType? originalDeviceType, String? originalFirmwareVersion, String? dfuDeviceId, bool scanningForDfu, double firmwareUpdateProgress, String? currentFirmwarePhase
});




}
/// @nodoc
class _$DfuStateCopyWithImpl<$Res>
    implements $DfuStateCopyWith<$Res> {
  _$DfuStateCopyWithImpl(this._self, this._then);

  final DfuState _self;
  final $Res Function(DfuState) _then;

/// Create a copy of DfuState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isDfuTransition = null,Object? originalDeviceId = freezed,Object? originalDeviceName = freezed,Object? originalDeviceType = freezed,Object? originalFirmwareVersion = freezed,Object? dfuDeviceId = freezed,Object? scanningForDfu = null,Object? firmwareUpdateProgress = null,Object? currentFirmwarePhase = freezed,}) {
  return _then(DfuState(
isDfuTransition: null == isDfuTransition ? _self.isDfuTransition : isDfuTransition // ignore: cast_nullable_to_non_nullable
as bool,originalDeviceId: freezed == originalDeviceId ? _self.originalDeviceId : originalDeviceId // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceName: freezed == originalDeviceName ? _self.originalDeviceName : originalDeviceName // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceType: freezed == originalDeviceType ? _self.originalDeviceType : originalDeviceType // ignore: cast_nullable_to_non_nullable
as BrilliantDeviceType?,originalFirmwareVersion: freezed == originalFirmwareVersion ? _self.originalFirmwareVersion : originalFirmwareVersion // ignore: cast_nullable_to_non_nullable
as String?,dfuDeviceId: freezed == dfuDeviceId ? _self.dfuDeviceId : dfuDeviceId // ignore: cast_nullable_to_non_nullable
as String?,scanningForDfu: null == scanningForDfu ? _self.scanningForDfu : scanningForDfu // ignore: cast_nullable_to_non_nullable
as bool,firmwareUpdateProgress: null == firmwareUpdateProgress ? _self.firmwareUpdateProgress : firmwareUpdateProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwarePhase: freezed == currentFirmwarePhase ? _self.currentFirmwarePhase : currentFirmwarePhase // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [DfuState].
extension DfuStatePatterns on DfuState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DfuState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DfuState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DfuState value)  $default,){
final _that = this;
switch (_that) {
case _DfuState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DfuState value)?  $default,){
final _that = this;
switch (_that) {
case _DfuState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  BrilliantDeviceType? originalDeviceType,  String? originalFirmwareVersion,  String? dfuDeviceId,  bool scanningForDfu,  double firmwareUpdateProgress,  String? currentFirmwarePhase)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DfuState() when $default != null:
return $default(_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.originalDeviceType,_that.originalFirmwareVersion,_that.dfuDeviceId,_that.scanningForDfu,_that.firmwareUpdateProgress,_that.currentFirmwarePhase);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  BrilliantDeviceType? originalDeviceType,  String? originalFirmwareVersion,  String? dfuDeviceId,  bool scanningForDfu,  double firmwareUpdateProgress,  String? currentFirmwarePhase)  $default,) {final _that = this;
switch (_that) {
case _DfuState():
return $default(_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.originalDeviceType,_that.originalFirmwareVersion,_that.dfuDeviceId,_that.scanningForDfu,_that.firmwareUpdateProgress,_that.currentFirmwarePhase);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  BrilliantDeviceType? originalDeviceType,  String? originalFirmwareVersion,  String? dfuDeviceId,  bool scanningForDfu,  double firmwareUpdateProgress,  String? currentFirmwarePhase)?  $default,) {final _that = this;
switch (_that) {
case _DfuState() when $default != null:
return $default(_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.originalDeviceType,_that.originalFirmwareVersion,_that.dfuDeviceId,_that.scanningForDfu,_that.firmwareUpdateProgress,_that.currentFirmwarePhase);case _:
  return null;

}
}

}

/// @nodoc


class _DfuState implements DfuState {
  const _DfuState({this.isDfuTransition = false, this.originalDeviceId = null, this.originalDeviceName = null, this.originalDeviceType = null, this.originalFirmwareVersion = null, this.dfuDeviceId = null, this.scanningForDfu = false, this.firmwareUpdateProgress = 0.0, this.currentFirmwarePhase = null});
  

@override@JsonKey() final  bool isDfuTransition;
@override@JsonKey() final  String? originalDeviceId;
@override@JsonKey() final  String? originalDeviceName;
@override@JsonKey() final  BrilliantDeviceType? originalDeviceType;
@override@JsonKey() final  String? originalFirmwareVersion;
@override@JsonKey() final  String? dfuDeviceId;
@override@JsonKey() final  bool scanningForDfu;
@override@JsonKey() final  double firmwareUpdateProgress;
@override@JsonKey() final  String? currentFirmwarePhase;

/// Create a copy of DfuState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DfuStateCopyWith<_DfuState> get copyWith => __$DfuStateCopyWithImpl<_DfuState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DfuState&&(identical(other.isDfuTransition, isDfuTransition) || other.isDfuTransition == isDfuTransition)&&(identical(other.originalDeviceId, originalDeviceId) || other.originalDeviceId == originalDeviceId)&&(identical(other.originalDeviceName, originalDeviceName) || other.originalDeviceName == originalDeviceName)&&(identical(other.originalDeviceType, originalDeviceType) || other.originalDeviceType == originalDeviceType)&&(identical(other.originalFirmwareVersion, originalFirmwareVersion) || other.originalFirmwareVersion == originalFirmwareVersion)&&(identical(other.dfuDeviceId, dfuDeviceId) || other.dfuDeviceId == dfuDeviceId)&&(identical(other.scanningForDfu, scanningForDfu) || other.scanningForDfu == scanningForDfu)&&(identical(other.firmwareUpdateProgress, firmwareUpdateProgress) || other.firmwareUpdateProgress == firmwareUpdateProgress)&&(identical(other.currentFirmwarePhase, currentFirmwarePhase) || other.currentFirmwarePhase == currentFirmwarePhase));
}


@override
int get hashCode {
    return Object.hash(runtimeType,isDfuTransition,originalDeviceId,originalDeviceName,originalDeviceType,originalFirmwareVersion,dfuDeviceId,scanningForDfu,firmwareUpdateProgress,currentFirmwarePhase);
}

@override
String toString() {
    return 'DfuState(isDfuTransition: $isDfuTransition, originalDeviceId: $originalDeviceId, originalDeviceName: $originalDeviceName, originalDeviceType: $originalDeviceType, originalFirmwareVersion: $originalFirmwareVersion, dfuDeviceId: $dfuDeviceId, scanningForDfu: $scanningForDfu, firmwareUpdateProgress: $firmwareUpdateProgress, currentFirmwarePhase: $currentFirmwarePhase)';
}


}

/// @nodoc
abstract mixin class _$DfuStateCopyWith<$Res> implements $DfuStateCopyWith<$Res> {
  factory _$DfuStateCopyWith(_DfuState value, $Res Function(_DfuState) _then) = __$DfuStateCopyWithImpl;
@override @useResult
$Res call({
 bool isDfuTransition, String? originalDeviceId, String? originalDeviceName, BrilliantDeviceType? originalDeviceType, String? originalFirmwareVersion, String? dfuDeviceId, bool scanningForDfu, double firmwareUpdateProgress, String? currentFirmwarePhase
});




}
/// @nodoc
class __$DfuStateCopyWithImpl<$Res>
    implements _$DfuStateCopyWith<$Res> {
  __$DfuStateCopyWithImpl(this._self, this._then);

  final _DfuState _self;
  final $Res Function(_DfuState) _then;

/// Create a copy of DfuState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isDfuTransition = null,Object? originalDeviceId = freezed,Object? originalDeviceName = freezed,Object? originalDeviceType = freezed,Object? originalFirmwareVersion = freezed,Object? dfuDeviceId = freezed,Object? scanningForDfu = null,Object? firmwareUpdateProgress = null,Object? currentFirmwarePhase = freezed,}) {
  return _then(_DfuState(
isDfuTransition: null == isDfuTransition ? _self.isDfuTransition : isDfuTransition // ignore: cast_nullable_to_non_nullable
as bool,originalDeviceId: freezed == originalDeviceId ? _self.originalDeviceId : originalDeviceId // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceName: freezed == originalDeviceName ? _self.originalDeviceName : originalDeviceName // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceType: freezed == originalDeviceType ? _self.originalDeviceType : originalDeviceType // ignore: cast_nullable_to_non_nullable
as BrilliantDeviceType?,originalFirmwareVersion: freezed == originalFirmwareVersion ? _self.originalFirmwareVersion : originalFirmwareVersion // ignore: cast_nullable_to_non_nullable
as String?,dfuDeviceId: freezed == dfuDeviceId ? _self.dfuDeviceId : dfuDeviceId // ignore: cast_nullable_to_non_nullable
as String?,scanningForDfu: null == scanningForDfu ? _self.scanningForDfu : scanningForDfu // ignore: cast_nullable_to_non_nullable
as bool,firmwareUpdateProgress: null == firmwareUpdateProgress ? _self.firmwareUpdateProgress : firmwareUpdateProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwarePhase: freezed == currentFirmwarePhase ? _self.currentFirmwarePhase : currentFirmwarePhase // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
