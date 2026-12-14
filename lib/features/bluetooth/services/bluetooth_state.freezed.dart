// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'bluetooth_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BluetoothControllerState {

 BluetoothConnectionState get connectionState; BrilliantDevice? get connectedDevice; BrilliantScannedDevice? get selectedDevice; List<BrilliantScannedDevice> get discoveredDevices; String get deviceName; String get pairedDeviceId; bool get isScanning; double get uploadProgress; String? get errorMessage; DateTime? get lastConnectionTime; DateTime? get lastActivityTime; bool get isAutoReconnecting; int get reconnectAttempts; int get currentMTU; bool get userInitiatedDisconnect; bool get autoReconnectEnabled; int get consecutiveFailures; DateTime? get lastFailureTime; bool get suspectedDeviceReset; double get firmwareUpdateProgress; String? get currentFirmwarePhase; bool get isDfuTransition; String? get originalDeviceId; String? get originalDeviceName; String? get dfuDeviceId; bool get scanningForDfu; DateTime? get connectionStartTime; int get connectionTimeoutSeconds;
/// Create a copy of BluetoothControllerState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BluetoothControllerStateCopyWith<BluetoothControllerState> get copyWith => _$BluetoothControllerStateCopyWithImpl<BluetoothControllerState>(this as BluetoothControllerState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as BluetoothControllerState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BluetoothControllerState&&(identical(other.connectionState, _this.connectionState) || other.connectionState == _this.connectionState)&&(identical(other.connectedDevice, _this.connectedDevice) || other.connectedDevice == _this.connectedDevice)&&(identical(other.selectedDevice, _this.selectedDevice) || other.selectedDevice == _this.selectedDevice)&&const DeepCollectionEquality().equals(other.discoveredDevices, _this.discoveredDevices)&&(identical(other.deviceName, _this.deviceName) || other.deviceName == _this.deviceName)&&(identical(other.pairedDeviceId, _this.pairedDeviceId) || other.pairedDeviceId == _this.pairedDeviceId)&&(identical(other.isScanning, _this.isScanning) || other.isScanning == _this.isScanning)&&(identical(other.uploadProgress, _this.uploadProgress) || other.uploadProgress == _this.uploadProgress)&&(identical(other.errorMessage, _this.errorMessage) || other.errorMessage == _this.errorMessage)&&(identical(other.lastConnectionTime, _this.lastConnectionTime) || other.lastConnectionTime == _this.lastConnectionTime)&&(identical(other.lastActivityTime, _this.lastActivityTime) || other.lastActivityTime == _this.lastActivityTime)&&(identical(other.isAutoReconnecting, _this.isAutoReconnecting) || other.isAutoReconnecting == _this.isAutoReconnecting)&&(identical(other.reconnectAttempts, _this.reconnectAttempts) || other.reconnectAttempts == _this.reconnectAttempts)&&(identical(other.currentMTU, _this.currentMTU) || other.currentMTU == _this.currentMTU)&&(identical(other.userInitiatedDisconnect, _this.userInitiatedDisconnect) || other.userInitiatedDisconnect == _this.userInitiatedDisconnect)&&(identical(other.autoReconnectEnabled, _this.autoReconnectEnabled) || other.autoReconnectEnabled == _this.autoReconnectEnabled)&&(identical(other.consecutiveFailures, _this.consecutiveFailures) || other.consecutiveFailures == _this.consecutiveFailures)&&(identical(other.lastFailureTime, _this.lastFailureTime) || other.lastFailureTime == _this.lastFailureTime)&&(identical(other.suspectedDeviceReset, _this.suspectedDeviceReset) || other.suspectedDeviceReset == _this.suspectedDeviceReset)&&(identical(other.firmwareUpdateProgress, _this.firmwareUpdateProgress) || other.firmwareUpdateProgress == _this.firmwareUpdateProgress)&&(identical(other.currentFirmwarePhase, _this.currentFirmwarePhase) || other.currentFirmwarePhase == _this.currentFirmwarePhase)&&(identical(other.isDfuTransition, _this.isDfuTransition) || other.isDfuTransition == _this.isDfuTransition)&&(identical(other.originalDeviceId, _this.originalDeviceId) || other.originalDeviceId == _this.originalDeviceId)&&(identical(other.originalDeviceName, _this.originalDeviceName) || other.originalDeviceName == _this.originalDeviceName)&&(identical(other.dfuDeviceId, _this.dfuDeviceId) || other.dfuDeviceId == _this.dfuDeviceId)&&(identical(other.scanningForDfu, _this.scanningForDfu) || other.scanningForDfu == _this.scanningForDfu)&&(identical(other.connectionStartTime, _this.connectionStartTime) || other.connectionStartTime == _this.connectionStartTime)&&(identical(other.connectionTimeoutSeconds, _this.connectionTimeoutSeconds) || other.connectionTimeoutSeconds == _this.connectionTimeoutSeconds));
}


