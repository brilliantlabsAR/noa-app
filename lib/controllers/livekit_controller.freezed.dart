// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'livekit_controller.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AgentParticipant implements DiagnosticableTreeMixin {

 String get identity; RemoteParticipant? get participant; RemoteTrackPublication<RemoteTrack>? get audioPublication; bool get isSubscribed;
/// Create a copy of AgentParticipant
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AgentParticipantCopyWith<AgentParticipant> get copyWith => _$AgentParticipantCopyWithImpl<AgentParticipant>(this as AgentParticipant, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as AgentParticipant;
  properties
    ..add(DiagnosticsProperty('type', 'AgentParticipant'))
    ..add(DiagnosticsProperty('identity', _this.identity))..add(DiagnosticsProperty('participant', _this.participant))..add(DiagnosticsProperty('audioPublication', _this.audioPublication))..add(DiagnosticsProperty('isSubscribed', _this.isSubscribed));
}

@override
bool operator ==(Object other) {
  final _this = this as AgentParticipant;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AgentParticipant&&(identical(other.identity, _this.identity) || other.identity == _this.identity)&&(identical(other.participant, _this.participant) || other.participant == _this.participant)&&(identical(other.audioPublication, _this.audioPublication) || other.audioPublication == _this.audioPublication)&&(identical(other.isSubscribed, _this.isSubscribed) || other.isSubscribed == _this.isSubscribed));
}


@override
int get hashCode {
  final _this = this as AgentParticipant;
  return Object.hash(runtimeType,_this.identity,_this.participant,_this.audioPublication,_this.isSubscribed);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as AgentParticipant;
  return 'AgentParticipant(identity: ${_this.identity}, participant: ${_this.participant}, audioPublication: ${_this.audioPublication}, isSubscribed: ${_this.isSubscribed})';
}


}

/// @nodoc
abstract mixin class $AgentParticipantCopyWith<$Res>  {
  factory $AgentParticipantCopyWith(AgentParticipant value, $Res Function(AgentParticipant) _then) = _$AgentParticipantCopyWithImpl;
@useResult
$Res call({
 String identity, RemoteParticipant? participant, RemoteTrackPublication<RemoteTrack>? audioPublication, bool isSubscribed
});




}
/// @nodoc
class _$AgentParticipantCopyWithImpl<$Res>
    implements $AgentParticipantCopyWith<$Res> {
  _$AgentParticipantCopyWithImpl(this._self, this._then);

  final AgentParticipant _self;
  final $Res Function(AgentParticipant) _then;

/// Create a copy of AgentParticipant
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? identity = null,Object? participant = freezed,Object? audioPublication = freezed,Object? isSubscribed = null,}) {
  return _then(AgentParticipant(
identity: null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as String,participant: freezed == participant ? _self.participant : participant // ignore: cast_nullable_to_non_nullable
as RemoteParticipant?,audioPublication: freezed == audioPublication ? _self.audioPublication : audioPublication // ignore: cast_nullable_to_non_nullable
as RemoteTrackPublication<RemoteTrack>?,isSubscribed: null == isSubscribed ? _self.isSubscribed : isSubscribed // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [AgentParticipant].
extension AgentParticipantPatterns on AgentParticipant {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AgentParticipant value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AgentParticipant() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AgentParticipant value)  $default,){
final _that = this;
switch (_that) {
case _AgentParticipant():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AgentParticipant value)?  $default,){
final _that = this;
switch (_that) {
case _AgentParticipant() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String identity,  RemoteParticipant? participant,  RemoteTrackPublication<RemoteTrack>? audioPublication,  bool isSubscribed)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AgentParticipant() when $default != null:
return $default(_that.identity,_that.participant,_that.audioPublication,_that.isSubscribed);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String identity,  RemoteParticipant? participant,  RemoteTrackPublication<RemoteTrack>? audioPublication,  bool isSubscribed)  $default,) {final _that = this;
switch (_that) {
case _AgentParticipant():
return $default(_that.identity,_that.participant,_that.audioPublication,_that.isSubscribed);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String identity,  RemoteParticipant? participant,  RemoteTrackPublication<RemoteTrack>? audioPublication,  bool isSubscribed)?  $default,) {final _that = this;
switch (_that) {
case _AgentParticipant() when $default != null:
return $default(_that.identity,_that.participant,_that.audioPublication,_that.isSubscribed);case _:
  return null;

}
}

}

