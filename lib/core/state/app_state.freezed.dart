// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$StartupAnalysisResult {

 bool get isAuthenticated; bool get hasPairedDevice; bool get hasAcceptedTerms; bool get hasPermissions; bool get hasSavedDeviceState; ServiceInitializationStrategy get strategy; String get analysisReason; List<String> get missingPermissions; Map<String, dynamic> get platformSpecificData;
/// Create a copy of StartupAnalysisResult
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StartupAnalysisResultCopyWith<StartupAnalysisResult> get copyWith => _$StartupAnalysisResultCopyWithImpl<StartupAnalysisResult>(this as StartupAnalysisResult, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as StartupAnalysisResult;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StartupAnalysisResult&&(identical(other.isAuthenticated, _this.isAuthenticated) || other.isAuthenticated == _this.isAuthenticated)&&(identical(other.hasPairedDevice, _this.hasPairedDevice) || other.hasPairedDevice == _this.hasPairedDevice)&&(identical(other.hasAcceptedTerms, _this.hasAcceptedTerms) || other.hasAcceptedTerms == _this.hasAcceptedTerms)&&(identical(other.hasPermissions, _this.hasPermissions) || other.hasPermissions == _this.hasPermissions)&&(identical(other.hasSavedDeviceState, _this.hasSavedDeviceState) || other.hasSavedDeviceState == _this.hasSavedDeviceState)&&(identical(other.strategy, _this.strategy) || other.strategy == _this.strategy)&&(identical(other.analysisReason, _this.analysisReason) || other.analysisReason == _this.analysisReason)&&const DeepCollectionEquality().equals(other.missingPermissions, _this.missingPermissions)&&const DeepCollectionEquality().equals(other.platformSpecificData, _this.platformSpecificData));
}


@override
int get hashCode {
  final _this = this as StartupAnalysisResult;
  return Object.hash(runtimeType,_this.isAuthenticated,_this.hasPairedDevice,_this.hasAcceptedTerms,_this.hasPermissions,_this.hasSavedDeviceState,_this.strategy,_this.analysisReason,const DeepCollectionEquality().hash(_this.missingPermissions),const DeepCollectionEquality().hash(_this.platformSpecificData));
}

@override
String toString() {
  final _this = this as StartupAnalysisResult;
  return 'StartupAnalysisResult(isAuthenticated: ${_this.isAuthenticated}, hasPairedDevice: ${_this.hasPairedDevice}, hasAcceptedTerms: ${_this.hasAcceptedTerms}, hasPermissions: ${_this.hasPermissions}, hasSavedDeviceState: ${_this.hasSavedDeviceState}, strategy: ${_this.strategy}, analysisReason: ${_this.analysisReason}, missingPermissions: ${_this.missingPermissions}, platformSpecificData: ${_this.platformSpecificData})';
}


}

/// @nodoc
abstract mixin class $StartupAnalysisResultCopyWith<$Res>  {
  factory $StartupAnalysisResultCopyWith(StartupAnalysisResult value, $Res Function(StartupAnalysisResult) _then) = _$StartupAnalysisResultCopyWithImpl;
@useResult
$Res call({
 bool isAuthenticated, bool hasPairedDevice, bool hasAcceptedTerms, bool hasPermissions, bool hasSavedDeviceState, ServiceInitializationStrategy strategy, String analysisReason, List<String> missingPermissions, Map<String, dynamic> platformSpecificData
});




}
/// @nodoc
class _$StartupAnalysisResultCopyWithImpl<$Res>
    implements $StartupAnalysisResultCopyWith<$Res> {
  _$StartupAnalysisResultCopyWithImpl(this._self, this._then);

  final StartupAnalysisResult _self;
  final $Res Function(StartupAnalysisResult) _then;

/// Create a copy of StartupAnalysisResult
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isAuthenticated = null,Object? hasPairedDevice = null,Object? hasAcceptedTerms = null,Object? hasPermissions = null,Object? hasSavedDeviceState = null,Object? strategy = null,Object? analysisReason = null,Object? missingPermissions = null,Object? platformSpecificData = null,}) {
  return _then(StartupAnalysisResult(
isAuthenticated: null == isAuthenticated ? _self.isAuthenticated : isAuthenticated // ignore: cast_nullable_to_non_nullable
as bool,hasPairedDevice: null == hasPairedDevice ? _self.hasPairedDevice : hasPairedDevice // ignore: cast_nullable_to_non_nullable
as bool,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,hasPermissions: null == hasPermissions ? _self.hasPermissions : hasPermissions // ignore: cast_nullable_to_non_nullable
as bool,hasSavedDeviceState: null == hasSavedDeviceState ? _self.hasSavedDeviceState : hasSavedDeviceState // ignore: cast_nullable_to_non_nullable
as bool,strategy: null == strategy ? _self.strategy : strategy // ignore: cast_nullable_to_non_nullable
as ServiceInitializationStrategy,analysisReason: null == analysisReason ? _self.analysisReason : analysisReason // ignore: cast_nullable_to_non_nullable
as String,missingPermissions: null == missingPermissions ? _self.missingPermissions : missingPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,platformSpecificData: null == platformSpecificData ? _self.platformSpecificData : platformSpecificData // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,
  ));
}

}


/// Adds pattern-matching-related methods to [StartupAnalysisResult].
extension StartupAnalysisResultPatterns on StartupAnalysisResult {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _StartupAnalysisResult value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _StartupAnalysisResult() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _StartupAnalysisResult value)  $default,){
final _that = this;
switch (_that) {
case _StartupAnalysisResult():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _StartupAnalysisResult value)?  $default,){
final _that = this;
switch (_that) {
case _StartupAnalysisResult() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isAuthenticated,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  ServiceInitializationStrategy strategy,  String analysisReason,  List<String> missingPermissions,  Map<String, dynamic> platformSpecificData)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _StartupAnalysisResult() when $default != null:
return $default(_that.isAuthenticated,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.strategy,_that.analysisReason,_that.missingPermissions,_that.platformSpecificData);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isAuthenticated,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  ServiceInitializationStrategy strategy,  String analysisReason,  List<String> missingPermissions,  Map<String, dynamic> platformSpecificData)  $default,) {final _that = this;
switch (_that) {
case _StartupAnalysisResult():
return $default(_that.isAuthenticated,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.strategy,_that.analysisReason,_that.missingPermissions,_that.platformSpecificData);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isAuthenticated,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  ServiceInitializationStrategy strategy,  String analysisReason,  List<String> missingPermissions,  Map<String, dynamic> platformSpecificData)?  $default,) {final _that = this;
switch (_that) {
case _StartupAnalysisResult() when $default != null:
return $default(_that.isAuthenticated,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.strategy,_that.analysisReason,_that.missingPermissions,_that.platformSpecificData);case _:
  return null;

}
}

}

/// @nodoc


class _StartupAnalysisResult implements StartupAnalysisResult {
  const _StartupAnalysisResult({required this.isAuthenticated, required this.hasPairedDevice, required this.hasAcceptedTerms, required this.hasPermissions, required this.hasSavedDeviceState, required this.strategy, required this.analysisReason,  List<String> missingPermissions = const <String>[],  Map<String, dynamic> platformSpecificData = const <String, dynamic>{}}): _missingPermissions = missingPermissions,_platformSpecificData = platformSpecificData;
  

@override final  bool isAuthenticated;
@override final  bool hasPairedDevice;
@override final  bool hasAcceptedTerms;
@override final  bool hasPermissions;
@override final  bool hasSavedDeviceState;
@override final  ServiceInitializationStrategy strategy;
@override final  String analysisReason;
 final  List<String> _missingPermissions;
@override@JsonKey() List<String> get missingPermissions {
  if (_missingPermissions is EqualUnmodifiableListView) return _missingPermissions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_missingPermissions);
}

 final  Map<String, dynamic> _platformSpecificData;
@override@JsonKey() Map<String, dynamic> get platformSpecificData {
  if (_platformSpecificData is EqualUnmodifiableMapView) return _platformSpecificData;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_platformSpecificData);
}


/// Create a copy of StartupAnalysisResult
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$StartupAnalysisResultCopyWith<_StartupAnalysisResult> get copyWith => __$StartupAnalysisResultCopyWithImpl<_StartupAnalysisResult>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _StartupAnalysisResult&&(identical(other.isAuthenticated, isAuthenticated) || other.isAuthenticated == isAuthenticated)&&(identical(other.hasPairedDevice, hasPairedDevice) || other.hasPairedDevice == hasPairedDevice)&&(identical(other.hasAcceptedTerms, hasAcceptedTerms) || other.hasAcceptedTerms == hasAcceptedTerms)&&(identical(other.hasPermissions, hasPermissions) || other.hasPermissions == hasPermissions)&&(identical(other.hasSavedDeviceState, hasSavedDeviceState) || other.hasSavedDeviceState == hasSavedDeviceState)&&(identical(other.strategy, strategy) || other.strategy == strategy)&&(identical(other.analysisReason, analysisReason) || other.analysisReason == analysisReason)&&const DeepCollectionEquality().equals(other.missingPermissions, _missingPermissions)&&const DeepCollectionEquality().equals(other.platformSpecificData, _platformSpecificData));
}


@override
int get hashCode {
    return Object.hash(runtimeType,isAuthenticated,hasPairedDevice,hasAcceptedTerms,hasPermissions,hasSavedDeviceState,strategy,analysisReason,const DeepCollectionEquality().hash(_missingPermissions),const DeepCollectionEquality().hash(_platformSpecificData));
}

@override
String toString() {
    return 'StartupAnalysisResult(isAuthenticated: $isAuthenticated, hasPairedDevice: $hasPairedDevice, hasAcceptedTerms: $hasAcceptedTerms, hasPermissions: $hasPermissions, hasSavedDeviceState: $hasSavedDeviceState, strategy: $strategy, analysisReason: $analysisReason, missingPermissions: $missingPermissions, platformSpecificData: $platformSpecificData)';
}


}

