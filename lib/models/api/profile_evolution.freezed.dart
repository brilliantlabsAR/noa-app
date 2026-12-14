// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'profile_evolution.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ProfileEvolution {

 int get pendingQuestionId; int get evolutionLevel; String get status;
/// Create a copy of ProfileEvolution
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileEvolutionCopyWith<ProfileEvolution> get copyWith => _$ProfileEvolutionCopyWithImpl<ProfileEvolution>(this as ProfileEvolution, _$identity);

  /// Serializes this ProfileEvolution to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProfileEvolution;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileEvolution&&(identical(other.pendingQuestionId, _this.pendingQuestionId) || other.pendingQuestionId == _this.pendingQuestionId)&&(identical(other.evolutionLevel, _this.evolutionLevel) || other.evolutionLevel == _this.evolutionLevel)&&(identical(other.status, _this.status) || other.status == _this.status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProfileEvolution;
  return Object.hash(runtimeType,_this.pendingQuestionId,_this.evolutionLevel,_this.status);
}

@override
String toString() {
  final _this = this as ProfileEvolution;
  return 'ProfileEvolution(pendingQuestionId: ${_this.pendingQuestionId}, evolutionLevel: ${_this.evolutionLevel}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $ProfileEvolutionCopyWith<$Res>  {
  factory $ProfileEvolutionCopyWith(ProfileEvolution value, $Res Function(ProfileEvolution) _then) = _$ProfileEvolutionCopyWithImpl;
@useResult
$Res call({
 int pendingQuestionId, int evolutionLevel, String status
});




}
/// @nodoc
class _$ProfileEvolutionCopyWithImpl<$Res>
    implements $ProfileEvolutionCopyWith<$Res> {
  _$ProfileEvolutionCopyWithImpl(this._self, this._then);

  final ProfileEvolution _self;
  final $Res Function(ProfileEvolution) _then;

/// Create a copy of ProfileEvolution
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? pendingQuestionId = null,Object? evolutionLevel = null,Object? status = null,}) {
  return _then(ProfileEvolution(
pendingQuestionId: null == pendingQuestionId ? _self.pendingQuestionId : pendingQuestionId // ignore: cast_nullable_to_non_nullable
as int,evolutionLevel: null == evolutionLevel ? _self.evolutionLevel : evolutionLevel // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [ProfileEvolution].
extension ProfileEvolutionPatterns on ProfileEvolution {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProfileEvolution value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProfileEvolution() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProfileEvolution value)  $default,){
final _that = this;
switch (_that) {
case _ProfileEvolution():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProfileEvolution value)?  $default,){
final _that = this;
switch (_that) {
case _ProfileEvolution() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int pendingQuestionId,  int evolutionLevel,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProfileEvolution() when $default != null:
return $default(_that.pendingQuestionId,_that.evolutionLevel,_that.status);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int pendingQuestionId,  int evolutionLevel,  String status)  $default,) {final _that = this;
switch (_that) {
case _ProfileEvolution():
return $default(_that.pendingQuestionId,_that.evolutionLevel,_that.status);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int pendingQuestionId,  int evolutionLevel,  String status)?  $default,) {final _that = this;
switch (_that) {
case _ProfileEvolution() when $default != null:
return $default(_that.pendingQuestionId,_that.evolutionLevel,_that.status);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProfileEvolution extends ProfileEvolution {
  const _ProfileEvolution({this.pendingQuestionId = 0, this.evolutionLevel = 0, this.status = 'pending'}): super._();
  factory _ProfileEvolution.fromJson(Map<String, dynamic> json) => _$ProfileEvolutionFromJson(json);

@override@JsonKey() final  int pendingQuestionId;
@override@JsonKey() final  int evolutionLevel;
@override@JsonKey() final  String status;

/// Create a copy of ProfileEvolution
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProfileEvolutionCopyWith<_ProfileEvolution> get copyWith => __$ProfileEvolutionCopyWithImpl<_ProfileEvolution>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProfileEvolutionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProfileEvolution&&(identical(other.pendingQuestionId, pendingQuestionId) || other.pendingQuestionId == pendingQuestionId)&&(identical(other.evolutionLevel, evolutionLevel) || other.evolutionLevel == evolutionLevel)&&(identical(other.status, status) || other.status == status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,pendingQuestionId,evolutionLevel,status);
}

@override
String toString() {
    return 'ProfileEvolution(pendingQuestionId: $pendingQuestionId, evolutionLevel: $evolutionLevel, status: $status)';
}


}

/// @nodoc
abstract mixin class _$ProfileEvolutionCopyWith<$Res> implements $ProfileEvolutionCopyWith<$Res> {
  factory _$ProfileEvolutionCopyWith(_ProfileEvolution value, $Res Function(_ProfileEvolution) _then) = __$ProfileEvolutionCopyWithImpl;
@override @useResult
$Res call({
 int pendingQuestionId, int evolutionLevel, String status
});




}
/// @nodoc
class __$ProfileEvolutionCopyWithImpl<$Res>
    implements _$ProfileEvolutionCopyWith<$Res> {
  __$ProfileEvolutionCopyWithImpl(this._self, this._then);

  final _ProfileEvolution _self;
  final $Res Function(_ProfileEvolution) _then;

/// Create a copy of ProfileEvolution
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? pendingQuestionId = null,Object? evolutionLevel = null,Object? status = null,}) {
  return _then(_ProfileEvolution(
pendingQuestionId: null == pendingQuestionId ? _self.pendingQuestionId : pendingQuestionId // ignore: cast_nullable_to_non_nullable
as int,evolutionLevel: null == evolutionLevel ? _self.evolutionLevel : evolutionLevel // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