/// @nodoc


class _AgentParticipant with DiagnosticableTreeMixin implements AgentParticipant {
  const _AgentParticipant({required this.identity, this.participant, this.audioPublication, this.isSubscribed = false});
  

@override final  String identity;
@override final  RemoteParticipant? participant;
@override final  RemoteTrackPublication<RemoteTrack>? audioPublication;
@override@JsonKey() final  bool isSubscribed;

/// Create a copy of AgentParticipant
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AgentParticipantCopyWith<_AgentParticipant> get copyWith => __$AgentParticipantCopyWithImpl<_AgentParticipant>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'AgentParticipant'))
    ..add(DiagnosticsProperty('identity', identity))..add(DiagnosticsProperty('participant', participant))..add(DiagnosticsProperty('audioPublication', audioPublication))..add(DiagnosticsProperty('isSubscribed', isSubscribed));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AgentParticipant&&(identical(other.identity, identity) || other.identity == identity)&&(identical(other.participant, participant) || other.participant == participant)&&(identical(other.audioPublication, audioPublication) || other.audioPublication == audioPublication)&&(identical(other.isSubscribed, isSubscribed) || other.isSubscribed == isSubscribed));
}


@override
int get hashCode {
    return Object.hash(runtimeType,identity,participant,audioPublication,isSubscribed);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'AgentParticipant(identity: $identity, participant: $participant, audioPublication: $audioPublication, isSubscribed: $isSubscribed)';
}


}