/// @nodoc
abstract mixin class _$StartupAnalysisResultCopyWith<$Res> implements $StartupAnalysisResultCopyWith<$Res> {
  factory _$StartupAnalysisResultCopyWith(_StartupAnalysisResult value, $Res Function(_StartupAnalysisResult) _then) = __$StartupAnalysisResultCopyWithImpl;
@override @useResult
$Res call({
 bool isAuthenticated, bool hasPairedDevice, bool hasAcceptedTerms, bool hasPermissions, bool hasSavedDeviceState, ServiceInitializationStrategy strategy, String analysisReason, List<String> missingPermissions, Map<String, dynamic> platformSpecificData
});




}
/// @nodoc
class __$StartupAnalysisResultCopyWithImpl<$Res>
    implements _$StartupAnalysisResultCopyWith<$Res> {
  __$StartupAnalysisResultCopyWithImpl(this._self, this._then);

  final _StartupAnalysisResult _self;
  final $Res Function(_StartupAnalysisResult) _then;

/// Create a copy of StartupAnalysisResult
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isAuthenticated = null,Object? hasPairedDevice = null,Object? hasAcceptedTerms = null,Object? hasPermissions = null,Object? hasSavedDeviceState = null,Object? strategy = null,Object? analysisReason = null,Object? missingPermissions = null,Object? platformSpecificData = null,}) {
  return _then(_StartupAnalysisResult(
isAuthenticated: null == isAuthenticated ? _self.isAuthenticated : isAuthenticated // ignore: cast_nullable_to_non_nullable
as bool,hasPairedDevice: null == hasPairedDevice ? _self.hasPairedDevice : hasPairedDevice // ignore: cast_nullable_to_non_nullable
as bool,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,hasPermissions: null == hasPermissions ? _self.hasPermissions : hasPermissions // ignore: cast_nullable_to_non_nullable
as bool,hasSavedDeviceState: null == hasSavedDeviceState ? _self.hasSavedDeviceState : hasSavedDeviceState // ignore: cast_nullable_to_non_nullable
as bool,strategy: null == strategy ? _self.strategy : strategy // ignore: cast_nullable_to_non_nullable
as ServiceInitializationStrategy,analysisReason: null == analysisReason ? _self.analysisReason : analysisReason // ignore: cast_nullable_to_non_nullable
as String,missingPermissions: null == missingPermissions ? _self._missingPermissions : missingPermissions // ignore: cast_nullable_to_non_nullable
as List<String>,platformSpecificData: null == platformSpecificData ? _self._platformSpecificData : platformSpecificData // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,
  ));
}


}

/// @nodoc
mixin _$StartupConfig {

 bool get initializeBluetooth; bool get initializeLocation; bool get initializeForegroundService; bool get initializeRestoration; bool get hasAuthenticatedUser; bool get hasPairedDevice; bool get hasAcceptedTerms; bool get hasPermissions; bool get hasSavedDeviceState; String get reason; ServiceInitializationStrategy get strategy;
/// Create a copy of StartupConfig
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StartupConfigCopyWith<StartupConfig> get copyWith => _$StartupConfigCopyWithImpl<StartupConfig>(this as StartupConfig, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as StartupConfig;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StartupConfig&&(identical(other.initializeBluetooth, _this.initializeBluetooth) || other.initializeBluetooth == _this.initializeBluetooth)&&(identical(other.initializeLocation, _this.initializeLocation) || other.initializeLocation == _this.initializeLocation)&&(identical(other.initializeForegroundService, _this.initializeForegroundService) || other.initializeForegroundService == _this.initializeForegroundService)&&(identical(other.initializeRestoration, _this.initializeRestoration) || other.initializeRestoration == _this.initializeRestoration)&&(identical(other.hasAuthenticatedUser, _this.hasAuthenticatedUser) || other.hasAuthenticatedUser == _this.hasAuthenticatedUser)&&(identical(other.hasPairedDevice, _this.hasPairedDevice) || other.hasPairedDevice == _this.hasPairedDevice)&&(identical(other.hasAcceptedTerms, _this.hasAcceptedTerms) || other.hasAcceptedTerms == _this.hasAcceptedTerms)&&(identical(other.hasPermissions, _this.hasPermissions) || other.hasPermissions == _this.hasPermissions)&&(identical(other.hasSavedDeviceState, _this.hasSavedDeviceState) || other.hasSavedDeviceState == _this.hasSavedDeviceState)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.strategy, _this.strategy) || other.strategy == _this.strategy));
}


@override
int get hashCode {
  final _this = this as StartupConfig;
  return Object.hash(runtimeType,_this.initializeBluetooth,_this.initializeLocation,_this.initializeForegroundService,_this.initializeRestoration,_this.hasAuthenticatedUser,_this.hasPairedDevice,_this.hasAcceptedTerms,_this.hasPermissions,_this.hasSavedDeviceState,_this.reason,_this.strategy);
}

@override
String toString() {
  final _this = this as StartupConfig;
  return 'StartupConfig(initializeBluetooth: ${_this.initializeBluetooth}, initializeLocation: ${_this.initializeLocation}, initializeForegroundService: ${_this.initializeForegroundService}, initializeRestoration: ${_this.initializeRestoration}, hasAuthenticatedUser: ${_this.hasAuthenticatedUser}, hasPairedDevice: ${_this.hasPairedDevice}, hasAcceptedTerms: ${_this.hasAcceptedTerms}, hasPermissions: ${_this.hasPermissions}, hasSavedDeviceState: ${_this.hasSavedDeviceState}, reason: ${_this.reason}, strategy: ${_this.strategy})';
}


}

/// @nodoc
abstract mixin class $StartupConfigCopyWith<$Res>  {
  factory $StartupConfigCopyWith(StartupConfig value, $Res Function(StartupConfig) _then) = _$StartupConfigCopyWithImpl;
@useResult
$Res call({
 bool initializeBluetooth, bool initializeLocation, bool initializeForegroundService, bool initializeRestoration, bool hasAuthenticatedUser, bool hasPairedDevice, bool hasAcceptedTerms, bool hasPermissions, bool hasSavedDeviceState, String reason, ServiceInitializationStrategy strategy
});




}
/// @nodoc
class _$StartupConfigCopyWithImpl<$Res>
    implements $StartupConfigCopyWith<$Res> {
  _$StartupConfigCopyWithImpl(this._self, this._then);

  final StartupConfig _self;
  final $Res Function(StartupConfig) _then;

/// Create a copy of StartupConfig
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? initializeBluetooth = null,Object? initializeLocation = null,Object? initializeForegroundService = null,Object? initializeRestoration = null,Object? hasAuthenticatedUser = null,Object? hasPairedDevice = null,Object? hasAcceptedTerms = null,Object? hasPermissions = null,Object? hasSavedDeviceState = null,Object? reason = null,Object? strategy = null,}) {
  return _then(StartupConfig(
initializeBluetooth: null == initializeBluetooth ? _self.initializeBluetooth : initializeBluetooth // ignore: cast_nullable_to_non_nullable
as bool,initializeLocation: null == initializeLocation ? _self.initializeLocation : initializeLocation // ignore: cast_nullable_to_non_nullable
as bool,initializeForegroundService: null == initializeForegroundService ? _self.initializeForegroundService : initializeForegroundService // ignore: cast_nullable_to_non_nullable
as bool,initializeRestoration: null == initializeRestoration ? _self.initializeRestoration : initializeRestoration // ignore: cast_nullable_to_non_nullable
as bool,hasAuthenticatedUser: null == hasAuthenticatedUser ? _self.hasAuthenticatedUser : hasAuthenticatedUser // ignore: cast_nullable_to_non_nullable
as bool,hasPairedDevice: null == hasPairedDevice ? _self.hasPairedDevice : hasPairedDevice // ignore: cast_nullable_to_non_nullable
as bool,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,hasPermissions: null == hasPermissions ? _self.hasPermissions : hasPermissions // ignore: cast_nullable_to_non_nullable
as bool,hasSavedDeviceState: null == hasSavedDeviceState ? _self.hasSavedDeviceState : hasSavedDeviceState // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,strategy: null == strategy ? _self.strategy : strategy // ignore: cast_nullable_to_non_nullable
as ServiceInitializationStrategy,
  ));
}

}


/// Adds pattern-matching-related methods to [StartupConfig].
extension StartupConfigPatterns on StartupConfig {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _StartupConfig value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _StartupConfig() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _StartupConfig value)  $default,){
final _that = this;
switch (_that) {
case _StartupConfig():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _StartupConfig value)?  $default,){
final _that = this;
switch (_that) {
case _StartupConfig() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool initializeBluetooth,  bool initializeLocation,  bool initializeForegroundService,  bool initializeRestoration,  bool hasAuthenticatedUser,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  String reason,  ServiceInitializationStrategy strategy)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _StartupConfig() when $default != null:
return $default(_that.initializeBluetooth,_that.initializeLocation,_that.initializeForegroundService,_that.initializeRestoration,_that.hasAuthenticatedUser,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.reason,_that.strategy);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool initializeBluetooth,  bool initializeLocation,  bool initializeForegroundService,  bool initializeRestoration,  bool hasAuthenticatedUser,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  String reason,  ServiceInitializationStrategy strategy)  $default,) {final _that = this;
switch (_that) {
case _StartupConfig():
return $default(_that.initializeBluetooth,_that.initializeLocation,_that.initializeForegroundService,_that.initializeRestoration,_that.hasAuthenticatedUser,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.reason,_that.strategy);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool initializeBluetooth,  bool initializeLocation,  bool initializeForegroundService,  bool initializeRestoration,  bool hasAuthenticatedUser,  bool hasPairedDevice,  bool hasAcceptedTerms,  bool hasPermissions,  bool hasSavedDeviceState,  String reason,  ServiceInitializationStrategy strategy)?  $default,) {final _that = this;
switch (_that) {
case _StartupConfig() when $default != null:
return $default(_that.initializeBluetooth,_that.initializeLocation,_that.initializeForegroundService,_that.initializeRestoration,_that.hasAuthenticatedUser,_that.hasPairedDevice,_that.hasAcceptedTerms,_that.hasPermissions,_that.hasSavedDeviceState,_that.reason,_that.strategy);case _:
  return null;

}
}

}

/// @nodoc