@override
int get hashCode {
  final _this = this as BluetoothControllerState;
  return Object.hashAll([runtimeType,_this.connectionState,_this.connectedDevice,_this.selectedDevice,const DeepCollectionEquality().hash(_this.discoveredDevices),_this.deviceName,_this.pairedDeviceId,_this.isScanning,_this.uploadProgress,_this.errorMessage,_this.lastConnectionTime,_this.lastActivityTime,_this.isAutoReconnecting,_this.reconnectAttempts,_this.currentMTU,_this.userInitiatedDisconnect,_this.autoReconnectEnabled,_this.consecutiveFailures,_this.lastFailureTime,_this.suspectedDeviceReset,_this.firmwareUpdateProgress,_this.currentFirmwarePhase,_this.isDfuTransition,_this.originalDeviceId,_this.originalDeviceName,_this.dfuDeviceId,_this.scanningForDfu,_this.connectionStartTime,_this.connectionTimeoutSeconds]);
}

@override
String toString() {
  final _this = this as BluetoothControllerState;
  return 'BluetoothControllerState(connectionState: ${_this.connectionState}, connectedDevice: ${_this.connectedDevice}, selectedDevice: ${_this.selectedDevice}, discoveredDevices: ${_this.discoveredDevices}, deviceName: ${_this.deviceName}, pairedDeviceId: ${_this.pairedDeviceId}, isScanning: ${_this.isScanning}, uploadProgress: ${_this.uploadProgress}, errorMessage: ${_this.errorMessage}, lastConnectionTime: ${_this.lastConnectionTime}, lastActivityTime: ${_this.lastActivityTime}, isAutoReconnecting: ${_this.isAutoReconnecting}, reconnectAttempts: ${_this.reconnectAttempts}, currentMTU: ${_this.currentMTU}, userInitiatedDisconnect: ${_this.userInitiatedDisconnect}, autoReconnectEnabled: ${_this.autoReconnectEnabled}, consecutiveFailures: ${_this.consecutiveFailures}, lastFailureTime: ${_this.lastFailureTime}, suspectedDeviceReset: ${_this.suspectedDeviceReset}, firmwareUpdateProgress: ${_this.firmwareUpdateProgress}, currentFirmwarePhase: ${_this.currentFirmwarePhase}, isDfuTransition: ${_this.isDfuTransition}, originalDeviceId: ${_this.originalDeviceId}, originalDeviceName: ${_this.originalDeviceName}, dfuDeviceId: ${_this.dfuDeviceId}, scanningForDfu: ${_this.scanningForDfu}, connectionStartTime: ${_this.connectionStartTime}, connectionTimeoutSeconds: ${_this.connectionTimeoutSeconds})';
}


}

