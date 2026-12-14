// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'device_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$DeviceState implements DiagnosticableTreeMixin {

 DeviceUpdateStatus get firmwareStatus; ScriptUploadStatus get scriptStatus; double get uploadProgress; double get scriptProgress; String get currentFirmwareVersion; String get currentScriptVersion; bool get isLuaRunning; Set<String> get hardwareFaults; bool get isDFUMode; bool get isLuaMessageListenerActive; bool get isPostFirmwareUpdate; String get lastLuaMessage; int get luaMessageCount; String? get currentUploadingScript; String? get lastError;/// Last reported Halo battery percent (0–100) from BLE `0x0C` updates.
 int? get batteryPercent; DateTime? get batteryUpdatedAt;/// True when the latest `0x0C` packet included a non-zero charging byte.
 bool get isCharging;/// Halo needs a firmware update but the battery rule blocks it
/// (< 20 % and not charging, or battery not reported yet).
 bool get haloOtaWaitingForBattery; BrilliantDevice? get device; BrilliantDfuDevice? get dfuDevice;
/// Create a copy of DeviceState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$DeviceStateCopyWith<DeviceState> get copyWith => _$DeviceStateCopyWithImpl<DeviceState>(this as DeviceState, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as DeviceState;
  properties
    ..add(DiagnosticsProperty('type', 'DeviceState'))
    ..add(DiagnosticsProperty('firmwareStatus', _this.firmwareStatus))..add(DiagnosticsProperty('scriptStatus', _this.scriptStatus))..add(DiagnosticsProperty('uploadProgress', _this.uploadProgress))..add(DiagnosticsProperty('scriptProgress', _this.scriptProgress))..add(DiagnosticsProperty('currentFirmwareVersion', _this.currentFirmwareVersion))..add(DiagnosticsProperty('currentScriptVersion', _this.currentScriptVersion))..add(DiagnosticsProperty('isLuaRunning', _this.isLuaRunning))..add(DiagnosticsProperty('hardwareFaults', _this.hardwareFaults))..add(DiagnosticsProperty('isDFUMode', _this.isDFUMode))..add(DiagnosticsProperty('isLuaMessageListenerActive', _this.isLuaMessageListenerActive))..add(DiagnosticsProperty('isPostFirmwareUpdate', _this.isPostFirmwareUpdate))..add(DiagnosticsProperty('lastLuaMessage', _this.lastLuaMessage))..add(DiagnosticsProperty('luaMessageCount', _this.luaMessageCount))..add(DiagnosticsProperty('currentUploadingScript', _this.currentUploadingScript))..add(DiagnosticsProperty('lastError', _this.lastError))..add(DiagnosticsProperty('batteryPercent', _this.batteryPercent))..add(DiagnosticsProperty('batteryUpdatedAt', _this.batteryUpdatedAt))..add(DiagnosticsProperty('isCharging', _this.isCharging))..add(DiagnosticsProperty('haloOtaWaitingForBattery', _this.haloOtaWaitingForBattery))..add(DiagnosticsProperty('device', _this.device))..add(DiagnosticsProperty('dfuDevice', _this.dfuDevice));
}