class _StartupConfig implements StartupConfig {
  const _StartupConfig({this.initializeBluetooth = false, this.initializeLocation = false, this.initializeForegroundService = false, this.initializeRestoration = false, this.hasAuthenticatedUser = false, this.hasPairedDevice = false, this.hasAcceptedTerms = false, this.hasPermissions = false, this.hasSavedDeviceState = false, this.reason = "", this.strategy = ServiceInitializationStrategy.minimalInitialization});
  

@override@JsonKey() final  bool initializeBluetooth;
@override@JsonKey() final  bool initializeLocation;
@override@JsonKey() final  bool initializeForegroundService;
@override@JsonKey() final  bool initializeRestoration;
@override@JsonKey() final  bool hasAuthenticatedUser;
@override@JsonKey() final  bool hasPairedDevice;
@override@JsonKey() final  bool hasAcceptedTerms;
@override@JsonKey() final  bool hasPermissions;
@override@JsonKey() final  bool hasSavedDeviceState;
@override@JsonKey() final  String reason;
@override@JsonKey() final  ServiceInitializationStrategy strategy;

/// Create a copy of StartupConfig
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$StartupConfigCopyWith<_StartupConfig> get copyWith => __$StartupConfigCopyWithImpl<_StartupConfig>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _StartupConfig&&(identical(other.initializeBluetooth, initializeBluetooth) || other.initializeBluetooth == initializeBluetooth)&&(identical(other.initializeLocation, initializeLocation) || other.initializeLocation == initializeLocation)&&(identical(other.initializeForegroundService, initializeForegroundService) || other.initializeForegroundService == initializeForegroundService)&&(identical(other.initializeRestoration, initializeRestoration) || other.initializeRestoration == initializeRestoration)&&(identical(other.hasAuthenticatedUser, hasAuthenticatedUser) || other.hasAuthenticatedUser == hasAuthenticatedUser)&&(identical(other.hasPairedDevice, hasPairedDevice) || other.hasPairedDevice == hasPairedDevice)&&(identical(other.hasAcceptedTerms, hasAcceptedTerms) || other.hasAcceptedTerms == hasAcceptedTerms)&&(identical(other.hasPermissions, hasPermissions) || other.hasPermissions == hasPermissions)&&(identical(other.hasSavedDeviceState, hasSavedDeviceState) || other.hasSavedDeviceState == hasSavedDeviceState)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.strategy, strategy) || other.strategy == strategy));
}


@override
int get hashCode {
    return Object.hash(runtimeType,initializeBluetooth,initializeLocation,initializeForegroundService,initializeRestoration,hasAuthenticatedUser,hasPairedDevice,hasAcceptedTerms,hasPermissions,hasSavedDeviceState,reason,strategy);
}

@override
String toString() {
    return 'StartupConfig(initializeBluetooth: $initializeBluetooth, initializeLocation: $initializeLocation, initializeForegroundService: $initializeForegroundService, initializeRestoration: $initializeRestoration, hasAuthenticatedUser: $hasAuthenticatedUser, hasPairedDevice: $hasPairedDevice, hasAcceptedTerms: $hasAcceptedTerms, hasPermissions: $hasPermissions, hasSavedDeviceState: $hasSavedDeviceState, reason: $reason, strategy: $strategy)';
}


}

/// @nodoc
abstract mixin class _$StartupConfigCopyWith<$Res> implements $StartupConfigCopyWith<$Res> {
  factory _$StartupConfigCopyWith(_StartupConfig value, $Res Function(_StartupConfig) _then) = __$StartupConfigCopyWithImpl;
@override @useResult
$Res call({
 bool initializeBluetooth, bool initializeLocation, bool initializeForegroundService, bool initializeRestoration, bool hasAuthenticatedUser, bool hasPairedDevice, bool hasAcceptedTerms, bool hasPermissions, bool hasSavedDeviceState, String reason, ServiceInitializationStrategy strategy
});




}
/// @nodoc
class __$StartupConfigCopyWithImpl<$Res>
    implements _$StartupConfigCopyWith<$Res> {
  __$StartupConfigCopyWithImpl(this._self, this._then);

  final _StartupConfig _self;
  final $Res Function(_StartupConfig) _then;

/// Create a copy of StartupConfig
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? initializeBluetooth = null,Object? initializeLocation = null,Object? initializeForegroundService = null,Object? initializeRestoration = null,Object? hasAuthenticatedUser = null,Object? hasPairedDevice = null,Object? hasAcceptedTerms = null,Object? hasPermissions = null,Object? hasSavedDeviceState = null,Object? reason = null,Object? strategy = null,}) {
  return _then(_StartupConfig(
initializeBluetooth: null == initializeBluetooth ? _self.initializeBluetooth : initializeBluetooth // ignore: cast_nullable_to_non_nullable
as bool,initializeLocation: null == initializeLocation ? _self.initializeLocation : initializeLocation // ignore: cast_nullable_to_non_nullable
as bool,initializeForegroundService: null == initializeForegroundService ? _self.initializeForegroundService : initializeForegroundService // ignore: cast_nullable_to_non_nullable
as bool,initializeRestoration: null == initializeRestoration ? _self.initializeRestoration : initializeRestoration // ignore: cast_nullable_to_non_nullable
as bool,hasAuthenticatedUser: null == hasAuthenticatedUser ? _self.hasAuthenticatedUser : hasAuthenticatedUser // ignore: cast_nullable_to_non_nullable
as bool,hasPairedDevice: null == hasPairedDevice ? _self.hasPairedDevice : hasPairedDevice // ignore: cast_nullable_to_non_nullable
as bool,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,hasPermissions: null == hasPermissions ? _self.hasPermissions : hasPermissions // ignore: cast_nullable_to_non_nullable
as bool,hasSavedDeviceState: null == hasSavedDeviceState ? _self.hasSavedDeviceState : hasSavedDeviceState // ignore: cast_nullable_to_non_nullable
as bool,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,strategy: null == strategy ? _self.strategy : strategy // ignore: cast_nullable_to_non_nullable
as ServiceInitializationStrategy,
  ));
}


}

/// @nodoc
mixin _$StartupState {

 StartupConfig get config; bool get isAnalyzing; bool get servicesReady; List<String> get initializedServices; List<String> get deferredServices; List<String> get failedServices; String? get error; Map<String, String> get serviceErrors;
/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StartupStateCopyWith<StartupState> get copyWith => _$StartupStateCopyWithImpl<StartupState>(this as StartupState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as StartupState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is StartupState&&(identical(other.config, _this.config) || other.config == _this.config)&&(identical(other.isAnalyzing, _this.isAnalyzing) || other.isAnalyzing == _this.isAnalyzing)&&(identical(other.servicesReady, _this.servicesReady) || other.servicesReady == _this.servicesReady)&&const DeepCollectionEquality().equals(other.initializedServices, _this.initializedServices)&&const DeepCollectionEquality().equals(other.deferredServices, _this.deferredServices)&&const DeepCollectionEquality().equals(other.failedServices, _this.failedServices)&&(identical(other.error, _this.error) || other.error == _this.error)&&const DeepCollectionEquality().equals(other.serviceErrors, _this.serviceErrors));
}


@override
int get hashCode {
  final _this = this as StartupState;
  return Object.hash(runtimeType,_this.config,_this.isAnalyzing,_this.servicesReady,const DeepCollectionEquality().hash(_this.initializedServices),const DeepCollectionEquality().hash(_this.deferredServices),const DeepCollectionEquality().hash(_this.failedServices),_this.error,const DeepCollectionEquality().hash(_this.serviceErrors));
}

@override
String toString() {
  final _this = this as StartupState;
  return 'StartupState(config: ${_this.config}, isAnalyzing: ${_this.isAnalyzing}, servicesReady: ${_this.servicesReady}, initializedServices: ${_this.initializedServices}, deferredServices: ${_this.deferredServices}, failedServices: ${_this.failedServices}, error: ${_this.error}, serviceErrors: ${_this.serviceErrors})';
}


}

/// @nodoc
abstract mixin class $StartupStateCopyWith<$Res>  {
  factory $StartupStateCopyWith(StartupState value, $Res Function(StartupState) _then) = _$StartupStateCopyWithImpl;
@useResult
$Res call({
 StartupConfig config, bool isAnalyzing, bool servicesReady, List<String> initializedServices, List<String> deferredServices, List<String> failedServices, String? error, Map<String, String> serviceErrors
});


$StartupConfigCopyWith<$Res> get config;

}
/// @nodoc
class _$StartupStateCopyWithImpl<$Res>
    implements $StartupStateCopyWith<$Res> {
  _$StartupStateCopyWithImpl(this._self, this._then);

  final StartupState _self;
  final $Res Function(StartupState) _then;

/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? config = null,Object? isAnalyzing = null,Object? servicesReady = null,Object? initializedServices = null,Object? deferredServices = null,Object? failedServices = null,Object? error = freezed,Object? serviceErrors = null,}) {
  return _then(StartupState(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as StartupConfig,isAnalyzing: null == isAnalyzing ? _self.isAnalyzing : isAnalyzing // ignore: cast_nullable_to_non_nullable
as bool,servicesReady: null == servicesReady ? _self.servicesReady : servicesReady // ignore: cast_nullable_to_non_nullable
as bool,initializedServices: null == initializedServices ? _self.initializedServices : initializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,deferredServices: null == deferredServices ? _self.deferredServices : deferredServices // ignore: cast_nullable_to_non_nullable
as List<String>,failedServices: null == failedServices ? _self.failedServices : failedServices // ignore: cast_nullable_to_non_nullable
as List<String>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,serviceErrors: null == serviceErrors ? _self.serviceErrors : serviceErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,
  ));
}
/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StartupConfigCopyWith<$Res> get config {
  
  return $StartupConfigCopyWith<$Res>(_self.config, (value) {
    return _then(_self.copyWith(config: value));
  });
}
}


/// Adds pattern-matching-related methods to [StartupState].
extension StartupStatePatterns on StartupState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _StartupState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _StartupState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _StartupState value)  $default,){
final _that = this;
switch (_that) {
case _StartupState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _StartupState value)?  $default,){
final _that = this;
switch (_that) {
case _StartupState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( StartupConfig config,  bool isAnalyzing,  bool servicesReady,  List<String> initializedServices,  List<String> deferredServices,  List<String> failedServices,  String? error,  Map<String, String> serviceErrors)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _StartupState() when $default != null:
return $default(_that.config,_that.isAnalyzing,_that.servicesReady,_that.initializedServices,_that.deferredServices,_that.failedServices,_that.error,_that.serviceErrors);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( StartupConfig config,  bool isAnalyzing,  bool servicesReady,  List<String> initializedServices,  List<String> deferredServices,  List<String> failedServices,  String? error,  Map<String, String> serviceErrors)  $default,) {final _that = this;
switch (_that) {
case _StartupState():
return $default(_that.config,_that.isAnalyzing,_that.servicesReady,_that.initializedServices,_that.deferredServices,_that.failedServices,_that.error,_that.serviceErrors);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( StartupConfig config,  bool isAnalyzing,  bool servicesReady,  List<String> initializedServices,  List<String> deferredServices,  List<String> failedServices,  String? error,  Map<String, String> serviceErrors)?  $default,) {final _that = this;
switch (_that) {
case _StartupState() when $default != null:
return $default(_that.config,_that.isAnalyzing,_that.servicesReady,_that.initializedServices,_that.deferredServices,_that.failedServices,_that.error,_that.serviceErrors);case _:
  return null;

}
}

}

/// @nodoc


class _StartupState implements StartupState {
  const _StartupState({this.config = const StartupConfig(), this.isAnalyzing = false, this.servicesReady = false,  List<String> initializedServices = const [],  List<String> deferredServices = const [],  List<String> failedServices = const [], this.error = null,  Map<String, String> serviceErrors = const <String, String>{}}): _initializedServices = initializedServices,_deferredServices = deferredServices,_failedServices = failedServices,_serviceErrors = serviceErrors;
  

@override@JsonKey() final  StartupConfig config;
@override@JsonKey() final  bool isAnalyzing;
@override@JsonKey() final  bool servicesReady;
 final  List<String> _initializedServices;
@override@JsonKey() List<String> get initializedServices {
  if (_initializedServices is EqualUnmodifiableListView) return _initializedServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_initializedServices);
}

 final  List<String> _deferredServices;
@override@JsonKey() List<String> get deferredServices {
  if (_deferredServices is EqualUnmodifiableListView) return _deferredServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_deferredServices);
}

 final  List<String> _failedServices;