/// @nodoc
abstract mixin class $BluetoothControllerStateCopyWith<$Res>  {
  factory $BluetoothControllerStateCopyWith(BluetoothControllerState value, $Res Function(BluetoothControllerState) _then) = _$BluetoothControllerStateCopyWithImpl;
@useResult
$Res call({
 BluetoothConnectionState connectionState, BrilliantDevice? connectedDevice, BrilliantScannedDevice? selectedDevice, List<BrilliantScannedDevice> discoveredDevices, String deviceName, String pairedDeviceId, bool isScanning, double uploadProgress, String? errorMessage, DateTime? lastConnectionTime, DateTime? lastActivityTime, bool isAutoReconnecting, int reconnectAttempts, int currentMTU, bool userInitiatedDisconnect, bool autoReconnectEnabled, int consecutiveFailures, DateTime? lastFailureTime, bool suspectedDeviceReset, double firmwareUpdateProgress, String? currentFirmwarePhase, bool isDfuTransition, String? originalDeviceId, String? originalDeviceName, String? dfuDeviceId, bool scanningForDfu, DateTime? connectionStartTime, int connectionTimeoutSeconds
});




}
/// @nodoc
class _$BluetoothControllerStateCopyWithImpl<$Res>
    implements $BluetoothControllerStateCopyWith<$Res> {
  _$BluetoothControllerStateCopyWithImpl(this._self, this._then);

  final BluetoothControllerState _self;
  final $Res Function(BluetoothControllerState) _then;

/// Create a copy of BluetoothControllerState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? connectionState = null,Object? connectedDevice = freezed,Object? selectedDevice = freezed,Object? discoveredDevices = null,Object? deviceName = null,Object? pairedDeviceId = null,Object? isScanning = null,Object? uploadProgress = null,Object? errorMessage = freezed,Object? lastConnectionTime = freezed,Object? lastActivityTime = freezed,Object? isAutoReconnecting = null,Object? reconnectAttempts = null,Object? currentMTU = null,Object? userInitiatedDisconnect = null,Object? autoReconnectEnabled = null,Object? consecutiveFailures = null,Object? lastFailureTime = freezed,Object? suspectedDeviceReset = null,Object? firmwareUpdateProgress = null,Object? currentFirmwarePhase = freezed,Object? isDfuTransition = null,Object? originalDeviceId = freezed,Object? originalDeviceName = freezed,Object? dfuDeviceId = freezed,Object? scanningForDfu = null,Object? connectionStartTime = freezed,Object? connectionTimeoutSeconds = null,}) {
  return _then(BluetoothControllerState(
connectionState: null == connectionState ? _self.connectionState : connectionState // ignore: cast_nullable_to_non_nullable
as BluetoothConnectionState,connectedDevice: freezed == connectedDevice ? _self.connectedDevice : connectedDevice // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,selectedDevice: freezed == selectedDevice ? _self.selectedDevice : selectedDevice // ignore: cast_nullable_to_non_nullable
as BrilliantScannedDevice?,discoveredDevices: null == discoveredDevices ? _self.discoveredDevices : discoveredDevices // ignore: cast_nullable_to_non_nullable
as List<BrilliantScannedDevice>,deviceName: null == deviceName ? _self.deviceName : deviceName // ignore: cast_nullable_to_non_nullable
as String,pairedDeviceId: null == pairedDeviceId ? _self.pairedDeviceId : pairedDeviceId // ignore: cast_nullable_to_non_nullable
as String,isScanning: null == isScanning ? _self.isScanning : isScanning // ignore: cast_nullable_to_non_nullable
as bool,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,lastConnectionTime: freezed == lastConnectionTime ? _self.lastConnectionTime : lastConnectionTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastActivityTime: freezed == lastActivityTime ? _self.lastActivityTime : lastActivityTime // ignore: cast_nullable_to_non_nullable
as DateTime?,isAutoReconnecting: null == isAutoReconnecting ? _self.isAutoReconnecting : isAutoReconnecting // ignore: cast_nullable_to_non_nullable
as bool,reconnectAttempts: null == reconnectAttempts ? _self.reconnectAttempts : reconnectAttempts // ignore: cast_nullable_to_non_nullable
as int,currentMTU: null == currentMTU ? _self.currentMTU : currentMTU // ignore: cast_nullable_to_non_nullable
as int,userInitiatedDisconnect: null == userInitiatedDisconnect ? _self.userInitiatedDisconnect : userInitiatedDisconnect // ignore: cast_nullable_to_non_nullable
as bool,autoReconnectEnabled: null == autoReconnectEnabled ? _self.autoReconnectEnabled : autoReconnectEnabled // ignore: cast_nullable_to_non_nullable
as bool,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,lastFailureTime: freezed == lastFailureTime ? _self.lastFailureTime : lastFailureTime // ignore: cast_nullable_to_non_nullable
as DateTime?,suspectedDeviceReset: null == suspectedDeviceReset ? _self.suspectedDeviceReset : suspectedDeviceReset // ignore: cast_nullable_to_non_nullable
as bool,firmwareUpdateProgress: null == firmwareUpdateProgress ? _self.firmwareUpdateProgress : firmwareUpdateProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwarePhase: freezed == currentFirmwarePhase ? _self.currentFirmwarePhase : currentFirmwarePhase // ignore: cast_nullable_to_non_nullable
as String?,isDfuTransition: null == isDfuTransition ? _self.isDfuTransition : isDfuTransition // ignore: cast_nullable_to_non_nullable
as bool,originalDeviceId: freezed == originalDeviceId ? _self.originalDeviceId : originalDeviceId // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceName: freezed == originalDeviceName ? _self.originalDeviceName : originalDeviceName // ignore: cast_nullable_to_non_nullable
as String?,dfuDeviceId: freezed == dfuDeviceId ? _self.dfuDeviceId : dfuDeviceId // ignore: cast_nullable_to_non_nullable
as String?,scanningForDfu: null == scanningForDfu ? _self.scanningForDfu : scanningForDfu // ignore: cast_nullable_to_non_nullable
as bool,connectionStartTime: freezed == connectionStartTime ? _self.connectionStartTime : connectionStartTime // ignore: cast_nullable_to_non_nullable
as DateTime?,connectionTimeoutSeconds: null == connectionTimeoutSeconds ? _self.connectionTimeoutSeconds : connectionTimeoutSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [BluetoothControllerState].
extension BluetoothControllerStatePatterns on BluetoothControllerState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BluetoothControllerState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BluetoothControllerState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BluetoothControllerState value)  $default,){
final _that = this;
switch (_that) {
case _BluetoothControllerState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BluetoothControllerState value)?  $default,){
final _that = this;
switch (_that) {
case _BluetoothControllerState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( BluetoothConnectionState connectionState,  BrilliantDevice? connectedDevice,  BrilliantScannedDevice? selectedDevice,  List<BrilliantScannedDevice> discoveredDevices,  String deviceName,  String pairedDeviceId,  bool isScanning,  double uploadProgress,  String? errorMessage,  DateTime? lastConnectionTime,  DateTime? lastActivityTime,  bool isAutoReconnecting,  int reconnectAttempts,  int currentMTU,  bool userInitiatedDisconnect,  bool autoReconnectEnabled,  int consecutiveFailures,  DateTime? lastFailureTime,  bool suspectedDeviceReset,  double firmwareUpdateProgress,  String? currentFirmwarePhase,  bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  String? dfuDeviceId,  bool scanningForDfu,  DateTime? connectionStartTime,  int connectionTimeoutSeconds)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BluetoothControllerState() when $default != null:
return $default(_that.connectionState,_that.connectedDevice,_that.selectedDevice,_that.discoveredDevices,_that.deviceName,_that.pairedDeviceId,_that.isScanning,_that.uploadProgress,_that.errorMessage,_that.lastConnectionTime,_that.lastActivityTime,_that.isAutoReconnecting,_that.reconnectAttempts,_that.currentMTU,_that.userInitiatedDisconnect,_that.autoReconnectEnabled,_that.consecutiveFailures,_that.lastFailureTime,_that.suspectedDeviceReset,_that.firmwareUpdateProgress,_that.currentFirmwarePhase,_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.dfuDeviceId,_that.scanningForDfu,_that.connectionStartTime,_that.connectionTimeoutSeconds);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( BluetoothConnectionState connectionState,  BrilliantDevice? connectedDevice,  BrilliantScannedDevice? selectedDevice,  List<BrilliantScannedDevice> discoveredDevices,  String deviceName,  String pairedDeviceId,  bool isScanning,  double uploadProgress,  String? errorMessage,  DateTime? lastConnectionTime,  DateTime? lastActivityTime,  bool isAutoReconnecting,  int reconnectAttempts,  int currentMTU,  bool userInitiatedDisconnect,  bool autoReconnectEnabled,  int consecutiveFailures,  DateTime? lastFailureTime,  bool suspectedDeviceReset,  double firmwareUpdateProgress,  String? currentFirmwarePhase,  bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  String? dfuDeviceId,  bool scanningForDfu,  DateTime? connectionStartTime,  int connectionTimeoutSeconds)  $default,) {final _that = this;
switch (_that) {
case _BluetoothControllerState():
return $default(_that.connectionState,_that.connectedDevice,_that.selectedDevice,_that.discoveredDevices,_that.deviceName,_that.pairedDeviceId,_that.isScanning,_that.uploadProgress,_that.errorMessage,_that.lastConnectionTime,_that.lastActivityTime,_that.isAutoReconnecting,_that.reconnectAttempts,_that.currentMTU,_that.userInitiatedDisconnect,_that.autoReconnectEnabled,_that.consecutiveFailures,_that.lastFailureTime,_that.suspectedDeviceReset,_that.firmwareUpdateProgress,_that.currentFirmwarePhase,_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.dfuDeviceId,_that.scanningForDfu,_that.connectionStartTime,_that.connectionTimeoutSeconds);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( BluetoothConnectionState connectionState,  BrilliantDevice? connectedDevice,  BrilliantScannedDevice? selectedDevice,  List<BrilliantScannedDevice> discoveredDevices,  String deviceName,  String pairedDeviceId,  bool isScanning,  double uploadProgress,  String? errorMessage,  DateTime? lastConnectionTime,  DateTime? lastActivityTime,  bool isAutoReconnecting,  int reconnectAttempts,  int currentMTU,  bool userInitiatedDisconnect,  bool autoReconnectEnabled,  int consecutiveFailures,  DateTime? lastFailureTime,  bool suspectedDeviceReset,  double firmwareUpdateProgress,  String? currentFirmwarePhase,  bool isDfuTransition,  String? originalDeviceId,  String? originalDeviceName,  String? dfuDeviceId,  bool scanningForDfu,  DateTime? connectionStartTime,  int connectionTimeoutSeconds)?  $default,) {final _that = this;
switch (_that) {
case _BluetoothControllerState() when $default != null:
return $default(_that.connectionState,_that.connectedDevice,_that.selectedDevice,_that.discoveredDevices,_that.deviceName,_that.pairedDeviceId,_that.isScanning,_that.uploadProgress,_that.errorMessage,_that.lastConnectionTime,_that.lastActivityTime,_that.isAutoReconnecting,_that.reconnectAttempts,_that.currentMTU,_that.userInitiatedDisconnect,_that.autoReconnectEnabled,_that.consecutiveFailures,_that.lastFailureTime,_that.suspectedDeviceReset,_that.firmwareUpdateProgress,_that.currentFirmwarePhase,_that.isDfuTransition,_that.originalDeviceId,_that.originalDeviceName,_that.dfuDeviceId,_that.scanningForDfu,_that.connectionStartTime,_that.connectionTimeoutSeconds);case _:
  return null;

}
}

}

/// @nodoc


class _BluetoothControllerState implements BluetoothControllerState {
  const _BluetoothControllerState({this.connectionState = BluetoothConnectionState.disconnected, this.connectedDevice, this.selectedDevice,  List<BrilliantScannedDevice> discoveredDevices = const [], this.deviceName = "", this.pairedDeviceId = "", this.isScanning = false, this.uploadProgress = 0.0, this.errorMessage = null, this.lastConnectionTime = null, this.lastActivityTime = null, this.isAutoReconnecting = false, this.reconnectAttempts = 0, this.currentMTU = 5000, this.userInitiatedDisconnect = false, this.autoReconnectEnabled = true, this.consecutiveFailures = 0, this.lastFailureTime = null, this.suspectedDeviceReset = false, this.firmwareUpdateProgress = 0.0, this.currentFirmwarePhase = null, this.isDfuTransition = false, this.originalDeviceId = null, this.originalDeviceName = null, this.dfuDeviceId = null, this.scanningForDfu = false, this.connectionStartTime = null, this.connectionTimeoutSeconds = 15}): _discoveredDevices = discoveredDevices;
  

@override@JsonKey() final  BluetoothConnectionState connectionState;
@override final  BrilliantDevice? connectedDevice;
@override final  BrilliantScannedDevice? selectedDevice;
 final  List<BrilliantScannedDevice> _discoveredDevices;
@override@JsonKey() List<BrilliantScannedDevice> get discoveredDevices {
  if (_discoveredDevices is EqualUnmodifiableListView) return _discoveredDevices;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_discoveredDevices);
}

@override@JsonKey() final  String deviceName;
@override@JsonKey() final  String pairedDeviceId;
@override@JsonKey() final  bool isScanning;
@override@JsonKey() final  double uploadProgress;
@override@JsonKey() final  String? errorMessage;
@override@JsonKey() final  DateTime? lastConnectionTime;
@override@JsonKey() final  DateTime? lastActivityTime;
@override@JsonKey() final  bool isAutoReconnecting;
@override@JsonKey() final  int reconnectAttempts;
@override@JsonKey() final  int currentMTU;
@override@JsonKey() final  bool userInitiatedDisconnect;
@override@JsonKey() final  bool autoReconnectEnabled;
@override@JsonKey() final  int consecutiveFailures;
@override@JsonKey() final  DateTime? lastFailureTime;
@override@JsonKey() final  bool suspectedDeviceReset;
@override@JsonKey() final  double firmwareUpdateProgress;
@override@JsonKey() final  String? currentFirmwarePhase;
@override@JsonKey() final  bool isDfuTransition;
@override@JsonKey() final  String? originalDeviceId;
@override@JsonKey() final  String? originalDeviceName;
@override@JsonKey() final  String? dfuDeviceId;
@override@JsonKey() final  bool scanningForDfu;
@override@JsonKey() final  DateTime? connectionStartTime;
@override@JsonKey() final  int connectionTimeoutSeconds;

/// Create a copy of BluetoothControllerState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BluetoothControllerStateCopyWith<_BluetoothControllerState> get copyWith => __$BluetoothControllerStateCopyWithImpl<_BluetoothControllerState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BluetoothControllerState&&(identical(other.connectionState, connectionState) || other.connectionState == connectionState)&&(identical(other.connectedDevice, connectedDevice) || other.connectedDevice == connectedDevice)&&(identical(other.selectedDevice, selectedDevice) || other.selectedDevice == selectedDevice)&&const DeepCollectionEquality().equals(other.discoveredDevices, _discoveredDevices)&&(identical(other.deviceName, deviceName) || other.deviceName == deviceName)&&(identical(other.pairedDeviceId, pairedDeviceId) || other.pairedDeviceId == pairedDeviceId)&&(identical(other.isScanning, isScanning) || other.isScanning == isScanning)&&(identical(other.uploadProgress, uploadProgress) || other.uploadProgress == uploadProgress)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.lastConnectionTime, lastConnectionTime) || other.lastConnectionTime == lastConnectionTime)&&(identical(other.lastActivityTime, lastActivityTime) || other.lastActivityTime == lastActivityTime)&&(identical(other.isAutoReconnecting, isAutoReconnecting) || other.isAutoReconnecting == isAutoReconnecting)&&(identical(other.reconnectAttempts, reconnectAttempts) || other.reconnectAttempts == reconnectAttempts)&&(identical(other.currentMTU, currentMTU) || other.currentMTU == currentMTU)&&(identical(other.userInitiatedDisconnect, userInitiatedDisconnect) || other.userInitiatedDisconnect == userInitiatedDisconnect)&&(identical(other.autoReconnectEnabled, autoReconnectEnabled) || other.autoReconnectEnabled == autoReconnectEnabled)&&(identical(other.consecutiveFailures, consecutiveFailures) || other.consecutiveFailures == consecutiveFailures)&&(identical(other.lastFailureTime, lastFailureTime) || other.lastFailureTime == lastFailureTime)&&(identical(other.suspectedDeviceReset, suspectedDeviceReset) || other.suspectedDeviceReset == suspectedDeviceReset)&&(identical(other.firmwareUpdateProgress, firmwareUpdateProgress) || other.firmwareUpdateProgress == firmwareUpdateProgress)&&(identical(other.currentFirmwarePhase, currentFirmwarePhase) || other.currentFirmwarePhase == currentFirmwarePhase)&&(identical(other.isDfuTransition, isDfuTransition) || other.isDfuTransition == isDfuTransition)&&(identical(other.originalDeviceId, originalDeviceId) || other.originalDeviceId == originalDeviceId)&&(identical(other.originalDeviceName, originalDeviceName) || other.originalDeviceName == originalDeviceName)&&(identical(other.dfuDeviceId, dfuDeviceId) || other.dfuDeviceId == dfuDeviceId)&&(identical(other.scanningForDfu, scanningForDfu) || other.scanningForDfu == scanningForDfu)&&(identical(other.connectionStartTime, connectionStartTime) || other.connectionStartTime == connectionStartTime)&&(identical(other.connectionTimeoutSeconds, connectionTimeoutSeconds) || other.connectionTimeoutSeconds == connectionTimeoutSeconds));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,connectionState,connectedDevice,selectedDevice,const DeepCollectionEquality().hash(_discoveredDevices),deviceName,pairedDeviceId,isScanning,uploadProgress,errorMessage,lastConnectionTime,lastActivityTime,isAutoReconnecting,reconnectAttempts,currentMTU,userInitiatedDisconnect,autoReconnectEnabled,consecutiveFailures,lastFailureTime,suspectedDeviceReset,firmwareUpdateProgress,currentFirmwarePhase,isDfuTransition,originalDeviceId,originalDeviceName,dfuDeviceId,scanningForDfu,connectionStartTime,connectionTimeoutSeconds]);
}

@override
String toString() {
    return 'BluetoothControllerState(connectionState: $connectionState, connectedDevice: $connectedDevice, selectedDevice: $selectedDevice, discoveredDevices: $discoveredDevices, deviceName: $deviceName, pairedDeviceId: $pairedDeviceId, isScanning: $isScanning, uploadProgress: $uploadProgress, errorMessage: $errorMessage, lastConnectionTime: $lastConnectionTime, lastActivityTime: $lastActivityTime, isAutoReconnecting: $isAutoReconnecting, reconnectAttempts: $reconnectAttempts, currentMTU: $currentMTU, userInitiatedDisconnect: $userInitiatedDisconnect, autoReconnectEnabled: $autoReconnectEnabled, consecutiveFailures: $consecutiveFailures, lastFailureTime: $lastFailureTime, suspectedDeviceReset: $suspectedDeviceReset, firmwareUpdateProgress: $firmwareUpdateProgress, currentFirmwarePhase: $currentFirmwarePhase, isDfuTransition: $isDfuTransition, originalDeviceId: $originalDeviceId, originalDeviceName: $originalDeviceName, dfuDeviceId: $dfuDeviceId, scanningForDfu: $scanningForDfu, connectionStartTime: $connectionStartTime, connectionTimeoutSeconds: $connectionTimeoutSeconds)';
}


}