@override
bool operator ==(Object other) {
  final _this = this as DeviceState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is DeviceState&&(identical(other.firmwareStatus, _this.firmwareStatus) || other.firmwareStatus == _this.firmwareStatus)&&(identical(other.scriptStatus, _this.scriptStatus) || other.scriptStatus == _this.scriptStatus)&&(identical(other.uploadProgress, _this.uploadProgress) || other.uploadProgress == _this.uploadProgress)&&(identical(other.scriptProgress, _this.scriptProgress) || other.scriptProgress == _this.scriptProgress)&&(identical(other.currentFirmwareVersion, _this.currentFirmwareVersion) || other.currentFirmwareVersion == _this.currentFirmwareVersion)&&(identical(other.currentScriptVersion, _this.currentScriptVersion) || other.currentScriptVersion == _this.currentScriptVersion)&&(identical(other.isLuaRunning, _this.isLuaRunning) || other.isLuaRunning == _this.isLuaRunning)&&const DeepCollectionEquality().equals(other.hardwareFaults, _this.hardwareFaults)&&(identical(other.isDFUMode, _this.isDFUMode) || other.isDFUMode == _this.isDFUMode)&&(identical(other.isLuaMessageListenerActive, _this.isLuaMessageListenerActive) || other.isLuaMessageListenerActive == _this.isLuaMessageListenerActive)&&(identical(other.isPostFirmwareUpdate, _this.isPostFirmwareUpdate) || other.isPostFirmwareUpdate == _this.isPostFirmwareUpdate)&&(identical(other.lastLuaMessage, _this.lastLuaMessage) || other.lastLuaMessage == _this.lastLuaMessage)&&(identical(other.luaMessageCount, _this.luaMessageCount) || other.luaMessageCount == _this.luaMessageCount)&&(identical(other.currentUploadingScript, _this.currentUploadingScript) || other.currentUploadingScript == _this.currentUploadingScript)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError)&&(identical(other.batteryPercent, _this.batteryPercent) || other.batteryPercent == _this.batteryPercent)&&(identical(other.batteryUpdatedAt, _this.batteryUpdatedAt) || other.batteryUpdatedAt == _this.batteryUpdatedAt)&&(identical(other.isCharging, _this.isCharging) || other.isCharging == _this.isCharging)&&(identical(other.haloOtaWaitingForBattery, _this.haloOtaWaitingForBattery) || other.haloOtaWaitingForBattery == _this.haloOtaWaitingForBattery)&&(identical(other.device, _this.device) || other.device == _this.device)&&(identical(other.dfuDevice, _this.dfuDevice) || other.dfuDevice == _this.dfuDevice));
}


@override
int get hashCode {
  final _this = this as DeviceState;
  return Object.hashAll([runtimeType,_this.firmwareStatus,_this.scriptStatus,_this.uploadProgress,_this.scriptProgress,_this.currentFirmwareVersion,_this.currentScriptVersion,_this.isLuaRunning,const DeepCollectionEquality().hash(_this.hardwareFaults),_this.isDFUMode,_this.isLuaMessageListenerActive,_this.isPostFirmwareUpdate,_this.lastLuaMessage,_this.luaMessageCount,_this.currentUploadingScript,_this.lastError,_this.batteryPercent,_this.batteryUpdatedAt,_this.isCharging,_this.haloOtaWaitingForBattery,_this.device,_this.dfuDevice]);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as DeviceState;
  return 'DeviceState(firmwareStatus: ${_this.firmwareStatus}, scriptStatus: ${_this.scriptStatus}, uploadProgress: ${_this.uploadProgress}, scriptProgress: ${_this.scriptProgress}, currentFirmwareVersion: ${_this.currentFirmwareVersion}, currentScriptVersion: ${_this.currentScriptVersion}, isLuaRunning: ${_this.isLuaRunning}, hardwareFaults: ${_this.hardwareFaults}, isDFUMode: ${_this.isDFUMode}, isLuaMessageListenerActive: ${_this.isLuaMessageListenerActive}, isPostFirmwareUpdate: ${_this.isPostFirmwareUpdate}, lastLuaMessage: ${_this.lastLuaMessage}, luaMessageCount: ${_this.luaMessageCount}, currentUploadingScript: ${_this.currentUploadingScript}, lastError: ${_this.lastError}, batteryPercent: ${_this.batteryPercent}, batteryUpdatedAt: ${_this.batteryUpdatedAt}, isCharging: ${_this.isCharging}, haloOtaWaitingForBattery: ${_this.haloOtaWaitingForBattery}, device: ${_this.device}, dfuDevice: ${_this.dfuDevice})';
}


}