@override@JsonKey() List<String> get failedServices {
  if (_failedServices is EqualUnmodifiableListView) return _failedServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_failedServices);
}

@override@JsonKey() final  String? error;
 final  Map<String, String> _serviceErrors;
@override@JsonKey() Map<String, String> get serviceErrors {
  if (_serviceErrors is EqualUnmodifiableMapView) return _serviceErrors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_serviceErrors);
}


/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$StartupStateCopyWith<_StartupState> get copyWith => __$StartupStateCopyWithImpl<_StartupState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _StartupState&&(identical(other.config, config) || other.config == config)&&(identical(other.isAnalyzing, isAnalyzing) || other.isAnalyzing == isAnalyzing)&&(identical(other.servicesReady, servicesReady) || other.servicesReady == servicesReady)&&const DeepCollectionEquality().equals(other.initializedServices, _initializedServices)&&const DeepCollectionEquality().equals(other.deferredServices, _deferredServices)&&const DeepCollectionEquality().equals(other.failedServices, _failedServices)&&(identical(other.error, error) || other.error == error)&&const DeepCollectionEquality().equals(other.serviceErrors, _serviceErrors));
}


@override
int get hashCode {
    return Object.hash(runtimeType,config,isAnalyzing,servicesReady,const DeepCollectionEquality().hash(_initializedServices),const DeepCollectionEquality().hash(_deferredServices),const DeepCollectionEquality().hash(_failedServices),error,const DeepCollectionEquality().hash(_serviceErrors));
}

@override
String toString() {
    return 'StartupState(config: $config, isAnalyzing: $isAnalyzing, servicesReady: $servicesReady, initializedServices: $initializedServices, deferredServices: $deferredServices, failedServices: $failedServices, error: $error, serviceErrors: $serviceErrors)';
}


}

/// @nodoc
abstract mixin class _$StartupStateCopyWith<$Res> implements $StartupStateCopyWith<$Res> {
  factory _$StartupStateCopyWith(_StartupState value, $Res Function(_StartupState) _then) = __$StartupStateCopyWithImpl;
@override @useResult
$Res call({
 StartupConfig config, bool isAnalyzing, bool servicesReady, List<String> initializedServices, List<String> deferredServices, List<String> failedServices, String? error, Map<String, String> serviceErrors
});


@override $StartupConfigCopyWith<$Res> get config;

}
/// @nodoc
class __$StartupStateCopyWithImpl<$Res>
    implements _$StartupStateCopyWith<$Res> {
  __$StartupStateCopyWithImpl(this._self, this._then);

  final _StartupState _self;
  final $Res Function(_StartupState) _then;

/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? config = null,Object? isAnalyzing = null,Object? servicesReady = null,Object? initializedServices = null,Object? deferredServices = null,Object? failedServices = null,Object? error = freezed,Object? serviceErrors = null,}) {
  return _then(_StartupState(
config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as StartupConfig,isAnalyzing: null == isAnalyzing ? _self.isAnalyzing : isAnalyzing // ignore: cast_nullable_to_non_nullable
as bool,servicesReady: null == servicesReady ? _self.servicesReady : servicesReady // ignore: cast_nullable_to_non_nullable
as bool,initializedServices: null == initializedServices ? _self._initializedServices : initializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,deferredServices: null == deferredServices ? _self._deferredServices : deferredServices // ignore: cast_nullable_to_non_nullable
as List<String>,failedServices: null == failedServices ? _self._failedServices : failedServices // ignore: cast_nullable_to_non_nullable
as List<String>,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,serviceErrors: null == serviceErrors ? _self._serviceErrors : serviceErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,
  ));
}

/// Create a copy of StartupState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StartupConfigCopyWith<$Res> get config {
  
  return $StartupConfigCopyWith<$Res>(_self.config, (value) {
    return _then(_self.copyWith(config: value));
  });
}
}

/// @nodoc
mixin _$AppState {

/// Current authentication status of the user
 AppAuthStatus get authStatus;/// Unique identifier for the authenticated user
 String? get userId;/// Merged user data from the Django API profile
 NoaUser? get currentUser;/// Whether the user has accepted terms and conditions
 bool get hasAcceptedTerms;/// Whether authentication operations are currently loading
 bool get isAuthLoading;/// Current authentication-related error message
 String? get authError;/// Current onboarding page index (0-3: welcome, terms, tutorial, permissions)
 int get currentOnboardingPage;/// Map of granted permissions (key: permission name, value: granted status)
 Map<String, bool> get grantedPermissions;/// Whether onboarding operations are currently loading
 bool get isOnboardingLoading;/// Current bottom navigation index
 int get navigationIndex;/// Current route path
 String get currentRoute;/// Whether a navigation operation is in progress
 bool get isNavigating;/// Current Bluetooth connection status
 AppBluetoothStatus get bluetoothStatus;/// Name of the currently connected Bluetooth device
 String? get connectedDeviceName;/// Whether Bluetooth is available on this device
 bool get isBluetoothAvailable;/// Current upload progress (0.0 to 1.0)
 double get uploadProgress;/// Overall initialization status of app services
 AppServiceStatus get serviceStatus;/// List of services that have been successfully initialized
 List<String> get initializedServices;/// List of services that are pending initialization
 List<String> get pendingServices;/// Whether notifications are enabled
 bool get notificationsEnabled;/// Whether friends can see your live location (default on).
/// Location uploads continue either way; backend enforces visibility.
 bool get locationEnabled;/// Game features on / off (profile `gameMode`).
 bool get gameMode;/// Current language code (e.g., 'en', 'es')
 String get languageCode;/// Whether the device has an active network connection
 bool get hasNetworkConnection;/// Whether the app is currently in the foreground
 bool get isForeground;/// Whether the app is running in debug mode
 bool get isInDebugMode;/// Global application error message
 String? get globalError;/// Field-specific validation errors (key: field name, value: error message)
 Map<String, String> get fieldErrors;/// Current startup configuration
 StartupConfig get startupConfig;/// Whether startup analysis is currently in progress
 bool get isStartupAnalyzing;/// Whether startup services are ready
 bool get startupServicesReady;/// List of startup services that have been initialized
 List<String> get startupInitializedServices;/// List of startup services that were deferred
 List<String> get startupDeferredServices;/// List of startup services that failed to initialize
 List<String> get startupFailedServices;/// Startup-related error messages
 Map<String, String> get startupServiceErrors;/// Whether the app has completed its startup sequence
 bool get hasCompletedStartup;/// Whether remote user preferences are currently loading
 bool get isLoadingRemotePrefs;/// Whether remote user preferences have been successfully loaded
 bool get remotePrefsLoaded;/// Startup progress percentage (0.0 to 1.0)
 double get startupProgress;
/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppStateCopyWith<AppState> get copyWith => _$AppStateCopyWithImpl<AppState>(this as AppState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AppState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppState&&(identical(other.authStatus, _this.authStatus) || other.authStatus == _this.authStatus)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.currentUser, _this.currentUser) || other.currentUser == _this.currentUser)&&(identical(other.hasAcceptedTerms, _this.hasAcceptedTerms) || other.hasAcceptedTerms == _this.hasAcceptedTerms)&&(identical(other.isAuthLoading, _this.isAuthLoading) || other.isAuthLoading == _this.isAuthLoading)&&(identical(other.authError, _this.authError) || other.authError == _this.authError)&&(identical(other.currentOnboardingPage, _this.currentOnboardingPage) || other.currentOnboardingPage == _this.currentOnboardingPage)&&const DeepCollectionEquality().equals(other.grantedPermissions, _this.grantedPermissions)&&(identical(other.isOnboardingLoading, _this.isOnboardingLoading) || other.isOnboardingLoading == _this.isOnboardingLoading)&&(identical(other.navigationIndex, _this.navigationIndex) || other.navigationIndex == _this.navigationIndex)&&(identical(other.currentRoute, _this.currentRoute) || other.currentRoute == _this.currentRoute)&&(identical(other.isNavigating, _this.isNavigating) || other.isNavigating == _this.isNavigating)&&(identical(other.bluetoothStatus, _this.bluetoothStatus) || other.bluetoothStatus == _this.bluetoothStatus)&&(identical(other.connectedDeviceName, _this.connectedDeviceName) || other.connectedDeviceName == _this.connectedDeviceName)&&(identical(other.isBluetoothAvailable, _this.isBluetoothAvailable) || other.isBluetoothAvailable == _this.isBluetoothAvailable)&&(identical(other.uploadProgress, _this.uploadProgress) || other.uploadProgress == _this.uploadProgress)&&(identical(other.serviceStatus, _this.serviceStatus) || other.serviceStatus == _this.serviceStatus)&&const DeepCollectionEquality().equals(other.initializedServices, _this.initializedServices)&&const DeepCollectionEquality().equals(other.pendingServices, _this.pendingServices)&&(identical(other.notificationsEnabled, _this.notificationsEnabled) || other.notificationsEnabled == _this.notificationsEnabled)&&(identical(other.locationEnabled, _this.locationEnabled) || other.locationEnabled == _this.locationEnabled)&&(identical(other.gameMode, _this.gameMode) || other.gameMode == _this.gameMode)&&(identical(other.languageCode, _this.languageCode) || other.languageCode == _this.languageCode)&&(identical(other.hasNetworkConnection, _this.hasNetworkConnection) || other.hasNetworkConnection == _this.hasNetworkConnection)&&(identical(other.isForeground, _this.isForeground) || other.isForeground == _this.isForeground)&&(identical(other.isInDebugMode, _this.isInDebugMode) || other.isInDebugMode == _this.isInDebugMode)&&(identical(other.globalError, _this.globalError) || other.globalError == _this.globalError)&&const DeepCollectionEquality().equals(other.fieldErrors, _this.fieldErrors)&&(identical(other.startupConfig, _this.startupConfig) || other.startupConfig == _this.startupConfig)&&(identical(other.isStartupAnalyzing, _this.isStartupAnalyzing) || other.isStartupAnalyzing == _this.isStartupAnalyzing)&&(identical(other.startupServicesReady, _this.startupServicesReady) || other.startupServicesReady == _this.startupServicesReady)&&const DeepCollectionEquality().equals(other.startupInitializedServices, _this.startupInitializedServices)&&const DeepCollectionEquality().equals(other.startupDeferredServices, _this.startupDeferredServices)&&const DeepCollectionEquality().equals(other.startupFailedServices, _this.startupFailedServices)&&const DeepCollectionEquality().equals(other.startupServiceErrors, _this.startupServiceErrors)&&(identical(other.hasCompletedStartup, _this.hasCompletedStartup) || other.hasCompletedStartup == _this.hasCompletedStartup)&&(identical(other.isLoadingRemotePrefs, _this.isLoadingRemotePrefs) || other.isLoadingRemotePrefs == _this.isLoadingRemotePrefs)&&(identical(other.remotePrefsLoaded, _this.remotePrefsLoaded) || other.remotePrefsLoaded == _this.remotePrefsLoaded)&&(identical(other.startupProgress, _this.startupProgress) || other.startupProgress == _this.startupProgress));
}


