// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'router_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$NavigationStateModel implements DiagnosticableTreeMixin {

 int get currentIndex; String get currentRoute; bool get isLoading; String? get lastError;
/// Create a copy of NavigationStateModel
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NavigationStateModelCopyWith<NavigationStateModel> get copyWith => _$NavigationStateModelCopyWithImpl<NavigationStateModel>(this as NavigationStateModel, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as NavigationStateModel;
  properties
    ..add(DiagnosticsProperty('type', 'NavigationStateModel'))
    ..add(DiagnosticsProperty('currentIndex', _this.currentIndex))..add(DiagnosticsProperty('currentRoute', _this.currentRoute))..add(DiagnosticsProperty('isLoading', _this.isLoading))..add(DiagnosticsProperty('lastError', _this.lastError));
}

@override
bool operator ==(Object other) {
  final _this = this as NavigationStateModel;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NavigationStateModel&&(identical(other.currentIndex, _this.currentIndex) || other.currentIndex == _this.currentIndex)&&(identical(other.currentRoute, _this.currentRoute) || other.currentRoute == _this.currentRoute)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError));
}


@override
int get hashCode {
  final _this = this as NavigationStateModel;
  return Object.hash(runtimeType,_this.currentIndex,_this.currentRoute,_this.isLoading,_this.lastError);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as NavigationStateModel;
  return 'NavigationStateModel(currentIndex: ${_this.currentIndex}, currentRoute: ${_this.currentRoute}, isLoading: ${_this.isLoading}, lastError: ${_this.lastError})';
}


}

/// @nodoc
abstract mixin class $NavigationStateModelCopyWith<$Res>  {
  factory $NavigationStateModelCopyWith(NavigationStateModel value, $Res Function(NavigationStateModel) _then) = _$NavigationStateModelCopyWithImpl;
@useResult
$Res call({
 int currentIndex, String currentRoute, bool isLoading, String? lastError
});




}
/// @nodoc
class _$NavigationStateModelCopyWithImpl<$Res>
    implements $NavigationStateModelCopyWith<$Res> {
  _$NavigationStateModelCopyWithImpl(this._self, this._then);

  final NavigationStateModel _self;
  final $Res Function(NavigationStateModel) _then;

/// Create a copy of NavigationStateModel
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? currentIndex = null,Object? currentRoute = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(NavigationStateModel(
currentIndex: null == currentIndex ? _self.currentIndex : currentIndex // ignore: cast_nullable_to_non_nullable
as int,currentRoute: null == currentRoute ? _self.currentRoute : currentRoute // ignore: cast_nullable_to_non_nullable
as String,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [NavigationStateModel].
extension NavigationStateModelPatterns on NavigationStateModel {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NavigationStateModel value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NavigationStateModel() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NavigationStateModel value)  $default,){
final _that = this;
switch (_that) {
case _NavigationStateModel():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NavigationStateModel value)?  $default,){
final _that = this;
switch (_that) {
case _NavigationStateModel() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int currentIndex,  String currentRoute,  bool isLoading,  String? lastError)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NavigationStateModel() when $default != null:
return $default(_that.currentIndex,_that.currentRoute,_that.isLoading,_that.lastError);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int currentIndex,  String currentRoute,  bool isLoading,  String? lastError)  $default,) {final _that = this;
switch (_that) {
case _NavigationStateModel():
return $default(_that.currentIndex,_that.currentRoute,_that.isLoading,_that.lastError);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int currentIndex,  String currentRoute,  bool isLoading,  String? lastError)?  $default,) {final _that = this;
switch (_that) {
case _NavigationStateModel() when $default != null:
return $default(_that.currentIndex,_that.currentRoute,_that.isLoading,_that.lastError);case _:
  return null;

}
}

}

/// @nodoc


class _NavigationStateModel extends NavigationStateModel with DiagnosticableTreeMixin {
  const _NavigationStateModel({required this.currentIndex, required this.currentRoute, required this.isLoading, this.lastError}): super._();
  

@override final  int currentIndex;
@override final  String currentRoute;
@override final  bool isLoading;
@override final  String? lastError;

/// Create a copy of NavigationStateModel
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NavigationStateModelCopyWith<_NavigationStateModel> get copyWith => __$NavigationStateModelCopyWithImpl<_NavigationStateModel>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'NavigationStateModel'))
    ..add(DiagnosticsProperty('currentIndex', currentIndex))..add(DiagnosticsProperty('currentRoute', currentRoute))..add(DiagnosticsProperty('isLoading', isLoading))..add(DiagnosticsProperty('lastError', lastError));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NavigationStateModel&&(identical(other.currentIndex, currentIndex) || other.currentIndex == currentIndex)&&(identical(other.currentRoute, currentRoute) || other.currentRoute == currentRoute)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.lastError, lastError) || other.lastError == lastError));
}


@override
int get hashCode {
    return Object.hash(runtimeType,currentIndex,currentRoute,isLoading,lastError);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'NavigationStateModel(currentIndex: $currentIndex, currentRoute: $currentRoute, isLoading: $isLoading, lastError: $lastError)';
}


}

/// @nodoc
abstract mixin class _$NavigationStateModelCopyWith<$Res> implements $NavigationStateModelCopyWith<$Res> {
  factory _$NavigationStateModelCopyWith(_NavigationStateModel value, $Res Function(_NavigationStateModel) _then) = __$NavigationStateModelCopyWithImpl;
@override @useResult
$Res call({
 int currentIndex, String currentRoute, bool isLoading, String? lastError
});




}
/// @nodoc
class __$NavigationStateModelCopyWithImpl<$Res>
    implements _$NavigationStateModelCopyWith<$Res> {
  __$NavigationStateModelCopyWithImpl(this._self, this._then);

  final _NavigationStateModel _self;
  final $Res Function(_NavigationStateModel) _then;

/// Create a copy of NavigationStateModel
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? currentIndex = null,Object? currentRoute = null,Object? isLoading = null,Object? lastError = freezed,}) {
  return _then(_NavigationStateModel(
currentIndex: null == currentIndex ? _self.currentIndex : currentIndex // ignore: cast_nullable_to_non_nullable
as int,currentRoute: null == currentRoute ? _self.currentRoute : currentRoute // ignore: cast_nullable_to_non_nullable
as String,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
