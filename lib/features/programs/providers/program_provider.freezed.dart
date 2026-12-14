// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'program_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ProgramsState {

 Map<String, Program> get programsById; TriggerMapping get mapping; List<VoiceCommand> get voiceCommands; bool get isLoading; String? get lastError;
/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgramsStateCopyWith<ProgramsState> get copyWith => _$ProgramsStateCopyWithImpl<ProgramsState>(this as ProgramsState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ProgramsState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgramsState&&const DeepCollectionEquality().equals(other.programsById, _this.programsById)&&(identical(other.mapping, _this.mapping) || other.mapping == _this.mapping)&&const DeepCollectionEquality().equals(other.voiceCommands, _this.voiceCommands)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError));
}


@override
int get hashCode {
  final _this = this as ProgramsState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.programsById),_this.mapping,const DeepCollectionEquality().hash(_this.voiceCommands),_this.isLoading,_this.lastError);
}

@override
String toString() {
  final _this = this as ProgramsState;
  return 'ProgramsState(programsById: ${_this.programsById}, mapping: ${_this.mapping}, voiceCommands: ${_this.voiceCommands}, isLoading: ${_this.isLoading}, lastError: ${_this.lastError})';
}


}

/// @nodoc
abstract mixin class $ProgramsStateCopyWith<$Res>  {
  factory $ProgramsStateCopyWith(ProgramsState value, $Res Function(ProgramsState) _then) = _$ProgramsStateCopyWithImpl;
@useResult
$Res call({
 Map<String, Program> programsById, TriggerMapping mapping, List<VoiceCommand> voiceCommands, bool isLoading, String? lastError
});


$TriggerMappingCopyWith<$Res> get mapping;

}
/// @nodoc
class _$ProgramsStateCopyWithImpl<$Res>
    implements $ProgramsStateCopyWith<$Res> {
  _$ProgramsStateCopyWithImpl(this._self, this._then);

  final ProgramsState _self;
  final $Res Function(ProgramsState) _then;

/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? programsById = null,Object? mapping = null,Object? voiceCommands = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(ProgramsState(
programsById: null == programsById ? _self.programsById : programsById // ignore: cast_nullable_to_non_nullable
as Map<String, Program>,mapping: null == mapping ? _self.mapping : mapping // ignore: cast_nullable_to_non_nullable
as TriggerMapping,voiceCommands: null == voiceCommands ? _self.voiceCommands : voiceCommands // ignore: cast_nullable_to_non_nullable
as List<VoiceCommand>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TriggerMappingCopyWith<$Res> get mapping {
  
  return $TriggerMappingCopyWith<$Res>(_self.mapping, (value) {
    return _then(_self.copyWith(mapping: value));
  });
}
}


/// Adds pattern-matching-related methods to [ProgramsState].
extension ProgramsStatePatterns on ProgramsState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProgramsState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProgramsState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProgramsState value)  $default,){
final _that = this;
switch (_that) {
case _ProgramsState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProgramsState value)?  $default,){
final _that = this;
switch (_that) {
case _ProgramsState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Map<String, Program> programsById,  TriggerMapping mapping,  List<VoiceCommand> voiceCommands,  bool isLoading,  String? lastError)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProgramsState() when $default != null:
return $default(_that.programsById,_that.mapping,_that.voiceCommands,_that.isLoading,_that.lastError);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Map<String, Program> programsById,  TriggerMapping mapping,  List<VoiceCommand> voiceCommands,  bool isLoading,  String? lastError)  $default,) {final _that = this;
switch (_that) {
case _ProgramsState():
return $default(_that.programsById,_that.mapping,_that.voiceCommands,_that.isLoading,_that.lastError);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Map<String, Program> programsById,  TriggerMapping mapping,  List<VoiceCommand> voiceCommands,  bool isLoading,  String? lastError)?  $default,) {final _that = this;
switch (_that) {
case _ProgramsState() when $default != null:
return $default(_that.programsById,_that.mapping,_that.voiceCommands,_that.isLoading,_that.lastError);case _:
  return null;

}
}

}

/// @nodoc


class _ProgramsState extends ProgramsState {
  const _ProgramsState({ Map<String, Program> programsById = const <String, Program>{}, this.mapping = const TriggerMapping(),  List<VoiceCommand> voiceCommands = const <VoiceCommand>[], this.isLoading = false, this.lastError}): _programsById = programsById,_voiceCommands = voiceCommands,super._();
  

 final  Map<String, Program> _programsById;
@override@JsonKey() Map<String, Program> get programsById {
  if (_programsById is EqualUnmodifiableMapView) return _programsById;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_programsById);
}

@override@JsonKey() final  TriggerMapping mapping;
 final  List<VoiceCommand> _voiceCommands;
@override@JsonKey() List<VoiceCommand> get voiceCommands {
  if (_voiceCommands is EqualUnmodifiableListView) return _voiceCommands;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_voiceCommands);
}

@override@JsonKey() final  bool isLoading;
@override final  String? lastError;

/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgramsStateCopyWith<_ProgramsState> get copyWith => __$ProgramsStateCopyWithImpl<_ProgramsState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProgramsState&&const DeepCollectionEquality().equals(other.programsById, _programsById)&&(identical(other.mapping, mapping) || other.mapping == mapping)&&const DeepCollectionEquality().equals(other.voiceCommands, _voiceCommands)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.lastError, lastError) || other.lastError == lastError));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_programsById),mapping,const DeepCollectionEquality().hash(_voiceCommands),isLoading,lastError);
}

@override
String toString() {
    return 'ProgramsState(programsById: $programsById, mapping: $mapping, voiceCommands: $voiceCommands, isLoading: $isLoading, lastError: $lastError)';
}


}

/// @nodoc
abstract mixin class _$ProgramsStateCopyWith<$Res> implements $ProgramsStateCopyWith<$Res> {
  factory _$ProgramsStateCopyWith(_ProgramsState value, $Res Function(_ProgramsState) _then) = __$ProgramsStateCopyWithImpl;
@override @useResult
$Res call({
 Map<String, Program> programsById, TriggerMapping mapping, List<VoiceCommand> voiceCommands, bool isLoading, String? lastError
});


@override $TriggerMappingCopyWith<$Res> get mapping;

}
/// @nodoc
class __$ProgramsStateCopyWithImpl<$Res>
    implements _$ProgramsStateCopyWith<$Res> {
  __$ProgramsStateCopyWithImpl(this._self, this._then);

  final _ProgramsState _self;
  final $Res Function(_ProgramsState) _then;

/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? programsById = null,Object? mapping = null,Object? voiceCommands = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(_ProgramsState(
programsById: null == programsById ? _self._programsById : programsById // ignore: cast_nullable_to_non_nullable
as Map<String, Program>,mapping: null == mapping ? _self.mapping : mapping // ignore: cast_nullable_to_non_nullable
as TriggerMapping,voiceCommands: null == voiceCommands ? _self._voiceCommands : voiceCommands // ignore: cast_nullable_to_non_nullable
as List<VoiceCommand>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of ProgramsState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$TriggerMappingCopyWith<$Res> get mapping {
  
  return $TriggerMappingCopyWith<$Res>(_self.mapping, (value) {
    return _then(_self.copyWith(mapping: value));
  });
}
}

// dart format on