/// @nodoc
abstract mixin class _$BluetoothControllerStateCopyWith<$Res> implements $BluetoothControllerStateCopyWith<$Res> {
  factory _$BluetoothControllerStateCopyWith(_BluetoothControllerState value, $Res Function(_BluetoothControllerState) _then) = __$BluetoothControllerStateCopyWithImpl;
@override @useResult
$Res call({
 BluetoothConnectionState connectionState, BrilliantDevice? connectedDevice, BrilliantScannedDevice? selectedDevice, List<BrilliantScannedDevice> discoveredDevices, String deviceName, String pairedDeviceId, bool isScanning, double uploadProgress, String? errorMessage, DateTime? lastConnectionTime, DateTime? lastActivityTime, bool isAutoReconnecting, int reconnectAttempts, int currentMTU, bool userInitiatedDisconnect, bool autoReconnectEnabled, int consecutiveFailures, DateTime? lastFailureTime, bool suspectedDeviceReset, double firmwareUpdateProgress, String? currentFirmwarePhase, bool isDfuTransition, String? originalDeviceId, String? originalDeviceName, String? dfuDeviceId, bool scanningForDfu, DateTime? connectionStartTime, int connectionTimeoutSeconds
});




}
/// @nodoc
class __$BluetoothControllerStateCopyWithImpl<$Res>
    implements _$BluetoothControllerStateCopyWith<$Res> {
  __$BluetoothControllerStateCopyWithImpl(this._self, this._then);

  final _BluetoothControllerState _self;
  final $Res Function(_BluetoothControllerState) _then;

/// Create a copy of BluetoothControllerState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? connectionState = null,Object? connectedDevice = freezed,Object? selectedDevice = freezed,Object? discoveredDevices = null,Object? deviceName = null,Object? pairedDeviceId = null,Object? isScanning = null,Object? uploadProgress = null,Object? errorMessage = freezed,Object? lastConnectionTime = freezed,Object? lastActivityTime = freezed,Object? isAutoReconnecting = null,Object? reconnectAttempts = null,Object? currentMTU = null,Object? userInitiatedDisconnect = null,Object? autoReconnectEnabled = null,Object? consecutiveFailures = null,Object? lastFailureTime = freezed,Object? suspectedDeviceReset = null,Object? firmwareUpdateProgress = null,Object? currentFirmwarePhase = freezed,Object? isDfuTransition = null,Object? originalDeviceId = freezed,Object? originalDeviceName = freezed,Object? dfuDeviceId = freezed,Object? scanningForDfu = null,Object? connectionStartTime = freezed,Object? connectionTimeoutSeconds = null,}) {
  return _then(_BluetoothControllerState(
connectionState: null == connectionState ? _self.connectionState : connectionState // ignore: cast_nullable_to_non_nullable
as BluetoothConnectionState,connectedDevice: freezed == connectedDevice ? _self.connectedDevice : connectedDevice // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,selectedDevice: freezed == selectedDevice ? _self.selectedDevice : selectedDevice // ignore: cast_nullable_to_non_nullable
as BrilliantScannedDevice?,discoveredDevices: null == discoveredDevices ? _self._discoveredDevices : discoveredDevices // ignore: cast_nullable_to_non_nullable
as List<BrilliantScannedDevice>,deviceName: null == deviceName ? _self.deviceName : deviceName // ignore: cast_nullable_to_non_nullable
as String,pairedDeviceId: null == pairedDeviceId ? _self.pairedDeviceId : pairedDeviceId // ignore: cast_nullable_to_non_nullable
as String,isScanning: null == isScanning ? _self.isScanning : isScanning // ignore: cast_nullable_to_non_nullable
as bool,uploadProgress: null == uploadProgress ? _self.uploadProgress : uploadProgress // ignore: cast_nullable_to_non_nullable
as double,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,lastConnectionTime: freezed == lastConnectionTime ? _self.lastConnectionTime : lastConnectionTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastActivityTime: freezed == lastActivityTime ? _self.lastActivityTime : lastActivityTime // ignore: cast_nullable_to_non_nullable
as DateTime?,isAutoReconnecting: null == isAutoReconnecting ? _self.isAutoReconnecting : isAutoReconnecting // ignore: cast_nullable_to_non_nullable
as bool,reconnectAttempts: null == reconnectAttempts ? _self.reconnectAttempts : reconnectAttempts // ignore: cast_nullable_to_non_nullable
as int,currentMTU: null == currentMTU ? _self.currentMTU : currentMTU // ignore: cast_nullable_to_non_nullable
as int,userInitiatedDisconnect: null == userInitiatedDisconnect ? _self.userInitiatedDisconnect : userInitiatedDisconnect // ignore: cast_nullable_to_non_nullable
as bool,autoReconnectEnabled: null == autoReconnectEnabled ? _self.autoReconnectEnabled : autoReconnectEnabled // ignore: cast_nullable_to_non_nullable
as bool,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,lastFailureTime: freezed == lastFailureTime ? _self.lastFailureTime : lastFailureTime // ignore: cast_nullable_to_non_nullable
as DateTime?,suspectedDeviceReset: null == suspectedDeviceReset ? _self.suspectedDeviceReset : suspectedDeviceReset // ignore: cast_nullable_to_non_nullable
as bool,firmwareUpdateProgress: null == firmwareUpdateProgress ? _self.firmwareUpdateProgress : firmwareUpdateProgress // ignore: cast_nullable_to_non_nullable
as double,currentFirmwarePhase: freezed == currentFirmwarePhase ? _self.currentFirmwarePhase : currentFirmwarePhase // ignore: cast_nullable_to_non_nullable
as String?,isDfuTransition: null == isDfuTransition ? _self.isDfuTransition : isDfuTransition // ignore: cast_nullable_to_non_nullable
as bool,originalDeviceId: freezed == originalDeviceId ? _self.originalDeviceId : originalDeviceId // ignore: cast_nullable_to_non_nullable
as String?,originalDeviceName: freezed == originalDeviceName ? _self.originalDeviceName : originalDeviceName // ignore: cast_nullable_to_non_nullable
as String?,dfuDeviceId: freezed == dfuDeviceId ? _self.dfuDeviceId : dfuDeviceId // ignore: cast_nullable_to_non_nullable
as String?,scanningForDfu: null == scanningForDfu ? _self.scanningForDfu : scanningForDfu // ignore: cast_nullable_to_non_nullable
as bool,connectionStartTime: freezed == connectionStartTime ? _self.connectionStartTime : connectionStartTime // ignore: cast_nullable_to_non_nullable
as DateTime?,connectionTimeoutSeconds: null == connectionTimeoutSeconds ? _self.connectionTimeoutSeconds : connectionTimeoutSeconds // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
