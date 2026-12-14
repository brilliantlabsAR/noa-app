// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'bluetooth_status_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BluetoothStatusState {

/// Current display state of the modal
 ModalDisplayState get displayState;/// Whether modal is currently visible
 bool get isVisible;/// Progress value for operations (0.0 to 1.0)
 double get progress;/// Current phase description for progress operations
 String? get currentPhase;/// Error message if displayState is error
 String? get errorMessage;/// Whether auto-reconnect is enabled
 bool get autoReconnectEnabled;
/// Create a copy of BluetoothStatusState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BluetoothStatusStateCopyWith<BluetoothStatusState> get copyWith => _$BluetoothStatusStateCopyWithImpl<BluetoothStatusState>(this as BluetoothStatusState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as BluetoothStatusState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BluetoothStatusState&&(identical(other.displayState, _this.displayState) || other.displayState == _this.displayState)&&(identical(other.isVisible, _this.isVisible) || other.isVisible == _this.isVisible)&&(identical(other.progress, _this.progress) || other.progress == _this.progress)&&(identical(other.currentPhase, _this.currentPhase) || other.currentPhase == _this.currentPhase)&&(identical(other.errorMessage, _this.errorMessage) || other.errorMessage == _this.errorMessage)&&(identical(other.autoReconnectEnabled, _this.autoReconnectEnabled) || other.autoReconnectEnabled == _this.autoReconnectEnabled));
}


@override
int get hashCode {
  final _this = this as BluetoothStatusState;
  return Object.hash(runtimeType,_this.displayState,_this.isVisible,_this.progress,_this.currentPhase,_this.errorMessage,_this.autoReconnectEnabled);
}

@override
String toString() {
  final _this = this as BluetoothStatusState;
  return 'BluetoothStatusState(displayState: ${_this.displayState}, isVisible: ${_this.isVisible}, progress: ${_this.progress}, currentPhase: ${_this.currentPhase}, errorMessage: ${_this.errorMessage}, autoReconnectEnabled: ${_this.autoReconnectEnabled})';
}


}

/// @nodoc
abstract mixin class $BluetoothStatusStateCopyWith<$Res>  {
  factory $BluetoothStatusStateCopyWith(BluetoothStatusState value, $Res Function(BluetoothStatusState) _then) = _$BluetoothStatusStateCopyWithImpl;
@useResult
$Res call({
 ModalDisplayState displayState, bool isVisible, double progress, String? currentPhase, String? errorMessage, bool autoReconnectEnabled
});




}
/// @nodoc
class _$BluetoothStatusStateCopyWithImpl<$Res>
    implements $BluetoothStatusStateCopyWith<$Res> {
  _$BluetoothStatusStateCopyWithImpl(this._self, this._then);

  final BluetoothStatusState _self;
  final $Res Function(BluetoothStatusState) _then;

/// Create a copy of BluetoothStatusState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? displayState = null,Object? isVisible = null,Object? progress = null,Object? currentPhase = freezed,Object? errorMessage = freezed,Object? autoReconnectEnabled = null,}) {
  return _then(BluetoothStatusState(
displayState: null == displayState ? _self.displayState : displayState // ignore: cast_nullable_to_non_nullable
as ModalDisplayState,isVisible: null == isVisible ? _self.isVisible : isVisible // ignore: cast_nullable_to_non_nullable
as bool,progress: null == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as double,currentPhase: freezed == currentPhase ? _self.currentPhase : currentPhase // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,autoReconnectEnabled: null == autoReconnectEnabled ? _self.autoReconnectEnabled : autoReconnectEnabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [BluetoothStatusState].
extension BluetoothStatusStatePatterns on BluetoothStatusState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BluetoothStatusState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BluetoothStatusState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BluetoothStatusState value)  $default,){
final _that = this;
switch (_that) {
case _BluetoothStatusState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BluetoothStatusState value)?  $default,){
final _that = this;
switch (_that) {
case _BluetoothStatusState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ModalDisplayState displayState,  bool isVisible,  double progress,  String? currentPhase,  String? errorMessage,  bool autoReconnectEnabled)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BluetoothStatusState() when $default != null:
return $default(_that.displayState,_that.isVisible,_that.progress,_that.currentPhase,_that.errorMessage,_that.autoReconnectEnabled);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ModalDisplayState displayState,  bool isVisible,  double progress,  String? currentPhase,  String? errorMessage,  bool autoReconnectEnabled)  $default,) {final _that = this;
switch (_that) {
case _BluetoothStatusState():
return $default(_that.displayState,_that.isVisible,_that.progress,_that.currentPhase,_that.errorMessage,_that.autoReconnectEnabled);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ModalDisplayState displayState,  bool isVisible,  double progress,  String? currentPhase,  String? errorMessage,  bool autoReconnectEnabled)?  $default,) {final _that = this;
switch (_that) {
case _BluetoothStatusState() when $default != null:
return $default(_that.displayState,_that.isVisible,_that.progress,_that.currentPhase,_that.errorMessage,_that.autoReconnectEnabled);case _:
  return null;

}
}

}

