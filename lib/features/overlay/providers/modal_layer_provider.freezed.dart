// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'modal_layer_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ModalLayerState implements DiagnosticableTreeMixin {

/// Currently active modal type (null if no modal shown)
 ModalType? get activeModal;/// Data payload for the current modal
 Map<String, dynamic> get data;/// Whether the current modal can be dismissed
 bool get dismissible;/// Priority of the current modal
 ModalPriority? get priority;
/// Create a copy of ModalLayerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ModalLayerStateCopyWith<ModalLayerState> get copyWith => _$ModalLayerStateCopyWithImpl<ModalLayerState>(this as ModalLayerState, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as ModalLayerState;
  properties
    ..add(DiagnosticsProperty('type', 'ModalLayerState'))
    ..add(DiagnosticsProperty('activeModal', _this.activeModal))..add(DiagnosticsProperty('data', _this.data))..add(DiagnosticsProperty('dismissible', _this.dismissible))..add(DiagnosticsProperty('priority', _this.priority));
}

@override
bool operator ==(Object other) {
  final _this = this as ModalLayerState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ModalLayerState&&(identical(other.activeModal, _this.activeModal) || other.activeModal == _this.activeModal)&&const DeepCollectionEquality().equals(other.data, _this.data)&&(identical(other.dismissible, _this.dismissible) || other.dismissible == _this.dismissible)&&(identical(other.priority, _this.priority) || other.priority == _this.priority));
}


@override
int get hashCode {
  final _this = this as ModalLayerState;
  return Object.hash(runtimeType,_this.activeModal,const DeepCollectionEquality().hash(_this.data),_this.dismissible,_this.priority);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as ModalLayerState;
  return 'ModalLayerState(activeModal: ${_this.activeModal}, data: ${_this.data}, dismissible: ${_this.dismissible}, priority: ${_this.priority})';
}


}

/// @nodoc
abstract mixin class $ModalLayerStateCopyWith<$Res>  {
  factory $ModalLayerStateCopyWith(ModalLayerState value, $Res Function(ModalLayerState) _then) = _$ModalLayerStateCopyWithImpl;
@useResult
$Res call({
 ModalType? activeModal, Map<String, dynamic> data, bool dismissible, ModalPriority? priority
});




}
/// @nodoc
class _$ModalLayerStateCopyWithImpl<$Res>
    implements $ModalLayerStateCopyWith<$Res> {
  _$ModalLayerStateCopyWithImpl(this._self, this._then);

  final ModalLayerState _self;
  final $Res Function(ModalLayerState) _then;

/// Create a copy of ModalLayerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? activeModal = freezed,Object? data = null,Object? dismissible = null,Object? priority = freezed,}) {
  return _then(ModalLayerState(
activeModal: freezed == activeModal ? _self.activeModal : activeModal // ignore: cast_nullable_to_non_nullable
as ModalType?,data: null == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,dismissible: null == dismissible ? _self.dismissible : dismissible // ignore: cast_nullable_to_non_nullable
as bool,priority: freezed == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as ModalPriority?,
  ));
}

}


/// Adds pattern-matching-related methods to [ModalLayerState].
extension ModalLayerStatePatterns on ModalLayerState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ModalLayerState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ModalLayerState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ModalLayerState value)  $default,){
final _that = this;
switch (_that) {
case _ModalLayerState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ModalLayerState value)?  $default,){
final _that = this;
switch (_that) {
case _ModalLayerState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ModalType? activeModal,  Map<String, dynamic> data,  bool dismissible,  ModalPriority? priority)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ModalLayerState() when $default != null:
return $default(_that.activeModal,_that.data,_that.dismissible,_that.priority);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ModalType? activeModal,  Map<String, dynamic> data,  bool dismissible,  ModalPriority? priority)  $default,) {final _that = this;
switch (_that) {
case _ModalLayerState():
return $default(_that.activeModal,_that.data,_that.dismissible,_that.priority);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ModalType? activeModal,  Map<String, dynamic> data,  bool dismissible,  ModalPriority? priority)?  $default,) {final _that = this;
switch (_that) {
case _ModalLayerState() when $default != null:
return $default(_that.activeModal,_that.data,_that.dismissible,_that.priority);case _:
  return null;

}
}

}

/// @nodoc


class _ModalLayerState extends ModalLayerState with DiagnosticableTreeMixin {
  const _ModalLayerState({this.activeModal,  Map<String, dynamic> data = const {}, this.dismissible = true, this.priority}): _data = data,super._();
  

/// Currently active modal type (null if no modal shown)
@override final  ModalType? activeModal;
/// Data payload for the current modal
 final  Map<String, dynamic> _data;
/// Data payload for the current modal
@override@JsonKey() Map<String, dynamic> get data {
  if (_data is EqualUnmodifiableMapView) return _data;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_data);
}

/// Whether the current modal can be dismissed
@override@JsonKey() final  bool dismissible;
/// Priority of the current modal
@override final  ModalPriority? priority;

/// Create a copy of ModalLayerState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ModalLayerStateCopyWith<_ModalLayerState> get copyWith => __$ModalLayerStateCopyWithImpl<_ModalLayerState>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'ModalLayerState'))
    ..add(DiagnosticsProperty('activeModal', activeModal))..add(DiagnosticsProperty('data', data))..add(DiagnosticsProperty('dismissible', dismissible))..add(DiagnosticsProperty('priority', priority));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ModalLayerState&&(identical(other.activeModal, activeModal) || other.activeModal == activeModal)&&const DeepCollectionEquality().equals(other.data, _data)&&(identical(other.dismissible, dismissible) || other.dismissible == dismissible)&&(identical(other.priority, priority) || other.priority == priority));
}


@override
int get hashCode {
    return Object.hash(runtimeType,activeModal,const DeepCollectionEquality().hash(_data),dismissible,priority);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'ModalLayerState(activeModal: $activeModal, data: $data, dismissible: $dismissible, priority: $priority)';
}


}

/// @nodoc
abstract mixin class _$ModalLayerStateCopyWith<$Res> implements $ModalLayerStateCopyWith<$Res> {
  factory _$ModalLayerStateCopyWith(_ModalLayerState value, $Res Function(_ModalLayerState) _then) = __$ModalLayerStateCopyWithImpl;
@override @useResult
$Res call({
 ModalType? activeModal, Map<String, dynamic> data, bool dismissible, ModalPriority? priority
});




}
/// @nodoc
class __$ModalLayerStateCopyWithImpl<$Res>
    implements _$ModalLayerStateCopyWith<$Res> {
  __$ModalLayerStateCopyWithImpl(this._self, this._then);

  final _ModalLayerState _self;
  final $Res Function(_ModalLayerState) _then;

/// Create a copy of ModalLayerState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? activeModal = freezed,Object? data = null,Object? dismissible = null,Object? priority = freezed,}) {
  return _then(_ModalLayerState(
activeModal: freezed == activeModal ? _self.activeModal : activeModal // ignore: cast_nullable_to_non_nullable
as ModalType?,data: null == data ? _self._data : data // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,dismissible: null == dismissible ? _self.dismissible : dismissible // ignore: cast_nullable_to_non_nullable
as bool,priority: freezed == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as ModalPriority?,
  ));
}


}

// dart format on
