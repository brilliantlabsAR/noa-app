// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'program_nodes_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ProgramNodesState {

 Map<String, ProgramNodes> get nodesByNodeId; bool get isLoading; String? get lastError;
/// Create a copy of ProgramNodesState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgramNodesStateCopyWith<ProgramNodesState> get copyWith => _$ProgramNodesStateCopyWithImpl<ProgramNodesState>(this as ProgramNodesState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ProgramNodesState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgramNodesState&&const DeepCollectionEquality().equals(other.nodesByNodeId, _this.nodesByNodeId)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError));
}


@override
int get hashCode {
  final _this = this as ProgramNodesState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.nodesByNodeId),_this.isLoading,_this.lastError);
}

@override
String toString() {
  final _this = this as ProgramNodesState;
  return 'ProgramNodesState(nodesByNodeId: ${_this.nodesByNodeId}, isLoading: ${_this.isLoading}, lastError: ${_this.lastError})';
}


}

/// @nodoc
abstract mixin class $ProgramNodesStateCopyWith<$Res>  {
  factory $ProgramNodesStateCopyWith(ProgramNodesState value, $Res Function(ProgramNodesState) _then) = _$ProgramNodesStateCopyWithImpl;
@useResult
$Res call({
 Map<String, ProgramNodes> nodesByNodeId, bool isLoading, String? lastError
});




}
/// @nodoc
class _$ProgramNodesStateCopyWithImpl<$Res>
    implements $ProgramNodesStateCopyWith<$Res> {
  _$ProgramNodesStateCopyWithImpl(this._self, this._then);

  final ProgramNodesState _self;
  final $Res Function(ProgramNodesState) _then;

/// Create a copy of ProgramNodesState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? nodesByNodeId = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(ProgramNodesState(
nodesByNodeId: null == nodesByNodeId ? _self.nodesByNodeId : nodesByNodeId // ignore: cast_nullable_to_non_nullable
as Map<String, ProgramNodes>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ProgramNodesState].
extension ProgramNodesStatePatterns on ProgramNodesState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProgramNodesState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProgramNodesState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProgramNodesState value)  $default,){
final _that = this;
switch (_that) {
case _ProgramNodesState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProgramNodesState value)?  $default,){
final _that = this;
switch (_that) {
case _ProgramNodesState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Map<String, ProgramNodes> nodesByNodeId,  bool isLoading,  String? lastError)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProgramNodesState() when $default != null:
return $default(_that.nodesByNodeId,_that.isLoading,_that.lastError);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Map<String, ProgramNodes> nodesByNodeId,  bool isLoading,  String? lastError)  $default,) {final _that = this;
switch (_that) {
case _ProgramNodesState():
return $default(_that.nodesByNodeId,_that.isLoading,_that.lastError);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Map<String, ProgramNodes> nodesByNodeId,  bool isLoading,  String? lastError)?  $default,) {final _that = this;
switch (_that) {
case _ProgramNodesState() when $default != null:
return $default(_that.nodesByNodeId,_that.isLoading,_that.lastError);case _:
  return null;

}
}

}

/// @nodoc


class _ProgramNodesState extends ProgramNodesState {
  const _ProgramNodesState({ Map<String, ProgramNodes> nodesByNodeId = const <String, ProgramNodes>{}, this.isLoading = false, this.lastError}): _nodesByNodeId = nodesByNodeId,super._();
  

 final  Map<String, ProgramNodes> _nodesByNodeId;
@override@JsonKey() Map<String, ProgramNodes> get nodesByNodeId {
  if (_nodesByNodeId is EqualUnmodifiableMapView) return _nodesByNodeId;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_nodesByNodeId);
}

@override@JsonKey() final  bool isLoading;
@override final  String? lastError;

/// Create a copy of ProgramNodesState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgramNodesStateCopyWith<_ProgramNodesState> get copyWith => __$ProgramNodesStateCopyWithImpl<_ProgramNodesState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProgramNodesState&&const DeepCollectionEquality().equals(other.nodesByNodeId, _nodesByNodeId)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.lastError, lastError) || other.lastError == lastError));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_nodesByNodeId),isLoading,lastError);
}

@override
String toString() {
    return 'ProgramNodesState(nodesByNodeId: $nodesByNodeId, isLoading: $isLoading, lastError: $lastError)';
}


}

/// @nodoc
abstract mixin class _$ProgramNodesStateCopyWith<$Res> implements $ProgramNodesStateCopyWith<$Res> {
  factory _$ProgramNodesStateCopyWith(_ProgramNodesState value, $Res Function(_ProgramNodesState) _then) = __$ProgramNodesStateCopyWithImpl;
@override @useResult
$Res call({
 Map<String, ProgramNodes> nodesByNodeId, bool isLoading, String? lastError
});




}
/// @nodoc
class __$ProgramNodesStateCopyWithImpl<$Res>
    implements _$ProgramNodesStateCopyWith<$Res> {
  __$ProgramNodesStateCopyWithImpl(this._self, this._then);

  final _ProgramNodesState _self;
  final $Res Function(_ProgramNodesState) _then;

/// Create a copy of ProgramNodesState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? nodesByNodeId = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(_ProgramNodesState(
nodesByNodeId: null == nodesByNodeId ? _self._nodesByNodeId : nodesByNodeId // ignore: cast_nullable_to_non_nullable
as Map<String, ProgramNodes>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