/// @nodoc


class _BluetoothStatusState implements BluetoothStatusState {
  const _BluetoothStatusState({this.displayState = ModalDisplayState.idle, this.isVisible = false, this.progress = 0.0, this.currentPhase, this.errorMessage, this.autoReconnectEnabled = true});
  

/// Current display state of the modal
@override@JsonKey() final  ModalDisplayState displayState;
/// Whether modal is currently visible
@override@JsonKey() final  bool isVisible;
/// Progress value for operations (0.0 to 1.0)
@override@JsonKey() final  double progress;
/// Current phase description for progress operations
@override final  String? currentPhase;
/// Error message if displayState is error
@override final  String? errorMessage;
/// Whether auto-reconnect is enabled
@override@JsonKey() final  bool autoReconnectEnabled;

/// Create a copy of BluetoothStatusState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BluetoothStatusStateCopyWith<_BluetoothStatusState> get copyWith => __$BluetoothStatusStateCopyWithImpl<_BluetoothStatusState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BluetoothStatusState&&(identical(other.displayState, displayState) || other.displayState == displayState)&&(identical(other.isVisible, isVisible) || other.isVisible == isVisible)&&(identical(other.progress, progress) || other.progress == progress)&&(identical(other.currentPhase, currentPhase) || other.currentPhase == currentPhase)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.autoReconnectEnabled, autoReconnectEnabled) || other.autoReconnectEnabled == autoReconnectEnabled));
}


@override
int get hashCode {
    return Object.hash(runtimeType,displayState,isVisible,progress,currentPhase,errorMessage,autoReconnectEnabled);
}

@override
String toString() {
    return 'BluetoothStatusState(displayState: $displayState, isVisible: $isVisible, progress: $progress, currentPhase: $currentPhase, errorMessage: $errorMessage, autoReconnectEnabled: $autoReconnectEnabled)';
}


}

/// @nodoc
abstract mixin class _$BluetoothStatusStateCopyWith<$Res> implements $BluetoothStatusStateCopyWith<$Res> {
  factory _$BluetoothStatusStateCopyWith(_BluetoothStatusState value, $Res Function(_BluetoothStatusState) _then) = __$BluetoothStatusStateCopyWithImpl;
@override @useResult
$Res call({
 ModalDisplayState displayState, bool isVisible, double progress, String? currentPhase, String? errorMessage, bool autoReconnectEnabled
});




}
/// @nodoc
class __$BluetoothStatusStateCopyWithImpl<$Res>
    implements _$BluetoothStatusStateCopyWith<$Res> {
  __$BluetoothStatusStateCopyWithImpl(this._self, this._then);

  final _BluetoothStatusState _self;
  final $Res Function(_BluetoothStatusState) _then;

/// Create a copy of BluetoothStatusState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? displayState = null,Object? isVisible = null,Object? progress = null,Object? currentPhase = freezed,Object? errorMessage = freezed,Object? autoReconnectEnabled = null,}) {
  return _then(_BluetoothStatusState(
displayState: null == displayState ? _self.displayState : displayState // ignore: cast_nullable_to_non_nullable
as ModalDisplayState,isVisible: null == isVisible ? _self.isVisible : isVisible // ignore: cast_nullable_to_non_nullable
as bool,progress: null == progress ? _self.progress : progress // ignore: cast_nullable_to_non_nullable
as double,currentPhase: freezed == currentPhase ? _self.currentPhase : currentPhase // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,autoReconnectEnabled: null == autoReconnectEnabled ? _self.autoReconnectEnabled : autoReconnectEnabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