/// @nodoc
abstract mixin class _$AgentParticipantCopyWith<$Res> implements $AgentParticipantCopyWith<$Res> {
  factory _$AgentParticipantCopyWith(_AgentParticipant value, $Res Function(_AgentParticipant) _then) = __$AgentParticipantCopyWithImpl;
@override @useResult
$Res call({
 String identity, RemoteParticipant? participant, RemoteTrackPublication<RemoteTrack>? audioPublication, bool isSubscribed
});




}
/// @nodoc
class __$AgentParticipantCopyWithImpl<$Res>
    implements _$AgentParticipantCopyWith<$Res> {
  __$AgentParticipantCopyWithImpl(this._self, this._then);

  final _AgentParticipant _self;
  final $Res Function(_AgentParticipant) _then;

/// Create a copy of AgentParticipant
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? identity = null,Object? participant = freezed,Object? audioPublication = freezed,Object? isSubscribed = null,}) {
  return _then(_AgentParticipant(
identity: null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as String,participant: freezed == participant ? _self.participant : participant // ignore: cast_nullable_to_non_nullable
as RemoteParticipant?,audioPublication: freezed == audioPublication ? _self.audioPublication : audioPublication // ignore: cast_nullable_to_non_nullable
as RemoteTrackPublication<RemoteTrack>?,isSubscribed: null == isSubscribed ? _self.isSubscribed : isSubscribed // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

/// @nodoc
mixin _$LiveKitState implements DiagnosticableTreeMixin {

 RoomConnectionStatus get roomStatus; SessionPhase get sessionPhase; ConnectionDetails? get connectionDetails; AgentParticipant? get agent; bool get isCaptureSessionActive; bool get isMicUplinkActive; bool get isPhotoTimerRunning; bool get isTranscriptionEnabled; int get audioBytesSent; int get imageBytesSent; DateTime? get streamStartTime; String? get lastError; bool get photosEnabled; BrilliantDevice? get device; bool get isInitialStartup; bool get manuallyDisconnected; int get consecutiveFailures; DateTime? get lastFailureTime;/// Resolved once at session join / device bind — single source of truth
/// for pipeline routing (see [VoiceSessionMode.resolve]).
 VoiceSessionMode get voiceSessionMode;
/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LiveKitStateCopyWith<LiveKitState> get copyWith => _$LiveKitStateCopyWithImpl<LiveKitState>(this as LiveKitState, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
  final _this = this as LiveKitState;
  properties
    ..add(DiagnosticsProperty('type', 'LiveKitState'))
    ..add(DiagnosticsProperty('roomStatus', _this.roomStatus))..add(DiagnosticsProperty('sessionPhase', _this.sessionPhase))..add(DiagnosticsProperty('connectionDetails', _this.connectionDetails))..add(DiagnosticsProperty('agent', _this.agent))..add(DiagnosticsProperty('isCaptureSessionActive', _this.isCaptureSessionActive))..add(DiagnosticsProperty('isMicUplinkActive', _this.isMicUplinkActive))..add(DiagnosticsProperty('isPhotoTimerRunning', _this.isPhotoTimerRunning))..add(DiagnosticsProperty('isTranscriptionEnabled', _this.isTranscriptionEnabled))..add(DiagnosticsProperty('audioBytesSent', _this.audioBytesSent))..add(DiagnosticsProperty('imageBytesSent', _this.imageBytesSent))..add(DiagnosticsProperty('streamStartTime', _this.streamStartTime))..add(DiagnosticsProperty('lastError', _this.lastError))..add(DiagnosticsProperty('photosEnabled', _this.photosEnabled))..add(DiagnosticsProperty('device', _this.device))..add(DiagnosticsProperty('isInitialStartup', _this.isInitialStartup))..add(DiagnosticsProperty('manuallyDisconnected', _this.manuallyDisconnected))..add(DiagnosticsProperty('consecutiveFailures', _this.consecutiveFailures))..add(DiagnosticsProperty('lastFailureTime', _this.lastFailureTime))..add(DiagnosticsProperty('voiceSessionMode', _this.voiceSessionMode));
}

@override
bool operator ==(Object other) {
  final _this = this as LiveKitState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LiveKitState&&(identical(other.roomStatus, _this.roomStatus) || other.roomStatus == _this.roomStatus)&&(identical(other.sessionPhase, _this.sessionPhase) || other.sessionPhase == _this.sessionPhase)&&(identical(other.connectionDetails, _this.connectionDetails) || other.connectionDetails == _this.connectionDetails)&&(identical(other.agent, _this.agent) || other.agent == _this.agent)&&(identical(other.isCaptureSessionActive, _this.isCaptureSessionActive) || other.isCaptureSessionActive == _this.isCaptureSessionActive)&&(identical(other.isMicUplinkActive, _this.isMicUplinkActive) || other.isMicUplinkActive == _this.isMicUplinkActive)&&(identical(other.isPhotoTimerRunning, _this.isPhotoTimerRunning) || other.isPhotoTimerRunning == _this.isPhotoTimerRunning)&&(identical(other.isTranscriptionEnabled, _this.isTranscriptionEnabled) || other.isTranscriptionEnabled == _this.isTranscriptionEnabled)&&(identical(other.audioBytesSent, _this.audioBytesSent) || other.audioBytesSent == _this.audioBytesSent)&&(identical(other.imageBytesSent, _this.imageBytesSent) || other.imageBytesSent == _this.imageBytesSent)&&(identical(other.streamStartTime, _this.streamStartTime) || other.streamStartTime == _this.streamStartTime)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError)&&(identical(other.photosEnabled, _this.photosEnabled) || other.photosEnabled == _this.photosEnabled)&&(identical(other.device, _this.device) || other.device == _this.device)&&(identical(other.isInitialStartup, _this.isInitialStartup) || other.isInitialStartup == _this.isInitialStartup)&&(identical(other.manuallyDisconnected, _this.manuallyDisconnected) || other.manuallyDisconnected == _this.manuallyDisconnected)&&(identical(other.consecutiveFailures, _this.consecutiveFailures) || other.consecutiveFailures == _this.consecutiveFailures)&&(identical(other.lastFailureTime, _this.lastFailureTime) || other.lastFailureTime == _this.lastFailureTime)&&(identical(other.voiceSessionMode, _this.voiceSessionMode) || other.voiceSessionMode == _this.voiceSessionMode));
}


@override
int get hashCode {
  final _this = this as LiveKitState;
  return Object.hashAll([runtimeType,_this.roomStatus,_this.sessionPhase,_this.connectionDetails,_this.agent,_this.isCaptureSessionActive,_this.isMicUplinkActive,_this.isPhotoTimerRunning,_this.isTranscriptionEnabled,_this.audioBytesSent,_this.imageBytesSent,_this.streamStartTime,_this.lastError,_this.photosEnabled,_this.device,_this.isInitialStartup,_this.manuallyDisconnected,_this.consecutiveFailures,_this.lastFailureTime,_this.voiceSessionMode]);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
  final _this = this as LiveKitState;
  return 'LiveKitState(roomStatus: ${_this.roomStatus}, sessionPhase: ${_this.sessionPhase}, connectionDetails: ${_this.connectionDetails}, agent: ${_this.agent}, isCaptureSessionActive: ${_this.isCaptureSessionActive}, isMicUplinkActive: ${_this.isMicUplinkActive}, isPhotoTimerRunning: ${_this.isPhotoTimerRunning}, isTranscriptionEnabled: ${_this.isTranscriptionEnabled}, audioBytesSent: ${_this.audioBytesSent}, imageBytesSent: ${_this.imageBytesSent}, streamStartTime: ${_this.streamStartTime}, lastError: ${_this.lastError}, photosEnabled: ${_this.photosEnabled}, device: ${_this.device}, isInitialStartup: ${_this.isInitialStartup}, manuallyDisconnected: ${_this.manuallyDisconnected}, consecutiveFailures: ${_this.consecutiveFailures}, lastFailureTime: ${_this.lastFailureTime}, voiceSessionMode: ${_this.voiceSessionMode})';
}


}

/// @nodoc
abstract mixin class $LiveKitStateCopyWith<$Res>  {
  factory $LiveKitStateCopyWith(LiveKitState value, $Res Function(LiveKitState) _then) = _$LiveKitStateCopyWithImpl;
@useResult
$Res call({
 RoomConnectionStatus roomStatus, SessionPhase sessionPhase, ConnectionDetails? connectionDetails, AgentParticipant? agent, bool isCaptureSessionActive, bool isMicUplinkActive, bool isPhotoTimerRunning, bool isTranscriptionEnabled, int audioBytesSent, int imageBytesSent, DateTime? streamStartTime, String? lastError, bool photosEnabled, BrilliantDevice? device, bool isInitialStartup, bool manuallyDisconnected, int consecutiveFailures, DateTime? lastFailureTime, VoiceSessionMode voiceSessionMode
});


$AgentParticipantCopyWith<$Res>? get agent;

}
/// @nodoc
class _$LiveKitStateCopyWithImpl<$Res>
    implements $LiveKitStateCopyWith<$Res> {
  _$LiveKitStateCopyWithImpl(this._self, this._then);

  final LiveKitState _self;
  final $Res Function(LiveKitState) _then;

/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? roomStatus = null,Object? sessionPhase = null,Object? connectionDetails = freezed,Object? agent = freezed,Object? isCaptureSessionActive = null,Object? isMicUplinkActive = null,Object? isPhotoTimerRunning = null,Object? isTranscriptionEnabled = null,Object? audioBytesSent = null,Object? imageBytesSent = null,Object? streamStartTime = freezed,Object? lastError = freezed,Object? photosEnabled = null,Object? device = freezed,Object? isInitialStartup = null,Object? manuallyDisconnected = null,Object? consecutiveFailures = null,Object? lastFailureTime = freezed,Object? voiceSessionMode = null,}) {
  return _then(LiveKitState(
roomStatus: null == roomStatus ? _self.roomStatus : roomStatus // ignore: cast_nullable_to_non_nullable
as RoomConnectionStatus,sessionPhase: null == sessionPhase ? _self.sessionPhase : sessionPhase // ignore: cast_nullable_to_non_nullable
as SessionPhase,connectionDetails: freezed == connectionDetails ? _self.connectionDetails : connectionDetails // ignore: cast_nullable_to_non_nullable
as ConnectionDetails?,agent: freezed == agent ? _self.agent : agent // ignore: cast_nullable_to_non_nullable
as AgentParticipant?,isCaptureSessionActive: null == isCaptureSessionActive ? _self.isCaptureSessionActive : isCaptureSessionActive // ignore: cast_nullable_to_non_nullable
as bool,isMicUplinkActive: null == isMicUplinkActive ? _self.isMicUplinkActive : isMicUplinkActive // ignore: cast_nullable_to_non_nullable
as bool,isPhotoTimerRunning: null == isPhotoTimerRunning ? _self.isPhotoTimerRunning : isPhotoTimerRunning // ignore: cast_nullable_to_non_nullable
as bool,isTranscriptionEnabled: null == isTranscriptionEnabled ? _self.isTranscriptionEnabled : isTranscriptionEnabled // ignore: cast_nullable_to_non_nullable
as bool,audioBytesSent: null == audioBytesSent ? _self.audioBytesSent : audioBytesSent // ignore: cast_nullable_to_non_nullable
as int,imageBytesSent: null == imageBytesSent ? _self.imageBytesSent : imageBytesSent // ignore: cast_nullable_to_non_nullable
as int,streamStartTime: freezed == streamStartTime ? _self.streamStartTime : streamStartTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,photosEnabled: null == photosEnabled ? _self.photosEnabled : photosEnabled // ignore: cast_nullable_to_non_nullable
as bool,device: freezed == device ? _self.device : device // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,isInitialStartup: null == isInitialStartup ? _self.isInitialStartup : isInitialStartup // ignore: cast_nullable_to_non_nullable
as bool,manuallyDisconnected: null == manuallyDisconnected ? _self.manuallyDisconnected : manuallyDisconnected // ignore: cast_nullable_to_non_nullable
as bool,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,lastFailureTime: freezed == lastFailureTime ? _self.lastFailureTime : lastFailureTime // ignore: cast_nullable_to_non_nullable
as DateTime?,voiceSessionMode: null == voiceSessionMode ? _self.voiceSessionMode : voiceSessionMode // ignore: cast_nullable_to_non_nullable
as VoiceSessionMode,
  ));
}
/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AgentParticipantCopyWith<$Res>? get agent {
    if (_self.agent == null) {
    return null;
  }

  return $AgentParticipantCopyWith<$Res>(_self.agent!, (value) {
    return _then(_self.copyWith(agent: value));
  });
}
}