/// @nodoc
abstract mixin class $DeviceStateCopyWith<$Res>  {
  factory $DeviceStateCopyWith(DeviceState value, $Res Function(DeviceState) _then) = _$DeviceStateCopyWithImpl;
@useResult
$Res call({
 DeviceUpdateStatus firmwareStatus, ScriptUploadStatus scriptStatus, double uploadProgress, double scriptProgress, String currentFirmwareVersion, String currentScriptVersion, bool isLuaRunning, Set<String> hardwareFaults, bool isDFUMode, bool isLuaMessageListenerActive, bool isPostFirmwareUpdate, String lastLuaMessage, int luaMessageCount, String? currentUploadingScript, String? lastError, int? batteryPercent, DateTime? batteryUpdatedAt, bool isCharging, bool haloOtaWaitingForBattery, BrilliantDevice? device, BrilliantDfuDevice? dfuDevice
});




}
/// @nodoc
class _$DeviceStateCopyWithImpl<$Res>
    implements $DeviceStateCopyWith<$Res> {
  _$DeviceStateCopyWithImpl(this._self, this._then);

  final DeviceState _self;
  final $Res Function(DeviceState) _then;

/// Create a copy of DeviceState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? firmwareStatus = null,Object? scriptStatus = null,Object? uploadProgress = null,Object? scriptProgress = null,Object? currentFirmwareVersion = null,Object? currentScriptVersion = null,Object? isLuaRunning = null,Object? hardwareFaults = null,Object? isDFUMode = null,Object? isLuaMessageListenerActive = null,Object? isPostFirmwareUpdate = null,Object? lastLuaMessage = null,Object? luaMessageCount = null,Object? currentUploadingScript = freezed,Object? lastError = freezed,Object? batteryPercent = freezed,Object? batteryUpdatedAt = freezed,Object? isCharging = null,Object? haloOtaWaitingForBattery = null,Object? device = freezed,Object? dfuDevice = freezed,}) {
  return _then(DeviceState(
firmwareStatus: null == firmwareStatus ? _self.firmwareStatus : firmwareStatus // ignore: cast_nullable_to_non_nullable
as DeviceUpdateStatus,scriptStatus: null == scriptStatus ? _self.scriptStatus : scriptStatus // ignore: cast_nullable_to_non_nullable
as ScriptUploadStatus,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,scriptProgress: null == scriptProgress ? _self.scriptProgress : scriptProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwareVersion: null == currentFirmwareVersion ? _self.currentFirmwareVersion : currentFirmwareVersion // ignore: cast_nullable_to_non_nullable
as String,currentScriptVersion: null == currentScriptVersion ? _self.currentScriptVersion : currentScriptVersion // ignore: cast_nullable_to_non_nullable
as String,isLuaRunning: null == isLuaRunning ? _self.isLuaRunning : isLuaRunning // ignore: cast_nullable_to_non_nullable
as bool,hardwareFaults: null == hardwareFaults ? _self.hardwareFaults : hardwareFaults // ignore: cast_nullable_to_non_nullable
as Set<String>,isDFUMode: null == isDFUMode ? _self.isDFUMode : isDFUMode // ignore: cast_nullable_to_non_nullable
as bool,isLuaMessageListenerActive: null == isLuaMessageListenerActive ? _self.isLuaMessageListenerActive : isLuaMessageListenerActive // ignore: cast_nullable_to_non_nullable
as bool,isPostFirmwareUpdate: null == isPostFirmwareUpdate ? _self.isPostFirmwareUpdate : isPostFirmwareUpdate // ignore: cast_nullable_to_non_nullable
as bool,lastLuaMessage: null == lastLuaMessage ? _self.lastLuaMessage : lastLuaMessage // ignore: cast_nullable_to_non_nullable
as String,luaMessageCount: null == luaMessageCount ? _self.luaMessageCount : luaMessageCount // ignore: cast_nullable_to_non_nullable
as int,currentUploadingScript: freezed == currentUploadingScript ? _self.currentUploadingScript : currentUploadingScript // ignore: cast_nullable_to_non_nullable
as String?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,batteryPercent: freezed == batteryPercent ? _self.batteryPercent : batteryPercent // ignore: cast_nullable_to_non_nullable
as int?,batteryUpdatedAt: freezed == batteryUpdatedAt ? _self.batteryUpdatedAt : batteryUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,isCharging: null == isCharging ? _self.isCharging : isCharging // ignore: cast_nullable_to_non_nullable
as bool,haloOtaWaitingForBattery: null == haloOtaWaitingForBattery ? _self.haloOtaWaitingForBattery : haloOtaWaitingForBattery // ignore: cast_nullable_to_non_nullable
as bool,device: freezed == device ? _self.device : device // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,dfuDevice: freezed == dfuDevice ? _self.dfuDevice : dfuDevice // ignore: cast_nullable_to_non_nullable
as BrilliantDfuDevice?,
  ));
}

}