@override
int get hashCode {
  final _this = this as AppState;
  return Object.hashAll([runtimeType,_this.authStatus,_this.userId,_this.currentUser,_this.hasAcceptedTerms,_this.isAuthLoading,_this.authError,_this.currentOnboardingPage,const DeepCollectionEquality().hash(_this.grantedPermissions),_this.isOnboardingLoading,_this.navigationIndex,_this.currentRoute,_this.isNavigating,_this.bluetoothStatus,_this.connectedDeviceName,_this.isBluetoothAvailable,_this.uploadProgress,_this.serviceStatus,const DeepCollectionEquality().hash(_this.initializedServices),const DeepCollectionEquality().hash(_this.pendingServices),_this.notificationsEnabled,_this.locationEnabled,_this.gameMode,_this.languageCode,_this.hasNetworkConnection,_this.isForeground,_this.isInDebugMode,_this.globalError,const DeepCollectionEquality().hash(_this.fieldErrors),_this.startupConfig,_this.isStartupAnalyzing,_this.startupServicesReady,const DeepCollectionEquality().hash(_this.startupInitializedServices),const DeepCollectionEquality().hash(_this.startupDeferredServices),const DeepCollectionEquality().hash(_this.startupFailedServices),const DeepCollectionEquality().hash(_this.startupServiceErrors),_this.hasCompletedStartup,_this.isLoadingRemotePrefs,_this.remotePrefsLoaded,_this.startupProgress]);
}

@override
String toString() {
  final _this = this as AppState;
  return 'AppState(authStatus: ${_this.authStatus}, userId: ${_this.userId}, currentUser: ${_this.currentUser}, hasAcceptedTerms: ${_this.hasAcceptedTerms}, isAuthLoading: ${_this.isAuthLoading}, authError: ${_this.authError}, currentOnboardingPage: ${_this.currentOnboardingPage}, grantedPermissions: ${_this.grantedPermissions}, isOnboardingLoading: ${_this.isOnboardingLoading}, navigationIndex: ${_this.navigationIndex}, currentRoute: ${_this.currentRoute}, isNavigating: ${_this.isNavigating}, bluetoothStatus: ${_this.bluetoothStatus}, connectedDeviceName: ${_this.connectedDeviceName}, isBluetoothAvailable: ${_this.isBluetoothAvailable}, uploadProgress: ${_this.uploadProgress}, serviceStatus: ${_this.serviceStatus}, initializedServices: ${_this.initializedServices}, pendingServices: ${_this.pendingServices}, notificationsEnabled: ${_this.notificationsEnabled}, locationEnabled: ${_this.locationEnabled}, gameMode: ${_this.gameMode}, languageCode: ${_this.languageCode}, hasNetworkConnection: ${_this.hasNetworkConnection}, isForeground: ${_this.isForeground}, isInDebugMode: ${_this.isInDebugMode}, globalError: ${_this.globalError}, fieldErrors: ${_this.fieldErrors}, startupConfig: ${_this.startupConfig}, isStartupAnalyzing: ${_this.isStartupAnalyzing}, startupServicesReady: ${_this.startupServicesReady}, startupInitializedServices: ${_this.startupInitializedServices}, startupDeferredServices: ${_this.startupDeferredServices}, startupFailedServices: ${_this.startupFailedServices}, startupServiceErrors: ${_this.startupServiceErrors}, hasCompletedStartup: ${_this.hasCompletedStartup}, isLoadingRemotePrefs: ${_this.isLoadingRemotePrefs}, remotePrefsLoaded: ${_this.remotePrefsLoaded}, startupProgress: ${_this.startupProgress})';
}


}

/// @nodoc
abstract mixin class $AppStateCopyWith<$Res>  {
  factory $AppStateCopyWith(AppState value, $Res Function(AppState) _then) = _$AppStateCopyWithImpl;
@useResult
$Res call({
 AppAuthStatus authStatus, String? userId, NoaUser? currentUser, bool hasAcceptedTerms, bool isAuthLoading, String? authError, int currentOnboardingPage, Map<String, bool> grantedPermissions, bool isOnboardingLoading, int navigationIndex, String currentRoute, bool isNavigating, AppBluetoothStatus bluetoothStatus, String? connectedDeviceName, bool isBluetoothAvailable, double uploadProgress, AppServiceStatus serviceStatus, List<String> initializedServices, List<String> pendingServices, bool notificationsEnabled, bool locationEnabled, bool gameMode, String languageCode, bool hasNetworkConnection, bool isForeground, bool isInDebugMode, String? globalError, Map<String, String> fieldErrors, StartupConfig startupConfig, bool isStartupAnalyzing, bool startupServicesReady, List<String> startupInitializedServices, List<String> startupDeferredServices, List<String> startupFailedServices, Map<String, String> startupServiceErrors, bool hasCompletedStartup, bool isLoadingRemotePrefs, bool remotePrefsLoaded, double startupProgress
});


$StartupConfigCopyWith<$Res> get startupConfig;

}
/// @nodoc
class _$AppStateCopyWithImpl<$Res>
    implements $AppStateCopyWith<$Res> {
  _$AppStateCopyWithImpl(this._self, this._then);

  final AppState _self;
  final $Res Function(AppState) _then;

/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? authStatus = null,Object? userId = freezed,Object? currentUser = freezed,Object? hasAcceptedTerms = null,Object? isAuthLoading = null,Object? authError = freezed,Object? currentOnboardingPage = null,Object? grantedPermissions = null,Object? isOnboardingLoading = null,Object? navigationIndex = null,Object? currentRoute = null,Object? isNavigating = null,Object? bluetoothStatus = null,Object? connectedDeviceName = freezed,Object? isBluetoothAvailable = null,Object? uploadProgress = null,Object? serviceStatus = null,Object? initializedServices = null,Object? pendingServices = null,Object? notificationsEnabled = null,Object? locationEnabled = null,Object? gameMode = null,Object? languageCode = null,Object? hasNetworkConnection = null,Object? isForeground = null,Object? isInDebugMode = null,Object? globalError = freezed,Object? fieldErrors = null,Object? startupConfig = null,Object? isStartupAnalyzing = null,Object? startupServicesReady = null,Object? startupInitializedServices = null,Object? startupDeferredServices = null,Object? startupFailedServices = null,Object? startupServiceErrors = null,Object? hasCompletedStartup = null,Object? isLoadingRemotePrefs = null,Object? remotePrefsLoaded = null,Object? startupProgress = null,}) {
  return _then(AppState(
authStatus: null == authStatus ? _self.authStatus : authStatus // ignore: cast_nullable_to_non_nullable
as AppAuthStatus,userId: freezed == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String?,currentUser: freezed == currentUser ? _self.currentUser : currentUser // ignore: cast_nullable_to_non_nullable
as NoaUser?,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,isAuthLoading: null == isAuthLoading ? _self.isAuthLoading : isAuthLoading // ignore: cast_nullable_to_non_nullable
as bool,authError: freezed == authError ? _self.authError : authError // ignore: cast_nullable_to_non_nullable
as String?,currentOnboardingPage: null == currentOnboardingPage ? _self.currentOnboardingPage : currentOnboardingPage // ignore: cast_nullable_to_non_nullable
as int,grantedPermissions: null == grantedPermissions ? _self.grantedPermissions : grantedPermissions // ignore: cast_nullable_to_non_nullable
as Map<String, bool>,isOnboardingLoading: null == isOnboardingLoading ? _self.isOnboardingLoading : isOnboardingLoading // ignore: cast_nullable_to_non_nullable
as bool,navigationIndex: null == navigationIndex ? _self.navigationIndex : navigationIndex // ignore: cast_nullable_to_non_nullable
as int,currentRoute: null == currentRoute ? _self.currentRoute : currentRoute // ignore: cast_nullable_to_non_nullable
as String,isNavigating: null == isNavigating ? _self.isNavigating : isNavigating // ignore: cast_nullable_to_non_nullable
as bool,bluetoothStatus: null == bluetoothStatus ? _self.bluetoothStatus : bluetoothStatus // ignore: cast_nullable_to_non_nullable
as AppBluetoothStatus,connectedDeviceName: freezed == connectedDeviceName ? _self.connectedDeviceName : connectedDeviceName // ignore: cast_nullable_to_non_nullable
as String?,isBluetoothAvailable: null == isBluetoothAvailable ? _self.isBluetoothAvailable : isBluetoothAvailable // ignore: cast_nullable_to_non_nullable
as bool,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,serviceStatus: null == serviceStatus ? _self.serviceStatus : serviceStatus // ignore: cast_nullable_to_non_nullable
as AppServiceStatus,initializedServices: null == initializedServices ? _self.initializedServices : initializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,pendingServices: null == pendingServices ? _self.pendingServices : pendingServices // ignore: cast_nullable_to_non_nullable
as List<String>,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,locationEnabled: null == locationEnabled ? _self.locationEnabled : locationEnabled // ignore: cast_nullable_to_non_nullable
as bool,gameMode: null == gameMode ? _self.gameMode : gameMode // ignore: cast_nullable_to_non_nullable
as bool,languageCode: null == languageCode ? _self.languageCode : languageCode // ignore: cast_nullable_to_non_nullable
as String,hasNetworkConnection: null == hasNetworkConnection ? _self.hasNetworkConnection : hasNetworkConnection // ignore: cast_nullable_to_non_nullable
as bool,isForeground: null == isForeground ? _self.isForeground : isForeground // ignore: cast_nullable_to_non_nullable
as bool,isInDebugMode: null == isInDebugMode ? _self.isInDebugMode : isInDebugMode // ignore: cast_nullable_to_non_nullable
as bool,globalError: freezed == globalError ? _self.globalError : globalError // ignore: cast_nullable_to_non_nullable
as String?,fieldErrors: null == fieldErrors ? _self.fieldErrors : fieldErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,startupConfig: null == startupConfig ? _self.startupConfig : startupConfig // ignore: cast_nullable_to_non_nullable
as StartupConfig,isStartupAnalyzing: null == isStartupAnalyzing ? _self.isStartupAnalyzing : isStartupAnalyzing // ignore: cast_nullable_to_non_nullable
as bool,startupServicesReady: null == startupServicesReady ? _self.startupServicesReady : startupServicesReady // ignore: cast_nullable_to_non_nullable
as bool,startupInitializedServices: null == startupInitializedServices ? _self.startupInitializedServices : startupInitializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupDeferredServices: null == startupDeferredServices ? _self.startupDeferredServices : startupDeferredServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupFailedServices: null == startupFailedServices ? _self.startupFailedServices : startupFailedServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupServiceErrors: null == startupServiceErrors ? _self.startupServiceErrors : startupServiceErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,hasCompletedStartup: null == hasCompletedStartup ? _self.hasCompletedStartup : hasCompletedStartup // ignore: cast_nullable_to_non_nullable
as bool,isLoadingRemotePrefs: null == isLoadingRemotePrefs ? _self.isLoadingRemotePrefs : isLoadingRemotePrefs // ignore: cast_nullable_to_non_nullable
as bool,remotePrefsLoaded: null == remotePrefsLoaded ? _self.remotePrefsLoaded : remotePrefsLoaded // ignore: cast_nullable_to_non_nullable
as bool,startupProgress: null == startupProgress ? _self.startupProgress : startupProgress // ignore: cast_nullable_to_non_nullable
as double,
  ));
}
/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StartupConfigCopyWith<$Res> get startupConfig {
  
  return $StartupConfigCopyWith<$Res>(_self.startupConfig, (value) {
    return _then(_self.copyWith(startupConfig: value));
  });
}
}