/// Adds pattern-matching-related methods to [LiveKitState].
extension LiveKitStatePatterns on LiveKitState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LiveKitState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LiveKitState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LiveKitState value)  $default,){
final _that = this;
switch (_that) {
case _LiveKitState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LiveKitState value)?  $default,){
final _that = this;
switch (_that) {
case _LiveKitState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( RoomConnectionStatus roomStatus,  SessionPhase sessionPhase,  ConnectionDetails? connectionDetails,  AgentParticipant? agent,  bool isCaptureSessionActive,  bool isMicUplinkActive,  bool isPhotoTimerRunning,  bool isTranscriptionEnabled,  int audioBytesSent,  int imageBytesSent,  DateTime? streamStartTime,  String? lastError,  bool photosEnabled,  BrilliantDevice? device,  bool isInitialStartup,  bool manuallyDisconnected,  int consecutiveFailures,  DateTime? lastFailureTime,  VoiceSessionMode voiceSessionMode)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LiveKitState() when $default != null:
return $default(_that.roomStatus,_that.sessionPhase,_that.connectionDetails,_that.agent,_that.isCaptureSessionActive,_that.isMicUplinkActive,_that.isPhotoTimerRunning,_that.isTranscriptionEnabled,_that.audioBytesSent,_that.imageBytesSent,_that.streamStartTime,_that.lastError,_that.photosEnabled,_that.device,_that.isInitialStartup,_that.manuallyDisconnected,_that.consecutiveFailures,_that.lastFailureTime,_that.voiceSessionMode);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( RoomConnectionStatus roomStatus,  SessionPhase sessionPhase,  ConnectionDetails? connectionDetails,  AgentParticipant? agent,  bool isCaptureSessionActive,  bool isMicUplinkActive,  bool isPhotoTimerRunning,  bool isTranscriptionEnabled,  int audioBytesSent,  int imageBytesSent,  DateTime? streamStartTime,  String? lastError,  bool photosEnabled,  BrilliantDevice? device,  bool isInitialStartup,  bool manuallyDisconnected,  int consecutiveFailures,  DateTime? lastFailureTime,  VoiceSessionMode voiceSessionMode)  $default,) {final _that = this;
switch (_that) {
case _LiveKitState():
return $default(_that.roomStatus,_that.sessionPhase,_that.connectionDetails,_that.agent,_that.isCaptureSessionActive,_that.isMicUplinkActive,_that.isPhotoTimerRunning,_that.isTranscriptionEnabled,_that.audioBytesSent,_that.imageBytesSent,_that.streamStartTime,_that.lastError,_that.photosEnabled,_that.device,_that.isInitialStartup,_that.manuallyDisconnected,_that.consecutiveFailures,_that.lastFailureTime,_that.voiceSessionMode);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( RoomConnectionStatus roomStatus,  SessionPhase sessionPhase,  ConnectionDetails? connectionDetails,  AgentParticipant? agent,  bool isCaptureSessionActive,  bool isMicUplinkActive,  bool isPhotoTimerRunning,  bool isTranscriptionEnabled,  int audioBytesSent,  int imageBytesSent,  DateTime? streamStartTime,  String? lastError,  bool photosEnabled,  BrilliantDevice? device,  bool isInitialStartup,  bool manuallyDisconnected,  int consecutiveFailures,  DateTime? lastFailureTime,  VoiceSessionMode voiceSessionMode)?  $default,) {final _that = this;
switch (_that) {
case _LiveKitState() when $default != null:
return $default(_that.roomStatus,_that.sessionPhase,_that.connectionDetails,_that.agent,_that.isCaptureSessionActive,_that.isMicUplinkActive,_that.isPhotoTimerRunning,_that.isTranscriptionEnabled,_that.audioBytesSent,_that.imageBytesSent,_that.streamStartTime,_that.lastError,_that.photosEnabled,_that.device,_that.isInitialStartup,_that.manuallyDisconnected,_that.consecutiveFailures,_that.lastFailureTime,_that.voiceSessionMode);case _:
  return null;

}
}

}

/// @nodoc


class _LiveKitState with DiagnosticableTreeMixin implements LiveKitState {
  const _LiveKitState({this.roomStatus = RoomConnectionStatus.disconnected, this.sessionPhase = SessionPhase.disconnected, this.connectionDetails, this.agent, this.isCaptureSessionActive = false, this.isMicUplinkActive = false, this.isPhotoTimerRunning = false, this.isTranscriptionEnabled = false, this.audioBytesSent = 0, this.imageBytesSent = 0, this.streamStartTime, this.lastError, this.photosEnabled = true, this.device, this.isInitialStartup = false, this.manuallyDisconnected = false, this.consecutiveFailures = 0, this.lastFailureTime, this.voiceSessionMode = VoiceSessionMode.hybridListening});
  

@override@JsonKey() final  RoomConnectionStatus roomStatus;
@override@JsonKey() final  SessionPhase sessionPhase;
@override final  ConnectionDetails? connectionDetails;
@override final  AgentParticipant? agent;
@override@JsonKey() final  bool isCaptureSessionActive;
@override@JsonKey() final  bool isMicUplinkActive;
@override@JsonKey() final  bool isPhotoTimerRunning;
@override@JsonKey() final  bool isTranscriptionEnabled;
@override@JsonKey() final  int audioBytesSent;
@override@JsonKey() final  int imageBytesSent;
@override final  DateTime? streamStartTime;
@override final  String? lastError;
@override@JsonKey() final  bool photosEnabled;
@override final  BrilliantDevice? device;
@override@JsonKey() final  bool isInitialStartup;
@override@JsonKey() final  bool manuallyDisconnected;
@override@JsonKey() final  int consecutiveFailures;
@override final  DateTime? lastFailureTime;
/// Resolved once at session join / device bind — single source of truth
/// for pipeline routing (see [VoiceSessionMode.resolve]).
@override@JsonKey() final  VoiceSessionMode voiceSessionMode;

/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LiveKitStateCopyWith<_LiveKitState> get copyWith => __$LiveKitStateCopyWithImpl<_LiveKitState>(this, _$identity);


@override
void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    properties
    ..add(DiagnosticsProperty('type', 'LiveKitState'))
    ..add(DiagnosticsProperty('roomStatus', roomStatus))..add(DiagnosticsProperty('sessionPhase', sessionPhase))..add(DiagnosticsProperty('connectionDetails', connectionDetails))..add(DiagnosticsProperty('agent', agent))..add(DiagnosticsProperty('isCaptureSessionActive', isCaptureSessionActive))..add(DiagnosticsProperty('isMicUplinkActive', isMicUplinkActive))..add(DiagnosticsProperty('isPhotoTimerRunning', isPhotoTimerRunning))..add(DiagnosticsProperty('isTranscriptionEnabled', isTranscriptionEnabled))..add(DiagnosticsProperty('audioBytesSent', audioBytesSent))..add(DiagnosticsProperty('imageBytesSent', imageBytesSent))..add(DiagnosticsProperty('streamStartTime', streamStartTime))..add(DiagnosticsProperty('lastError', lastError))..add(DiagnosticsProperty('photosEnabled', photosEnabled))..add(DiagnosticsProperty('device', device))..add(DiagnosticsProperty('isInitialStartup', isInitialStartup))..add(DiagnosticsProperty('manuallyDisconnected', manuallyDisconnected))..add(DiagnosticsProperty('consecutiveFailures', consecutiveFailures))..add(DiagnosticsProperty('lastFailureTime', lastFailureTime))..add(DiagnosticsProperty('voiceSessionMode', voiceSessionMode));
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LiveKitState&&(identical(other.roomStatus, roomStatus) || other.roomStatus == roomStatus)&&(identical(other.sessionPhase, sessionPhase) || other.sessionPhase == sessionPhase)&&(identical(other.connectionDetails, connectionDetails) || other.connectionDetails == connectionDetails)&&(identical(other.agent, agent) || other.agent == agent)&&(identical(other.isCaptureSessionActive, isCaptureSessionActive) || other.isCaptureSessionActive == isCaptureSessionActive)&&(identical(other.isMicUplinkActive, isMicUplinkActive) || other.isMicUplinkActive == isMicUplinkActive)&&(identical(other.isPhotoTimerRunning, isPhotoTimerRunning) || other.isPhotoTimerRunning == isPhotoTimerRunning)&&(identical(other.isTranscriptionEnabled, isTranscriptionEnabled) || other.isTranscriptionEnabled == isTranscriptionEnabled)&&(identical(other.audioBytesSent, audioBytesSent) || other.audioBytesSent == audioBytesSent)&&(identical(other.imageBytesSent, imageBytesSent) || other.imageBytesSent == imageBytesSent)&&(identical(other.streamStartTime, streamStartTime) || other.streamStartTime == streamStartTime)&&(identical(other.lastError, lastError) || other.lastError == lastError)&&(identical(other.photosEnabled, photosEnabled) || other.photosEnabled == photosEnabled)&&(identical(other.device, device) || other.device == device)&&(identical(other.isInitialStartup, isInitialStartup) || other.isInitialStartup == isInitialStartup)&&(identical(other.manuallyDisconnected, manuallyDisconnected) || other.manuallyDisconnected == manuallyDisconnected)&&(identical(other.consecutiveFailures, consecutiveFailures) || other.consecutiveFailures == consecutiveFailures)&&(identical(other.lastFailureTime, lastFailureTime) || other.lastFailureTime == lastFailureTime)&&(identical(other.voiceSessionMode, voiceSessionMode) || other.voiceSessionMode == voiceSessionMode));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,roomStatus,sessionPhase,connectionDetails,agent,isCaptureSessionActive,isMicUplinkActive,isPhotoTimerRunning,isTranscriptionEnabled,audioBytesSent,imageBytesSent,streamStartTime,lastError,photosEnabled,device,isInitialStartup,manuallyDisconnected,consecutiveFailures,lastFailureTime,voiceSessionMode]);
}