/// Adds pattern-matching-related methods to [DeviceState].
extension DeviceStatePatterns on DeviceState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _DeviceState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _DeviceState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _DeviceState value)  $default,){
final _that = this;
switch (_that) {
case _DeviceState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _DeviceState value)?  $default,){
final _that = this;
switch (_that) {
case _DeviceState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( DeviceUpdateStatus firmwareStatus,  ScriptUploadStatus scriptStatus,  double uploadProgress,  double scriptProgress,  String currentFirmwareVersion,  String currentScriptVersion,  bool isLuaRunning,  Set<String> hardwareFaults,  bool isDFUMode,  bool isLuaMessageListenerActive,  bool isPostFirmwareUpdate,  String lastLuaMessage,  int luaMessageCount,  String? currentUploadingScript,  String? lastError,  int? batteryPercent,  DateTime? batteryUpdatedAt,  bool isCharging,  bool haloOtaWaitingForBattery,  BrilliantDevice? device,  BrilliantDfuDevice? dfuDevice)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _DeviceState() when $default != null:
return $default(_that.firmwareStatus,_that.scriptStatus,_that.uploadProgress,_that.scriptProgress,_that.currentFirmwareVersion,_that.currentScriptVersion,_that.isLuaRunning,_that.hardwareFaults,_that.isDFUMode,_that.isLuaMessageListenerActive,_that.isPostFirmwareUpdate,_that.lastLuaMessage,_that.luaMessageCount,_that.currentUploadingScript,_that.lastError,_that.batteryPercent,_that.batteryUpdatedAt,_that.isCharging,_that.haloOtaWaitingForBattery,_that.device,_that.dfuDevice);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( DeviceUpdateStatus firmwareStatus,  ScriptUploadStatus scriptStatus,  double uploadProgress,  double scriptProgress,  String currentFirmwareVersion,  String currentScriptVersion,  bool isLuaRunning,  Set<String> hardwareFaults,  bool isDFUMode,  bool isLuaMessageListenerActive,  bool isPostFirmwareUpdate,  String lastLuaMessage,  int luaMessageCount,  String? currentUploadingScript,  String? lastError,  int? batteryPercent,  DateTime? batteryUpdatedAt,  bool isCharging,  bool haloOtaWaitingForBattery,  BrilliantDevice? device,  BrilliantDfuDevice? dfuDevice)  $default,) {final _that = this;
switch (_that) {
case _DeviceState():
return $default(_that.firmwareStatus,_that.scriptStatus,_that.uploadProgress,_that.scriptProgress,_that.currentFirmwareVersion,_that.currentScriptVersion,_that.isLuaRunning,_that.hardwareFaults,_that.isDFUMode,_that.isLuaMessageListenerActive,_that.isPostFirmwareUpdate,_that.lastLuaMessage,_that.luaMessageCount,_that.currentUploadingScript,_that.lastError,_that.batteryPercent,_that.batteryUpdatedAt,_that.isCharging,_that.haloOtaWaitingForBattery,_that.device,_that.dfuDevice);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( DeviceUpdateStatus firmwareStatus,  ScriptUploadStatus scriptStatus,  double uploadProgress,  double scriptProgress,  String currentFirmwareVersion,  String currentScriptVersion,  bool isLuaRunning,  Set<String> hardwareFaults,  bool isDFUMode,  bool isLuaMessageListenerActive,  bool isPostFirmwareUpdate,  String lastLuaMessage,  int luaMessageCount,  String? currentUploadingScript,  String? lastError,  int? batteryPercent,  DateTime? batteryUpdatedAt,  bool isCharging,  bool haloOtaWaitingForBattery,  BrilliantDevice? device,  BrilliantDfuDevice? dfuDevice)?  $default,) {final _that = this;
switch (_that) {
case _DeviceState() when $default != null:
return $default(_that.firmwareStatus,_that.scriptStatus,_that.uploadProgress,_that.scriptProgress,_that.currentFirmwareVersion,_that.currentScriptVersion,_that.isLuaRunning,_that.hardwareFaults,_that.isDFUMode,_that.isLuaMessageListenerActive,_that.isPostFirmwareUpdate,_that.lastLuaMessage,_that.luaMessageCount,_that.currentUploadingScript,_that.lastError,_that.batteryPercent,_that.batteryUpdatedAt,_that.isCharging,_that.haloOtaWaitingForBattery,_that.device,_that.dfuDevice);case _:
  return null;

}
}

}

/// @nodoc


class _DeviceState with DiagnosticableTreeMixin implements DeviceState {
  const _DeviceState({this.firmwareStatus = DeviceUpdateStatus.unknown, this.scriptStatus = ScriptUploadStatus.idle, this.uploadProgress = 0.0, this.scriptProgress = 0.0, this.currentFirmwareVersion = "", this.currentScriptVersion = "", this.isLuaRunning = false,  Set<String> hardwareFaults = const {}, this.isDFUMode = false, this.isLuaMessageListenerActive = false, this.isPostFirmwareUpdate = false, this.lastLuaMessage = "", this.luaMessageCount = 0, this.currentUploadingScript = null, this.lastError, this.batteryPercent, this.batteryUpdatedAt, this.isCharging = false, this.haloOtaWaitingForBattery = false, this.device, this.dfuDevice}): _hardwareFaults = hardwareFaults;
  

@override@JsonKey() final  DeviceUpdateStatus firmwareStatus;
@override@JsonKey() final  ScriptUploadStatus scriptStatus;
@override@JsonKey() final  double uploadProgress;
@override@JsonKey() final  double scriptProgress;
@override@JsonKey() final  String currentFirmwareVersion;
@override@JsonKey() final  String currentScriptVersion;
@override@JsonKey() final  bool isLuaRunning;
 final  Set<String> _hardwareFaults;
@override@JsonKey() Set<String> get hardwareFaults {
  if (_hardwareFaults is EqualUnmodifiableSetView) return _hardwareFaults;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_hardwareFaults);
}

@override@JsonKey() final  bool isDFUMode;
@override@JsonKey() final  bool isLuaMessageListenerActive;
@override@JsonKey() final  bool isPostFirmwareUpdate;
@override@JsonKey() final  String lastLuaMessage;
@override@JsonKey() final  int luaMessageCount;
@override@JsonKey() final  String? currentUploadingScript;
@override final  String? lastError;
/// Last reported Halo battery percent (0–100) from BLE `0x0C` updates.
@override final  int? batteryPercent;
@override final  DateTime? batteryUpdatedAt;
/// True when the latest `0x0C` packet included a non-zero charging byte.
@override@JsonKey() final  bool isCharging;
/// Halo needs a firmware update but the battery rule blocks it
/// (< 20 % and not charging, or battery not reported yet).
@override@JsonKey() final  bool haloOtaWaitingForBattery;
@override final  BrilliantDevice? device;
@override final  BrilliantDfuDevice? dfuDevice;

/// Create a copy of DeviceState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$DeviceStateCopyWith<_DeviceState> get copyWith => __$DeviceStateCopyWithImpl<_DeviceState>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'DeviceState'))
    ..add(DiagnosticsProperty('firmwareStatus', firmwareStatus))..add(DiagnosticsProperty('scriptStatus', scriptStatus))..add(DiagnosticsProperty('uploadProgress', uploadProgress))..add(DiagnosticsProperty('scriptProgress', scriptProgress))..add(DiagnosticsProperty('currentFirmwareVersion', currentFirmwareVersion))..add(DiagnosticsProperty('currentScriptVersion', currentScriptVersion))..add(DiagnosticsProperty('isLuaRunning', isLuaRunning))..add(DiagnosticsProperty('hardwareFaults', hardwareFaults))..add(DiagnosticsProperty('isDFUMode', isDFUMode))..add(DiagnosticsProperty('isLuaMessageListenerActive', isLuaMessageListenerActive))..add(DiagnosticsProperty('isPostFirmwareUpdate', isPostFirmwareUpdate))..add(DiagnosticsProperty('lastLuaMessage', lastLuaMessage))..add(DiagnosticsProperty('luaMessageCount', luaMessageCount))..add(DiagnosticsProperty('currentUploadingScript', currentUploadingScript))..add(DiagnosticsProperty('lastError', lastError))..add(DiagnosticsProperty('batteryPercent', batteryPercent))..add(DiagnosticsProperty('batteryUpdatedAt', batteryUpdatedAt))..add(DiagnosticsProperty('isCharging', isCharging))..add(DiagnosticsProperty('haloOtaWaitingForBattery', haloOtaWaitingForBattery))..add(DiagnosticsProperty('device', device))..add(DiagnosticsProperty('dfuDevice', dfuDevice));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _DeviceState&&(identical(other.firmwareStatus, firmwareStatus) || other.firmwareStatus == firmwareStatus)&&(identical(other.scriptStatus, scriptStatus) || other.scriptStatus == scriptStatus)&&(identical(other.uploadProgress, uploadProgress) || other.uploadProgress == uploadProgress)&&(identical(other.scriptProgress, scriptProgress) || other.scriptProgress == scriptProgress)&&(identical(other.currentFirmwareVersion, currentFirmwareVersion) || other.currentFirmwareVersion == currentFirmwareVersion)&&(identical(other.currentScriptVersion, currentScriptVersion) || other.currentScriptVersion == currentScriptVersion)&&(identical(other.isLuaRunning, isLuaRunning) || other.isLuaRunning == isLuaRunning)&&const DeepCollectionEquality().equals(other.hardwareFaults, _hardwareFaults)&&(identical(other.isDFUMode, isDFUMode) || other.isDFUMode == isDFUMode)&&(identical(other.isLuaMessageListenerActive, isLuaMessageListenerActive) || other.isLuaMessageListenerActive == isLuaMessageListenerActive)&&(identical(other.isPostFirmwareUpdate, isPostFirmwareUpdate) || other.isPostFirmwareUpdate == isPostFirmwareUpdate)&&(identical(other.lastLuaMessage, lastLuaMessage) || other.lastLuaMessage == lastLuaMessage)&&(identical(other.luaMessageCount, luaMessageCount) || other.luaMessageCount == luaMessageCount)&&(identical(other.currentUploadingScript, currentUploadingScript) || other.currentUploadingScript == currentUploadingScript)&&(identical(other.lastError, lastError) || other.lastError == lastError)&&(identical(other.batteryPercent, batteryPercent) || other.batteryPercent == batteryPercent)&&(identical(other.batteryUpdatedAt, batteryUpdatedAt) || other.batteryUpdatedAt == batteryUpdatedAt)&&(identical(other.isCharging, isCharging) || other.isCharging == isCharging)&&(identical(other.haloOtaWaitingForBattery, haloOtaWaitingForBattery) || other.haloOtaWaitingForBattery == haloOtaWaitingForBattery)&&(identical(other.device, device) || other.device == device)&&(identical(other.dfuDevice, dfuDevice) || other.dfuDevice == dfuDevice));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,firmwareStatus,scriptStatus,uploadProgress,scriptProgress,currentFirmwareVersion,currentScriptVersion,isLuaRunning,const DeepCollectionEquality().hash(_hardwareFaults),isDFUMode,isLuaMessageListenerActive,isPostFirmwareUpdate,lastLuaMessage,luaMessageCount,currentUploadingScript,lastError,batteryPercent,batteryUpdatedAt,isCharging,haloOtaWaitingForBattery,device,dfuDevice]);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'DeviceState(firmwareStatus: $firmwareStatus, scriptStatus: $scriptStatus, uploadProgress: $uploadProgress, scriptProgress: $scriptProgress, currentFirmwareVersion: $currentFirmwareVersion, currentScriptVersion: $currentScriptVersion, isLuaRunning: $isLuaRunning, hardwareFaults: $hardwareFaults, isDFUMode: $isDFUMode, isLuaMessageListenerActive: $isLuaMessageListenerActive, isPostFirmwareUpdate: $isPostFirmwareUpdate, lastLuaMessage: $lastLuaMessage, luaMessageCount: $luaMessageCount, currentUploadingScript: $currentUploadingScript, lastError: $lastError, batteryPercent: $batteryPercent, batteryUpdatedAt: $batteryUpdatedAt, isCharging: $isCharging, haloOtaWaitingForBattery: $haloOtaWaitingForBattery, device: $device, dfuDevice: $dfuDevice)';
}


}