/// Adds pattern-matching-related methods to [AppState].
extension AppStatePatterns on AppState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppState value)  $default,){
final _that = this;
switch (_that) {
case _AppState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppState value)?  $default,){
final _that = this;
switch (_that) {
case _AppState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AppAuthStatus authStatus,  String? userId,  NoaUser? currentUser,  bool hasAcceptedTerms,  bool isAuthLoading,  String? authError,  int currentOnboardingPage,  Map<String, bool> grantedPermissions,  bool isOnboardingLoading,  int navigationIndex,  String currentRoute,  bool isNavigating,  AppBluetoothStatus bluetoothStatus,  String? connectedDeviceName,  bool isBluetoothAvailable,  double uploadProgress,  AppServiceStatus serviceStatus,  List<String> initializedServices,  List<String> pendingServices,  bool notificationsEnabled,  bool locationEnabled,  bool gameMode,  String languageCode,  bool hasNetworkConnection,  bool isForeground,  bool isInDebugMode,  String? globalError,  Map<String, String> fieldErrors,  StartupConfig startupConfig,  bool isStartupAnalyzing,  bool startupServicesReady,  List<String> startupInitializedServices,  List<String> startupDeferredServices,  List<String> startupFailedServices,  Map<String, String> startupServiceErrors,  bool hasCompletedStartup,  bool isLoadingRemotePrefs,  bool remotePrefsLoaded,  double startupProgress)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppState() when $default != null:
return $default(_that.authStatus,_that.userId,_that.currentUser,_that.hasAcceptedTerms,_that.isAuthLoading,_that.authError,_that.currentOnboardingPage,_that.grantedPermissions,_that.isOnboardingLoading,_that.navigationIndex,_that.currentRoute,_that.isNavigating,_that.bluetoothStatus,_that.connectedDeviceName,_that.isBluetoothAvailable,_that.uploadProgress,_that.serviceStatus,_that.initializedServices,_that.pendingServices,_that.notificationsEnabled,_that.locationEnabled,_that.gameMode,_that.languageCode,_that.hasNetworkConnection,_that.isForeground,_that.isInDebugMode,_that.globalError,_that.fieldErrors,_that.startupConfig,_that.isStartupAnalyzing,_that.startupServicesReady,_that.startupInitializedServices,_that.startupDeferredServices,_that.startupFailedServices,_that.startupServiceErrors,_that.hasCompletedStartup,_that.isLoadingRemotePrefs,_that.remotePrefsLoaded,_that.startupProgress);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AppAuthStatus authStatus,  String? userId,  NoaUser? currentUser,  bool hasAcceptedTerms,  bool isAuthLoading,  String? authError,  int currentOnboardingPage,  Map<String, bool> grantedPermissions,  bool isOnboardingLoading,  int navigationIndex,  String currentRoute,  bool isNavigating,  AppBluetoothStatus bluetoothStatus,  String? connectedDeviceName,  bool isBluetoothAvailable,  double uploadProgress,  AppServiceStatus serviceStatus,  List<String> initializedServices,  List<String> pendingServices,  bool notificationsEnabled,  bool locationEnabled,  bool gameMode,  String languageCode,  bool hasNetworkConnection,  bool isForeground,  bool isInDebugMode,  String? globalError,  Map<String, String> fieldErrors,  StartupConfig startupConfig,  bool isStartupAnalyzing,  bool startupServicesReady,  List<String> startupInitializedServices,  List<String> startupDeferredServices,  List<String> startupFailedServices,  Map<String, String> startupServiceErrors,  bool hasCompletedStartup,  bool isLoadingRemotePrefs,  bool remotePrefsLoaded,  double startupProgress)  $default,) {final _that = this;
switch (_that) {
case _AppState():
return $default(_that.authStatus,_that.userId,_that.currentUser,_that.hasAcceptedTerms,_that.isAuthLoading,_that.authError,_that.currentOnboardingPage,_that.grantedPermissions,_that.isOnboardingLoading,_that.navigationIndex,_that.currentRoute,_that.isNavigating,_that.bluetoothStatus,_that.connectedDeviceName,_that.isBluetoothAvailable,_that.uploadProgress,_that.serviceStatus,_that.initializedServices,_that.pendingServices,_that.notificationsEnabled,_that.locationEnabled,_that.gameMode,_that.languageCode,_that.hasNetworkConnection,_that.isForeground,_that.isInDebugMode,_that.globalError,_that.fieldErrors,_that.startupConfig,_that.isStartupAnalyzing,_that.startupServicesReady,_that.startupInitializedServices,_that.startupDeferredServices,_that.startupFailedServices,_that.startupServiceErrors,_that.hasCompletedStartup,_that.isLoadingRemotePrefs,_that.remotePrefsLoaded,_that.startupProgress);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AppAuthStatus authStatus,  String? userId,  NoaUser? currentUser,  bool hasAcceptedTerms,  bool isAuthLoading,  String? authError,  int currentOnboardingPage,  Map<String, bool> grantedPermissions,  bool isOnboardingLoading,  int navigationIndex,  String currentRoute,  bool isNavigating,  AppBluetoothStatus bluetoothStatus,  String? connectedDeviceName,  bool isBluetoothAvailable,  double uploadProgress,  AppServiceStatus serviceStatus,  List<String> initializedServices,  List<String> pendingServices,  bool notificationsEnabled,  bool locationEnabled,  bool gameMode,  String languageCode,  bool hasNetworkConnection,  bool isForeground,  bool isInDebugMode,  String? globalError,  Map<String, String> fieldErrors,  StartupConfig startupConfig,  bool isStartupAnalyzing,  bool startupServicesReady,  List<String> startupInitializedServices,  List<String> startupDeferredServices,  List<String> startupFailedServices,  Map<String, String> startupServiceErrors,  bool hasCompletedStartup,  bool isLoadingRemotePrefs,  bool remotePrefsLoaded,  double startupProgress)?  $default,) {final _that = this;
switch (_that) {
case _AppState() when $default != null:
return $default(_that.authStatus,_that.userId,_that.currentUser,_that.hasAcceptedTerms,_that.isAuthLoading,_that.authError,_that.currentOnboardingPage,_that.grantedPermissions,_that.isOnboardingLoading,_that.navigationIndex,_that.currentRoute,_that.isNavigating,_that.bluetoothStatus,_that.connectedDeviceName,_that.isBluetoothAvailable,_that.uploadProgress,_that.serviceStatus,_that.initializedServices,_that.pendingServices,_that.notificationsEnabled,_that.locationEnabled,_that.gameMode,_that.languageCode,_that.hasNetworkConnection,_that.isForeground,_that.isInDebugMode,_that.globalError,_that.fieldErrors,_that.startupConfig,_that.isStartupAnalyzing,_that.startupServicesReady,_that.startupInitializedServices,_that.startupDeferredServices,_that.startupFailedServices,_that.startupServiceErrors,_that.hasCompletedStartup,_that.isLoadingRemotePrefs,_that.remotePrefsLoaded,_that.startupProgress);case _:
  return null;

}
}

}

/// @nodoc