@override
String toString({ DiagnosticLevel minLevel = DiagnosticLevel.info }) {
    return 'LiveKitState(roomStatus: $roomStatus, sessionPhase: $sessionPhase, connectionDetails: $connectionDetails, agent: $agent, isCaptureSessionActive: $isCaptureSessionActive, isMicUplinkActive: $isMicUplinkActive, isPhotoTimerRunning: $isPhotoTimerRunning, isTranscriptionEnabled: $isTranscriptionEnabled, audioBytesSent: $audioBytesSent, imageBytesSent: $imageBytesSent, streamStartTime: $streamStartTime, lastError: $lastError, photosEnabled: $photosEnabled, device: $device, isInitialStartup: $isInitialStartup, manuallyDisconnected: $manuallyDisconnected, consecutiveFailures: $consecutiveFailures, lastFailureTime: $lastFailureTime, voiceSessionMode: $voiceSessionMode)';
}


}

/// @nodoc
abstract mixin class _$LiveKitStateCopyWith<$Res> implements $LiveKitStateCopyWith<$Res> {
  factory _$LiveKitStateCopyWith(_LiveKitState value, $Res Function(_LiveKitState) _then) = __$LiveKitStateCopyWithImpl;
@override @useResult
$Res call({
 RoomConnectionStatus roomStatus, SessionPhase sessionPhase, ConnectionDetails? connectionDetails, AgentParticipant? agent, bool isCaptureSessionActive, bool isMicUplinkActive, bool isPhotoTimerRunning, bool isTranscriptionEnabled, int audioBytesSent, int imageBytesSent, DateTime? streamStartTime, String? lastError, bool photosEnabled, BrilliantDevice? device, bool isInitialStartup, bool manuallyDisconnected, int consecutiveFailures, DateTime? lastFailureTime, VoiceSessionMode voiceSessionMode
});


@override $AgentParticipantCopyWith<$Res>? get agent;

}
/// @nodoc
class __$LiveKitStateCopyWithImpl<$Res>
    implements _$LiveKitStateCopyWith<$Res> {
  __$LiveKitStateCopyWithImpl(this._self, this._then);

  final _LiveKitState _self;
  final $Res Function(_LiveKitState) _then;

/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? roomStatus = null,Object? sessionPhase = null,Object? connectionDetails = freezed,Object? agent = freezed,Object? isCaptureSessionActive = null,Object? isMicUplinkActive = null,Object? isPhotoTimerRunning = null,Object? isTranscriptionEnabled = null,Object? audioBytesSent = null,Object? imageBytesSent = null,Object? streamStartTime = freezed,Object? lastError = freezed,Object? photosEnabled = null,Object? device = freezed,Object? isInitialStartup = null,Object? manuallyDisconnected = null,Object? consecutiveFailures = null,Object? lastFailureTime = freezed,Object? voiceSessionMode = null,}) {
  return _then(_LiveKitState(
roomStatus: null == roomStatus ? _self.roomStatus : roomStatus // ignore: cast_nullable_to_non_nullable
as RoomConnectionStatus,sessionPhase: null == sessionPhase ? _self.sessionPhase : sessionPhase // ignore: cast_nullable_to_non_nullable
as SessionPhase,connectionDetails: freezed == connectionDetails ? _self.connectionDetails : connectionDetails // ignore: cast_nullable_to_non_nullable
as ConnectionDetails?,agent: freezed == agent ? _self.agent : agent // ignore: cast_nullable_to_non_nullable
as AgentParticipant?,isCaptureSessionActive: null == isCaptureSessionActive ? _self.isCaptureSessionActive : isCaptureSessionActive // ignore: cast_nullable_to_non_nullable
as bool,isMicUplinkActive: null == isMicUplinkActive ? _self.isMicUplinkActive : isMicUplinkActive // ignore: cast_nullable_to_non_nullable
as bool,isPhotoTimerRunning: null == isPhotoTimerRunning ? _self.isPhotoTimerRunning : isPhotoTimerRunning // ignore: cast_nullable_to_non_nullable
as bool,isTranscriptionEnabled: null == isTranscriptionEnabled ? _self.isTranscriptionEnabled : isTranscriptionEnabled // ignore: cast_nullable_to_non_nullable
as bool,audioBytesSent: null == audioBytesSent ? _self.audioBytesSent : audioBytesSent // ignore: cast_nullable_to_non_nullable
as int,imageBytesSent: null == imageBytesSent ? _self.imageBytesSent : imageBytesSent // ignore: cast_nullable_to_non_nullable
as int,streamStartTime: freezed == streamStartTime ? _self.streamStartTime : streamStartTime // ignore: cast_nullable_to_non_nullable
as DateTime?,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,photosEnabled: null == photosEnabled ? _self.photosEnabled : photosEnabled // ignore: cast_nullable_to_non_nullable
as bool,device: freezed == device ? _self.device : device // ignore: cast_nullable_to_non_nullable
as BrilliantDevice?,isInitialStartup: null == isInitialStartup ? _self.isInitialStartup : isInitialStartup // ignore: cast_nullable_to_non_nullable
as bool,manuallyDisconnected: null == manuallyDisconnected ? _self.manuallyDisconnected : manuallyDisconnected // ignore: cast_nullable_to_non_nullable
as bool,consecutiveFailures: null == consecutiveFailures ? _self.consecutiveFailures : consecutiveFailures // ignore: cast_nullable_to_non_nullable
as int,lastFailureTime: freezed == lastFailureTime ? _self.lastFailureTime : lastFailureTime // ignore: cast_nullable_to_non_nullable
as DateTime?,voiceSessionMode: null == voiceSessionMode ? _self.voiceSessionMode : voiceSessionMode // ignore: cast_nullable_to_non_nullable
as VoiceSessionMode,
  ));
}

/// Create a copy of LiveKitState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AgentParticipantCopyWith<$Res>? get agent {
    if (_self.agent == null) {
    return null;
  }

  return $AgentParticipantCopyWith<$Res>(_self.agent!, (value) {
    return _then(_self.copyWith(agent: value));
  });
}
}

// dart format on