/// @nodoc
abstract mixin class _$DeviceStateCopyWith<$Res> implements $DeviceStateCopyWith<$Res> {
  factory _$DeviceStateCopyWith(_DeviceState value, $Res Function(_DeviceState) _then) = __$DeviceStateCopyWithImpl;
@override @useResult
$Res call({
 DeviceUpdateStatus firmwareStatus, ScriptUploadStatus scriptStatus, double uploadProgress, double scriptProgress, String currentFirmwareVersion, String currentScriptVersion, bool isLuaRunning, Set<String> hardwareFaults, bool isDFUMode, bool isLuaMessageListenerActive, bool isPostFirmwareUpdate, String lastLuaMessage, int luaMessageCount, String? currentUploadingScript, String? lastError, int? batteryPercent, DateTime? batteryUpdatedAt, bool isCharging, bool haloOtaWaitingForBattery, BrilliantDevice? device, BrilliantDfuDevice? dfuDevice
});




}
/// @nodoc
class __$DeviceStateCopyWithImpl<$Res>
    implements _$DeviceStateCopyWith<$Res> {
  __$DeviceStateCopyWithImpl(this._self, this._then);

  final _DeviceState _self;
  final $Res Function(_DeviceState) _then;

/// Create a copy of DeviceState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? firmwareStatus = null,Object? scriptStatus = null,Object? uploadProgress = null,Object? scriptProgress = null,Object? currentFirmwareVersion = null,Object? currentScriptVersion = null,Object? isLuaRunning = null,Object? hardwareFaults = null,Object? isDFUMode = null,Object? isLuaMessageListenerActive = null,Object? isPostFirmwareUpdate = null,Object? lastLuaMessage = null,Object? luaMessageCount = null,Object? currentUploadingScript = freezed,Object? lastError = freezed,Object? batteryPercent = freezed,Object? batteryUpdatedAt = freezed,Object? isCharging = null,Object? haloOtaWaitingForBattery = null,Object? device = freezed,Object? dfuDevice = freezed,}) {
  return _then(_DeviceState(
firmwareStatus: null == firmwareStatus ? _self.firmwareStatus : firmwareStatus // ignore: cast_nullable_to_non_nullable
as DeviceUpdateStatus,scriptStatus: null == scriptStatus ? _self.scriptStatus : scriptStatus // ignore: cast_nullable_to_non_nullable
as ScriptUploadStatus,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,scriptProgress: null == scriptProgress ? _self.scriptProgress : scriptProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwareVersion: null == currentFirmwareVersion ? _self.currentFirmwareVersion : currentFirmwareVersion // ignore: cast_nullable_to_non_nullable
as String,currentScriptVersion: null == currentScriptVersion ? _self.currentScriptVersion : currentScriptVersion // ignore: cast_nullable_to_non_nullable
as String,isLuaRunning: null == isLuaRunning ? _self.isLuaRunning : isLuaRunning // ignore: cast_nullable_to_non_nullable
as bool,hardwareFaults: null == hardwareFaults ? _self._hardwareFaults : hardwareFaults // ignore: cast_nullable_to_non_nullable
as Set<String>,isDFUMode: null == isDFUMode ? _self.isDFUMode : isDFUMode // ignore: cast_nullable_to_non_nullable
as bool,isLuaMessageListenerActive: null == isLuaMessageListenerActive ? _self.isLuaMessageListenerActive : isLuaMessageListenerActive // ignore: cast_nullable_to_non_nullable
as bool,isPostFirmwareUpdate: null == isPostFirmwareUpdate ? _self.isPostFirmwareUpdate : isPostFirmwareUpdate // ignore: cast_nullable_to_non_nullable
as bool,lastLuaMessage: null == lastLuaMessage ? _self.lastLuaMessage : lastLuaMessage // ignore: cast_nullable_to_non_nullable
as String,luaMessageCount: null == luaMessageCount ? _self.luaMessageCount : luaMessageCount // ignore: cast_nullable_to_non_nullable
as int,currentUploadingScript: freezed == currentUploadingScript ? _self.currentUploadingScript : currentUploadingScript // ignore: cast_nullable_to_non_nullable
as String?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,batteryPercent: freezed == batteryPercent ? _self.batteryPercent : batteryPercent // ignore: cast_nullable_to_non_nullable
as int?,batteryUpdatedAt: freezed == batteryUpdatedAt ? _self.batteryUpdatedAt : batteryUpdatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,isCharging: null == isCharging ? _self.isCharging : isCharging // ignore: cast_nullable_to_non_nullable
as bool,haloOtaWaitingForBattery: null == haloOtaWaitingForBattery ? _self.haloOtaWaitingForBattery : haloOtaWaitingForBattery // ignore: cast_nullable_to_non_nullable
as bool,device: freezed == device ? _self.device : device // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,dfuDevice: freezed == dfuDevice ? _self.dfuDevice : dfuDevice // ignore: cast_nullable_to_non_nullable
as BrilliantDfuDevice?,
  ));
}


}

// dart format on
