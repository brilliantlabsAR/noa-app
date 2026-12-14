// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'unsaved_changes_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$UnsavedChangesState {

 bool get hasUnsavedChanges; DateTime? get lastSaveTime; DateTime? get lastModificationTime; String? get programId;
/// Create a copy of UnsavedChangesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UnsavedChangesStateCopyWith<UnsavedChangesState> get copyWith => _$UnsavedChangesStateCopyWithImpl<UnsavedChangesState>(this as UnsavedChangesState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as UnsavedChangesState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UnsavedChangesState&&(identical(other.hasUnsavedChanges, _this.hasUnsavedChanges) || other.hasUnsavedChanges == _this.hasUnsavedChanges)&&(identical(other.lastSaveTime, _this.lastSaveTime) || other.lastSaveTime == _this.lastSaveTime)&&(identical(other.lastModificationTime, _this.lastModificationTime) || other.lastModificationTime == _this.lastModificationTime)&&(identical(other.programId, _this.programId) || other.programId == _this.programId));
}


@override
int get hashCode {
  final _this = this as UnsavedChangesState;
  return Object.hash(runtimeType,_this.hasUnsavedChanges,_this.lastSaveTime,_this.lastModificationTime,_this.programId);
}

@override
String toString() {
  final _this = this as UnsavedChangesState;
  return 'UnsavedChangesState(hasUnsavedChanges: ${_this.hasUnsavedChanges}, lastSaveTime: ${_this.lastSaveTime}, lastModificationTime: ${_this.lastModificationTime}, programId: ${_this.programId})';
}


}

/// @nodoc
abstract mixin class $UnsavedChangesStateCopyWith<$Res>  {
  factory $UnsavedChangesStateCopyWith(UnsavedChangesState value, $Res Function(UnsavedChangesState) _then) = _$UnsavedChangesStateCopyWithImpl;
@useResult
$Res call({
 bool hasUnsavedChanges, DateTime? lastSaveTime, DateTime? lastModificationTime, String? programId
});




}
/// @nodoc
class _$UnsavedChangesStateCopyWithImpl<$Res>
    implements $UnsavedChangesStateCopyWith<$Res> {
  _$UnsavedChangesStateCopyWithImpl(this._self, this._then);

  final UnsavedChangesState _self;
  final $Res Function(UnsavedChangesState) _then;

/// Create a copy of UnsavedChangesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? hasUnsavedChanges = null,Object? lastSaveTime = freezed,Object? lastModificationTime = freezed,Object? programId = freezed,}) {
  return _then(UnsavedChangesState(
hasUnsavedChanges: null == hasUnsavedChanges ? _self.hasUnsavedChanges : hasUnsavedChanges // ignore: cast_nullable_to_non_nullable
as bool,lastSaveTime: freezed == lastSaveTime ? _self.lastSaveTime : lastSaveTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastModificationTime: freezed == lastModificationTime ? _self.lastModificationTime : lastModificationTime // ignore: cast_nullable_to_non_nullable
as DateTime?,programId: freezed == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [UnsavedChangesState].
extension UnsavedChangesStatePatterns on UnsavedChangesState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UnsavedChangesState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UnsavedChangesState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UnsavedChangesState value)  $default,){
final _that = this;
switch (_that) {
case _UnsavedChangesState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UnsavedChangesState value)?  $default,){
final _that = this;
switch (_that) {
case _UnsavedChangesState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool hasUnsavedChanges,  DateTime? lastSaveTime,  DateTime? lastModificationTime,  String? programId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UnsavedChangesState() when $default != null:
return $default(_that.hasUnsavedChanges,_that.lastSaveTime,_that.lastModificationTime,_that.programId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool hasUnsavedChanges,  DateTime? lastSaveTime,  DateTime? lastModificationTime,  String? programId)  $default,) {final _that = this;
switch (_that) {
case _UnsavedChangesState():
return $default(_that.hasUnsavedChanges,_that.lastSaveTime,_that.lastModificationTime,_that.programId);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool hasUnsavedChanges,  DateTime? lastSaveTime,  DateTime? lastModificationTime,  String? programId)?  $default,) {final _that = this;
switch (_that) {
case _UnsavedChangesState() when $default != null:
return $default(_that.hasUnsavedChanges,_that.lastSaveTime,_that.lastModificationTime,_that.programId);case _:
  return null;

}
}

}

/// @nodoc


class _UnsavedChangesState extends UnsavedChangesState {
  const _UnsavedChangesState({this.hasUnsavedChanges = false, this.lastSaveTime, this.lastModificationTime, this.programId}): super._();
  

@override@JsonKey() final  bool hasUnsavedChanges;
@override final  DateTime? lastSaveTime;
@override final  DateTime? lastModificationTime;
@override final  String? programId;

/// Create a copy of UnsavedChangesState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UnsavedChangesStateCopyWith<_UnsavedChangesState> get copyWith => __$UnsavedChangesStateCopyWithImpl<_UnsavedChangesState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UnsavedChangesState&&(identical(other.hasUnsavedChanges, hasUnsavedChanges) || other.hasUnsavedChanges == hasUnsavedChanges)&&(identical(other.lastSaveTime, lastSaveTime) || other.lastSaveTime == lastSaveTime)&&(identical(other.lastModificationTime, lastModificationTime) || other.lastModificationTime == lastModificationTime)&&(identical(other.programId, programId) || other.programId == programId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,hasUnsavedChanges,lastSaveTime,lastModificationTime,programId);
}

@override
String toString() {
    return 'UnsavedChangesState(hasUnsavedChanges: $hasUnsavedChanges, lastSaveTime: $lastSaveTime, lastModificationTime: $lastModificationTime, programId: $programId)';
}


}

/// @nodoc
abstract mixin class _$UnsavedChangesStateCopyWith<$Res> implements $UnsavedChangesStateCopyWith<$Res> {
  factory _$UnsavedChangesStateCopyWith(_UnsavedChangesState value, $Res Function(_UnsavedChangesState) _then) = __$UnsavedChangesStateCopyWithImpl;
@override @useResult
$Res call({
 bool hasUnsavedChanges, DateTime? lastSaveTime, DateTime? lastModificationTime, String? programId
});




}
/// @nodoc
class __$UnsavedChangesStateCopyWithImpl<$Res>
    implements _$UnsavedChangesStateCopyWith<$Res> {
  __$UnsavedChangesStateCopyWithImpl(this._self, this._then);

  final _UnsavedChangesState _self;
  final $Res Function(_UnsavedChangesState) _then;

/// Create a copy of UnsavedChangesState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? hasUnsavedChanges = null,Object? lastSaveTime = freezed,Object? lastModificationTime = freezed,Object? programId = freezed,}) {
  return _then(_UnsavedChangesState(
hasUnsavedChanges: null == hasUnsavedChanges ? _self.hasUnsavedChanges : hasUnsavedChanges // ignore: cast_nullable_to_non_nullable
as bool,lastSaveTime: freezed == lastSaveTime ? _self.lastSaveTime : lastSaveTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastModificationTime: freezed == lastModificationTime ? _self.lastModificationTime : lastModificationTime // ignore: cast_nullable_to_non_nullable
as DateTime?,programId: freezed == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