class _AppState extends AppState {
  const _AppState({this.authStatus = AppAuthStatus.unauthenticated, this.userId, this.currentUser, this.hasAcceptedTerms = false, this.isAuthLoading = false, this.authError, this.currentOnboardingPage = 0,  Map<String, bool> grantedPermissions = const <String, bool>{}, this.isOnboardingLoading = false, this.navigationIndex = 0, this.currentRoute = '/', this.isNavigating = false, this.bluetoothStatus = AppBluetoothStatus.disconnected, this.connectedDeviceName, this.isBluetoothAvailable = false, this.uploadProgress = 0.0, this.serviceStatus = AppServiceStatus.notInitialized,  List<String> initializedServices = const <String>[],  List<String> pendingServices = const <String>[], this.notificationsEnabled = true, this.locationEnabled = true, this.gameMode = true, this.languageCode = 'en', this.hasNetworkConnection = true, this.isForeground = true, this.isInDebugMode = false, this.globalError,  Map<String, String> fieldErrors = const <String, String>{}, this.startupConfig = const StartupConfig(), this.isStartupAnalyzing = false, this.startupServicesReady = false,  List<String> startupInitializedServices = const <String>[],  List<String> startupDeferredServices = const <String>[],  List<String> startupFailedServices = const <String>[],  Map<String, String> startupServiceErrors = const <String, String>{}, this.hasCompletedStartup = false, this.isLoadingRemotePrefs = false, this.remotePrefsLoaded = false, this.startupProgress = 0.0}): _grantedPermissions = grantedPermissions,_initializedServices = initializedServices,_pendingServices = pendingServices,_fieldErrors = fieldErrors,_startupInitializedServices = startupInitializedServices,_startupDeferredServices = startupDeferredServices,_startupFailedServices = startupFailedServices,_startupServiceErrors = startupServiceErrors,super._();
  

/// Current authentication status of the user
@override@JsonKey() final  AppAuthStatus authStatus;
/// Unique identifier for the authenticated user
@override final  String? userId;
/// Merged user data from the Django API profile
@override final  NoaUser? currentUser;
/// Whether the user has accepted terms and conditions
@override@JsonKey() final  bool hasAcceptedTerms;
/// Whether authentication operations are currently loading
@override@JsonKey() final  bool isAuthLoading;
/// Current authentication-related error message
@override final  String? authError;
/// Current onboarding page index (0-3: welcome, terms, tutorial, permissions)
@override@JsonKey() final  int currentOnboardingPage;
/// Map of granted permissions (key: permission name, value: granted status)
 final  Map<String, bool> _grantedPermissions;
/// Map of granted permissions (key: permission name, value: granted status)
@override@JsonKey() Map<String, bool> get grantedPermissions {
  if (_grantedPermissions is EqualUnmodifiableMapView) return _grantedPermissions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_grantedPermissions);
}

/// Whether onboarding operations are currently loading
@override@JsonKey() final  bool isOnboardingLoading;
/// Current bottom navigation index
@override@JsonKey() final  int navigationIndex;
/// Current route path
@override@JsonKey() final  String currentRoute;
/// Whether a navigation operation is in progress
@override@JsonKey() final  bool isNavigating;
/// Current Bluetooth connection status
@override@JsonKey() final  AppBluetoothStatus bluetoothStatus;
/// Name of the currently connected Bluetooth device
@override final  String? connectedDeviceName;
/// Whether Bluetooth is available on this device
@override@JsonKey() final  bool isBluetoothAvailable;
/// Current upload progress (0.0 to 1.0)
@override@JsonKey() final  double uploadProgress;
/// Overall initialization status of app services
@override@JsonKey() final  AppServiceStatus serviceStatus;
/// List of services that have been successfully initialized
 final  List<String> _initializedServices;
/// List of services that have been successfully initialized
@override@JsonKey() List<String> get initializedServices {
  if (_initializedServices is EqualUnmodifiableListView) return _initializedServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_initializedServices);
}

/// List of services that are pending initialization
 final  List<String> _pendingServices;
/// List of services that are pending initialization
@override@JsonKey() List<String> get pendingServices {
  if (_pendingServices is EqualUnmodifiableListView) return _pendingServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_pendingServices);
}

/// Whether notifications are enabled
@override@JsonKey() final  bool notificationsEnabled;
/// Whether friends can see your live location (default on).
/// Location uploads continue either way; backend enforces visibility.
@override@JsonKey() final  bool locationEnabled;
/// Game features on / off (profile `gameMode`).
@override@JsonKey() final  bool gameMode;
/// Current language code (e.g., 'en', 'es')
@override@JsonKey() final  String languageCode;
/// Whether the device has an active network connection
@override@JsonKey() final  bool hasNetworkConnection;
/// Whether the app is currently in the foreground
@override@JsonKey() final  bool isForeground;
/// Whether the app is running in debug mode
@override@JsonKey() final  bool isInDebugMode;
/// Global application error message
@override final  String? globalError;
/// Field-specific validation errors (key: field name, value: error message)
 final  Map<String, String> _fieldErrors;
/// Field-specific validation errors (key: field name, value: error message)
@override@JsonKey() Map<String, String> get fieldErrors {
  if (_fieldErrors is EqualUnmodifiableMapView) return _fieldErrors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_fieldErrors);
}

/// Current startup configuration
@override@JsonKey() final  StartupConfig startupConfig;
/// Whether startup analysis is currently in progress
@override@JsonKey() final  bool isStartupAnalyzing;
/// Whether startup services are ready
@override@JsonKey() final  bool startupServicesReady;
/// List of startup services that have been initialized
 final  List<String> _startupInitializedServices;
/// List of startup services that have been initialized
@override@JsonKey() List<String> get startupInitializedServices {
  if (_startupInitializedServices is EqualUnmodifiableListView) return _startupInitializedServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_startupInitializedServices);
}

/// List of startup services that were deferred
 final  List<String> _startupDeferredServices;
/// List of startup services that were deferred
@override@JsonKey() List<String> get startupDeferredServices {
  if (_startupDeferredServices is EqualUnmodifiableListView) return _startupDeferredServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_startupDeferredServices);
}

/// List of startup services that failed to initialize
 final  List<String> _startupFailedServices;
/// List of startup services that failed to initialize
@override@JsonKey() List<String> get startupFailedServices {
  if (_startupFailedServices is EqualUnmodifiableListView) return _startupFailedServices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_startupFailedServices);
}

/// Startup-related error messages
 final  Map<String, String> _startupServiceErrors;
/// Startup-related error messages
@override@JsonKey() Map<String, String> get startupServiceErrors {
  if (_startupServiceErrors is EqualUnmodifiableMapView) return _startupServiceErrors;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_startupServiceErrors);
}

/// Whether the app has completed its startup sequence
@override@JsonKey() final  bool hasCompletedStartup;
/// Whether remote user preferences are currently loading
@override@JsonKey() final  bool isLoadingRemotePrefs;
/// Whether remote user preferences have been successfully loaded
@override@JsonKey() final  bool remotePrefsLoaded;
/// Startup progress percentage (0.0 to 1.0)
@override@JsonKey() final  double startupProgress;

/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppStateCopyWith<_AppState> get copyWith => __$AppStateCopyWithImpl<_AppState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppState&&(identical(other.authStatus, authStatus) || other.authStatus == authStatus)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.currentUser, currentUser) || other.currentUser == currentUser)&&(identical(other.hasAcceptedTerms, hasAcceptedTerms) || other.hasAcceptedTerms == hasAcceptedTerms)&&(identical(other.isAuthLoading, isAuthLoading) || other.isAuthLoading == isAuthLoading)&&(identical(other.authError, authError) || other.authError == authError)&&(identical(other.currentOnboardingPage, currentOnboardingPage) || other.currentOnboardingPage == currentOnboardingPage)&&const DeepCollectionEquality().equals(other.grantedPermissions, _grantedPermissions)&&(identical(other.isOnboardingLoading, isOnboardingLoading) || other.isOnboardingLoading == isOnboardingLoading)&&(identical(other.navigationIndex, navigationIndex) || other.navigationIndex == navigationIndex)&&(identical(other.currentRoute, currentRoute) || other.currentRoute == currentRoute)&&(identical(other.isNavigating, isNavigating) || other.isNavigating == isNavigating)&&(identical(other.bluetoothStatus, bluetoothStatus) || other.bluetoothStatus == bluetoothStatus)&&(identical(other.connectedDeviceName, connectedDeviceName) || other.connectedDeviceName == connectedDeviceName)&&(identical(other.isBluetoothAvailable, isBluetoothAvailable) || other.isBluetoothAvailable == isBluetoothAvailable)&&(identical(other.uploadProgress, uploadProgress) || other.uploadProgress == uploadProgress)&&(identical(other.serviceStatus, serviceStatus) || other.serviceStatus == serviceStatus)&&const DeepCollectionEquality().equals(other.initializedServices, _initializedServices)&&const DeepCollectionEquality().equals(other.pendingServices, _pendingServices)&&(identical(other.notificationsEnabled, notificationsEnabled) || other.notificationsEnabled == notificationsEnabled)&&(identical(other.locationEnabled, locationEnabled) || other.locationEnabled == locationEnabled)&&(identical(other.gameMode, gameMode) || other.gameMode == gameMode)&&(identical(other.languageCode, languageCode) || other.languageCode == languageCode)&&(identical(other.hasNetworkConnection, hasNetworkConnection) || other.hasNetworkConnection == hasNetworkConnection)&&(identical(other.isForeground, isForeground) || other.isForeground == isForeground)&&(identical(other.isInDebugMode, isInDebugMode) || other.isInDebugMode == isInDebugMode)&&(identical(other.globalError, globalError) || other.globalError == globalError)&&const DeepCollectionEquality().equals(other.fieldErrors, _fieldErrors)&&(identical(other.startupConfig, startupConfig) || other.startupConfig == startupConfig)&&(identical(other.isStartupAnalyzing, isStartupAnalyzing) || other.isStartupAnalyzing == isStartupAnalyzing)&&(identical(other.startupServicesReady, startupServicesReady) || other.startupServicesReady == startupServicesReady)&&const DeepCollectionEquality().equals(other.startupInitializedServices, _startupInitializedServices)&&const DeepCollectionEquality().equals(other.startupDeferredServices, _startupDeferredServices)&&const DeepCollectionEquality().equals(other.startupFailedServices, _startupFailedServices)&&const DeepCollectionEquality().equals(other.startupServiceErrors, _startupServiceErrors)&&(identical(other.hasCompletedStartup, hasCompletedStartup) || other.hasCompletedStartup == hasCompletedStartup)&&(identical(other.isLoadingRemotePrefs, isLoadingRemotePrefs) || other.isLoadingRemotePrefs == isLoadingRemotePrefs)&&(identical(other.remotePrefsLoaded, remotePrefsLoaded) || other.remotePrefsLoaded == remotePrefsLoaded)&&(identical(other.startupProgress, startupProgress) || other.startupProgress == startupProgress));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,authStatus,userId,currentUser,hasAcceptedTerms,isAuthLoading,authError,currentOnboardingPage,const DeepCollectionEquality().hash(_grantedPermissions),isOnboardingLoading,navigationIndex,currentRoute,isNavigating,bluetoothStatus,connectedDeviceName,isBluetoothAvailable,uploadProgress,serviceStatus,const DeepCollectionEquality().hash(_initializedServices),const DeepCollectionEquality().hash(_pendingServices),notificationsEnabled,locationEnabled,gameMode,languageCode,hasNetworkConnection,isForeground,isInDebugMode,globalError,const DeepCollectionEquality().hash(_fieldErrors),startupConfig,isStartupAnalyzing,startupServicesReady,const DeepCollectionEquality().hash(_startupInitializedServices),const DeepCollectionEquality().hash(_startupDeferredServices),const DeepCollectionEquality().hash(_startupFailedServices),const DeepCollectionEquality().hash(_startupServiceErrors),hasCompletedStartup,isLoadingRemotePrefs,remotePrefsLoaded,startupProgress]);
}

