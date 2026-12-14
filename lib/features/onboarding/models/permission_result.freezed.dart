// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'permission_result.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$PermissionResult {

/// The permission being checked
 Permission get permission;/// Current permission status from permission_handler
 PermissionStatus get status;/// Whether the system service is enabled (Bluetooth on, Location services on)
/// Always true for iOS if permission granted
 bool get serviceEnabled;/// Whether the app can request this permission (not permanently denied)
 bool get canRequest;/// Whether this permission is required for app functionality
 bool get isRequired;
/// Create a copy of PermissionResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PermissionResultCopyWith<PermissionResult> get copyWith => _$PermissionResultCopyWithImpl<PermissionResult>(this as PermissionResult, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as PermissionResult;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PermissionResult&&(identical(other.permission, _this.permission) || other.permission == _this.permission)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.serviceEnabled, _this.serviceEnabled) || other.serviceEnabled == _this.serviceEnabled)&&(identical(other.canRequest, _this.canRequest) || other.canRequest == _this.canRequest)&&(identical(other.isRequired, _this.isRequired) || other.isRequired == _this.isRequired));
}


@override
int get hashCode {
  final _this = this as PermissionResult;
  return Object.hash(runtimeType,_this.permission,_this.status,_this.serviceEnabled,_this.canRequest,_this.isRequired);
}

@override
String toString() {
  final _this = this as PermissionResult;
  return 'PermissionResult(permission: ${_this.permission}, status: ${_this.status}, serviceEnabled: ${_this.serviceEnabled}, canRequest: ${_this.canRequest}, isRequired: ${_this.isRequired})';
}


}

/// @nodoc
abstract mixin class $PermissionResultCopyWith<$Res>  {
  factory $PermissionResultCopyWith(PermissionResult value, $Res Function(PermissionResult) _then) = _$PermissionResultCopyWithImpl;
@useResult
$Res call({
 Permission permission, PermissionStatus status, bool serviceEnabled, bool canRequest, bool isRequired
});




}
/// @nodoc
class _$PermissionResultCopyWithImpl<$Res>
    implements $PermissionResultCopyWith<$Res> {
  _$PermissionResultCopyWithImpl(this._self, this._then);

  final PermissionResult _self;
  final $Res Function(PermissionResult) _then;

/// Create a copy of PermissionResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? permission = null,Object? status = null,Object? serviceEnabled = null,Object? canRequest = null,Object? isRequired = null,}) {
  return _then(PermissionResult(
permission: null == permission ? _self.permission : permission // ignore: cast_nullable_to_non_nullable
as Permission,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as PermissionStatus,serviceEnabled: null == serviceEnabled ? _self.serviceEnabled : serviceEnabled // ignore: cast_nullable_to_non_nullable
as bool,canRequest: null == canRequest ? _self.canRequest : canRequest // ignore: cast_nullable_to_non_nullable
as bool,isRequired: null == isRequired ? _self.isRequired : isRequired // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PermissionResult].
extension PermissionResultPatterns on PermissionResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PermissionResult value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PermissionResult() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PermissionResult value)  $default,){
final _that = this;
switch (_that) {
case _PermissionResult():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PermissionResult value)?  $default,){
final _that = this;
switch (_that) {
case _PermissionResult() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Permission permission,  PermissionStatus status,  bool serviceEnabled,  bool canRequest,  bool isRequired)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PermissionResult() when $default != null:
return $default(_that.permission,_that.status,_that.serviceEnabled,_that.canRequest,_that.isRequired);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Permission permission,  PermissionStatus status,  bool serviceEnabled,  bool canRequest,  bool isRequired)  $default,) {final _that = this;
switch (_that) {
case _PermissionResult():
return $default(_that.permission,_that.status,_that.serviceEnabled,_that.canRequest,_that.isRequired);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Permission permission,  PermissionStatus status,  bool serviceEnabled,  bool canRequest,  bool isRequired)?  $default,) {final _that = this;
switch (_that) {
case _PermissionResult() when $default != null:
return $default(_that.permission,_that.status,_that.serviceEnabled,_that.canRequest,_that.isRequired);case _:
  return null;

}
}

}

/// @nodoc


class _PermissionResult extends PermissionResult {
  const _PermissionResult({required this.permission, required this.status, this.serviceEnabled = true, required this.canRequest, this.isRequired = true}): super._();
  

/// The permission being checked
@override final  Permission permission;
/// Current permission status from permission_handler
@override final  PermissionStatus status;
/// Whether the system service is enabled (Bluetooth on, Location services on)
/// Always true for iOS if permission granted
@override@JsonKey() final  bool serviceEnabled;
/// Whether the app can request this permission (not permanently denied)
@override final  bool canRequest;
/// Whether this permission is required for app functionality
@override@JsonKey() final  bool isRequired;

/// Create a copy of PermissionResult
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PermissionResultCopyWith<_PermissionResult> get copyWith => __$PermissionResultCopyWithImpl<_PermissionResult>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PermissionResult&&(identical(other.permission, permission) || other.permission == permission)&&(identical(other.status, status) || other.status == status)&&(identical(other.serviceEnabled, serviceEnabled) || other.serviceEnabled == serviceEnabled)&&(identical(other.canRequest, canRequest) || other.canRequest == canRequest)&&(identical(other.isRequired, isRequired) || other.isRequired == isRequired));
}


@override
int get hashCode {
    return Object.hash(runtimeType,permission,status,serviceEnabled,canRequest,isRequired);
}

@override
String toString() {
    return 'PermissionResult(permission: $permission, status: $status, serviceEnabled: $serviceEnabled, canRequest: $canRequest, isRequired: $isRequired)';
}


}

/// @nodoc
abstract mixin class _$PermissionResultCopyWith<$Res> implements $PermissionResultCopyWith<$Res> {
  factory _$PermissionResultCopyWith(_PermissionResult value, $Res Function(_PermissionResult) _then) = __$PermissionResultCopyWithImpl;
@override @useResult
$Res call({
 Permission permission, PermissionStatus status, bool serviceEnabled, bool canRequest, bool isRequired
});




}
/// @nodoc
class __$PermissionResultCopyWithImpl<$Res>
    implements _$PermissionResultCopyWith<$Res> {
  __$PermissionResultCopyWithImpl(this._self, this._then);

  final _PermissionResult _self;
  final $Res Function(_PermissionResult) _then;

/// Create a copy of PermissionResult
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? permission = null,Object? status = null,Object? serviceEnabled = null,Object? canRequest = null,Object? isRequired = null,}) {
  return _then(_PermissionResult(
permission: null == permission ? _self.permission : permission // ignore: cast_nullable_to_non_nullable
as Permission,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as PermissionStatus,serviceEnabled: null == serviceEnabled ? _self.serviceEnabled : serviceEnabled // ignore: cast_nullable_to_non_nullable
as bool,canRequest: null == canRequest ? _self.canRequest : canRequest // ignore: cast_nullable_to_non_nullable
as bool,isRequired: null == isRequired ? _self.isRequired : isRequired // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