@override
String toString() {
    return 'AppState(authStatus: $authStatus, userId: $userId, currentUser: $currentUser, hasAcceptedTerms: $hasAcceptedTerms, isAuthLoading: $isAuthLoading, authError: $authError, currentOnboardingPage: $currentOnboardingPage, grantedPermissions: $grantedPermissions, isOnboardingLoading: $isOnboardingLoading, navigationIndex: $navigationIndex, currentRoute: $currentRoute, isNavigating: $isNavigating, bluetoothStatus: $bluetoothStatus, connectedDeviceName: $connectedDeviceName, isBluetoothAvailable: $isBluetoothAvailable, uploadProgress: $uploadProgress, serviceStatus: $serviceStatus, initializedServices: $initializedServices, pendingServices: $pendingServices, notificationsEnabled: $notificationsEnabled, locationEnabled: $locationEnabled, gameMode: $gameMode, languageCode: $languageCode, hasNetworkConnection: $hasNetworkConnection, isForeground: $isForeground, isInDebugMode: $isInDebugMode, globalError: $globalError, fieldErrors: $fieldErrors, startupConfig: $startupConfig, isStartupAnalyzing: $isStartupAnalyzing, startupServicesReady: $startupServicesReady, startupInitializedServices: $startupInitializedServices, startupDeferredServices: $startupDeferredServices, startupFailedServices: $startupFailedServices, startupServiceErrors: $startupServiceErrors, hasCompletedStartup: $hasCompletedStartup, isLoadingRemotePrefs: $isLoadingRemotePrefs, remotePrefsLoaded: $remotePrefsLoaded, startupProgress: $startupProgress)';
}


}

/// @nodoc
abstract mixin class _$AppStateCopyWith<$Res> implements $AppStateCopyWith<$Res> {
  factory _$AppStateCopyWith(_AppState value, $Res Function(_AppState) _then) = __$AppStateCopyWithImpl;
@override @useResult
$Res call({
 AppAuthStatus authStatus, String? userId, NoaUser? currentUser, bool hasAcceptedTerms, bool isAuthLoading, String? authError, int currentOnboardingPage, Map<String, bool> grantedPermissions, bool isOnboardingLoading, int navigationIndex, String currentRoute, bool isNavigating, AppBluetoothStatus bluetoothStatus, String? connectedDeviceName, bool isBluetoothAvailable, double uploadProgress, AppServiceStatus serviceStatus, List<String> initializedServices, List<String> pendingServices, bool notificationsEnabled, bool locationEnabled, bool gameMode, String languageCode, bool hasNetworkConnection, bool isForeground, bool isInDebugMode, String? globalError, Map<String, String> fieldErrors, StartupConfig startupConfig, bool isStartupAnalyzing, bool startupServicesReady, List<String> startupInitializedServices, List<String> startupDeferredServices, List<String> startupFailedServices, Map<String, String> startupServiceErrors, bool hasCompletedStartup, bool isLoadingRemotePrefs, bool remotePrefsLoaded, double startupProgress
});


@override $StartupConfigCopyWith<$Res> get startupConfig;

}
/// @nodoc
class __$AppStateCopyWithImpl<$Res>
    implements _$AppStateCopyWith<$Res> {
  __$AppStateCopyWithImpl(this._self, this._then);

  final _AppState _self;
  final $Res Function(_AppState) _then;

/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? authStatus = null,Object? userId = freezed,Object? currentUser = freezed,Object? hasAcceptedTerms = null,Object? isAuthLoading = null,Object? authError = freezed,Object? currentOnboardingPage = null,Object? grantedPermissions = null,Object? isOnboardingLoading = null,Object? navigationIndex = null,Object? currentRoute = null,Object? isNavigating = null,Object? bluetoothStatus = null,Object? connectedDeviceName = freezed,Object? isBluetoothAvailable = null,Object? uploadProgress = null,Object? serviceStatus = null,Object? initializedServices = null,Object? pendingServices = null,Object? notificationsEnabled = null,Object? locationEnabled = null,Object? gameMode = null,Object? languageCode = null,Object? hasNetworkConnection = null,Object? isForeground = null,Object? isInDebugMode = null,Object? globalError = freezed,Object? fieldErrors = null,Object? startupConfig = null,Object? isStartupAnalyzing = null,Object? startupServicesReady = null,Object? startupInitializedServices = null,Object? startupDeferredServices = null,Object? startupFailedServices = null,Object? startupServiceErrors = null,Object? hasCompletedStartup = null,Object? isLoadingRemotePrefs = null,Object? remotePrefsLoaded = null,Object? startupProgress = null,}) {
  return _then(_AppState(
authStatus: null == authStatus ? _self.authStatus : authStatus // ignore: cast_nullable_to_non_nullable
as AppAuthStatus,userId: freezed == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String?,currentUser: freezed == currentUser ? _self.currentUser : currentUser // ignore: cast_nullable_to_non_nullable
as NoaUser?,hasAcceptedTerms: null == hasAcceptedTerms ? _self.hasAcceptedTerms : hasAcceptedTerms // ignore: cast_nullable_to_non_nullable
as bool,isAuthLoading: null == isAuthLoading ? _self.isAuthLoading : isAuthLoading // ignore: cast_nullable_to_non_nullable
as bool,authError: freezed == authError ? _self.authError : authError // ignore: cast_nullable_to_non_nullable
as String?,currentOnboardingPage: null == currentOnboardingPage ? _self.currentOnboardingPage : currentOnboardingPage // ignore: cast_nullable_to_non_nullable
as int,grantedPermissions: null == grantedPermissions ? _self._grantedPermissions : grantedPermissions // ignore: cast_nullable_to_non_nullable
as Map<String, bool>,isOnboardingLoading: null == isOnboardingLoading ? _self.isOnboardingLoading : isOnboardingLoading // ignore: cast_nullable_to_non_nullable
as bool,navigationIndex: null == navigationIndex ? _self.navigationIndex : navigationIndex // ignore: cast_nullable_to_non_nullable
as int,currentRoute: null == currentRoute ? _self.currentRoute : currentRoute // ignore: cast_nullable_to_non_nullable
as String,isNavigating: null == isNavigating ? _self.isNavigating : isNavigating // ignore: cast_nullable_to_non_nullable
as bool,bluetoothStatus: null == bluetoothStatus ? _self.bluetoothStatus : bluetoothStatus // ignore: cast_nullable_to_non_nullable
as AppBluetoothStatus,connectedDeviceName: freezed == connectedDeviceName ? _self.connectedDeviceName : connectedDeviceName // ignore: cast_nullable_to_non_nullable
as String?,isBluetoothAvailable: null == isBluetoothAvailable ? _self.isBluetoothAvailable : isBluetoothAvailable // ignore: cast_nullable_to_non_nullable
as bool,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,serviceStatus: null == serviceStatus ? _self.serviceStatus : serviceStatus // ignore: cast_nullable_to_non_nullable
as AppServiceStatus,initializedServices: null == initializedServices ? _self._initializedServices : initializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,pendingServices: null == pendingServices ? _self._pendingServices : pendingServices // ignore: cast_nullable_to_non_nullable
as List<String>,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,locationEnabled: null == locationEnabled ? _self.locationEnabled : locationEnabled // ignore: cast_nullable_to_non_nullable
as bool,gameMode: null == gameMode ? _self.gameMode : gameMode // ignore: cast_nullable_to_non_nullable
as bool,languageCode: null == languageCode ? _self.languageCode : languageCode // ignore: cast_nullable_to_non_nullable
as String,hasNetworkConnection: null == hasNetworkConnection ? _self.hasNetworkConnection : hasNetworkConnection // ignore: cast_nullable_to_non_nullable
as bool,isForeground: null == isForeground ? _self.isForeground : isForeground // ignore: cast_nullable_to_non_nullable
as bool,isInDebugMode: null == isInDebugMode ? _self.isInDebugMode : isInDebugMode // ignore: cast_nullable_to_non_nullable
as bool,globalError: freezed == globalError ? _self.globalError : globalError // ignore: cast_nullable_to_non_nullable
as String?,fieldErrors: null == fieldErrors ? _self._fieldErrors : fieldErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,startupConfig: null == startupConfig ? _self.startupConfig : startupConfig // ignore: cast_nullable_to_non_nullable
as StartupConfig,isStartupAnalyzing: null == isStartupAnalyzing ? _self.isStartupAnalyzing : isStartupAnalyzing // ignore: cast_nullable_to_non_nullable
as bool,startupServicesReady: null == startupServicesReady ? _self.startupServicesReady : startupServicesReady // ignore: cast_nullable_to_non_nullable
as bool,startupInitializedServices: null == startupInitializedServices ? _self._startupInitializedServices : startupInitializedServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupDeferredServices: null == startupDeferredServices ? _self._startupDeferredServices : startupDeferredServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupFailedServices: null == startupFailedServices ? _self._startupFailedServices : startupFailedServices // ignore: cast_nullable_to_non_nullable
as List<String>,startupServiceErrors: null == startupServiceErrors ? _self._startupServiceErrors : startupServiceErrors // ignore: cast_nullable_to_non_nullable
as Map<String, String>,hasCompletedStartup: null == hasCompletedStartup ? _self.hasCompletedStartup : hasCompletedStartup // ignore: cast_nullable_to_non_nullable
as bool,isLoadingRemotePrefs: null == isLoadingRemotePrefs ? _self.isLoadingRemotePrefs : isLoadingRemotePrefs // ignore: cast_nullable_to_non_nullable
as bool,remotePrefsLoaded: null == remotePrefsLoaded ? _self.remotePrefsLoaded : remotePrefsLoaded // ignore: cast_nullable_to_non_nullable
as bool,startupProgress: null == startupProgress ? _self.startupProgress : startupProgress // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

/// Create a copy of AppState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$StartupConfigCopyWith<$Res> get startupConfig {
  
  return $StartupConfigCopyWith<$Res>(_self.startupConfig, (value) {
    return _then(_self.copyWith(startupConfig: value));
  });
}
}

// dart format on
