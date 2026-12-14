// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'chat_overlay_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ChatOverlayData {

 ChatOverlayState get state; List<ChatMessage> get messages; int get unreadCount; bool get isTyping; String? get currentSession; bool get hasNewMessages;/// Message id used for the collapsed "index" bubble.
 String? get indexMessageId;/// Message id used as the anchor when expanding.
 String? get expandAnchorMessageId;/// Whether Genesis questionnaire overlay is currently showing.
 bool get showingQuestionnaire;/// Current backend genesis state (drives UI decisions).
 GenesisV3State get v3State;/// The current question step being shown to the user (1–10).
/// 0 means not yet started.
 int get v3CurrentStep;/// WHITE bubble — scenario/question prompt from server.
 String? get v3Scenario;/// BLUE bubble — narrator reaction to user's previous answer.
/// Null until the first answer is submitted.
 String? get v3SystemResponse;/// Embryo stage shown (driven by v3CurrentStep after each answer).
/// Stage 0–9 matching questions 1–10 (advances when answer is confirmed).
 int get displayedEmbryoStage;/// Whether the cinematic narrative typing animation is in progress.
 bool get isNarrativeTyping;/// Standalone cinematic message (XP-pending, hatch moment, errors).
 String? get cinematicText;/// Whether we're waiting on a genesis check before showing normal UI.
 bool get pendingGenesisCheck;/// The player's last submitted answer — shown briefly as a blue bubble
/// before the next question sequence begins. Cleared at the start of the
/// next [submitV3Answer] call.
 String? get lastPlayerAnswer;/// VAS: Halo mic is actively doing form-fill STT for a Genesis answer.
/// Drives home chat bar "Listening…" + locks manual send until complete.
 bool get genesisVasFormFillActive;/// True when the scenario bubble finished (typing + TTS on VAS) and the user
/// may answer via voice or the manual field. Hides home input until then.
 bool get genesisAnswerInputReady;/// Set when POST …/genesis/v3/interact fails; cleared on retry / reset.
/// UI shows a SnackBar once (see [UniversalInteractionOverlay]).
 String? get genesisSubmitError;/// After [genesis_hatch_completed]: stage 9 → avatar blast, then name prompt.
 bool get genesisHatchRevealPending;/// Step-10 meet copy from hatch FCM (shown after reveal).
 String? get genesisHatchMeetPrompt;
/// Create a copy of ChatOverlayData
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ChatOverlayDataCopyWith<ChatOverlayData> get copyWith => _$ChatOverlayDataCopyWithImpl<ChatOverlayData>(this as ChatOverlayData, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ChatOverlayData;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ChatOverlayData&&(identical(other.state, _this.state) || other.state == _this.state)&&const DeepCollectionEquality().equals(other.messages, _this.messages)&&(identical(other.unreadCount, _this.unreadCount) || other.unreadCount == _this.unreadCount)&&(identical(other.isTyping, _this.isTyping) || other.isTyping == _this.isTyping)&&(identical(other.currentSession, _this.currentSession) || other.currentSession == _this.currentSession)&&(identical(other.hasNewMessages, _this.hasNewMessages) || other.hasNewMessages == _this.hasNewMessages)&&(identical(other.indexMessageId, _this.indexMessageId) || other.indexMessageId == _this.indexMessageId)&&(identical(other.expandAnchorMessageId, _this.expandAnchorMessageId) || other.expandAnchorMessageId == _this.expandAnchorMessageId)&&(identical(other.showingQuestionnaire, _this.showingQuestionnaire) || other.showingQuestionnaire == _this.showingQuestionnaire)&&(identical(other.v3State, _this.v3State) || other.v3State == _this.v3State)&&(identical(other.v3CurrentStep, _this.v3CurrentStep) || other.v3CurrentStep == _this.v3CurrentStep)&&(identical(other.v3Scenario, _this.v3Scenario) || other.v3Scenario == _this.v3Scenario)&&(identical(other.v3SystemResponse, _this.v3SystemResponse) || other.v3SystemResponse == _this.v3SystemResponse)&&(identical(other.displayedEmbryoStage, _this.displayedEmbryoStage) || other.displayedEmbryoStage == _this.displayedEmbryoStage)&&(identical(other.isNarrativeTyping, _this.isNarrativeTyping) || other.isNarrativeTyping == _this.isNarrativeTyping)&&(identical(other.cinematicText, _this.cinematicText) || other.cinematicText == _this.cinematicText)&&(identical(other.pendingGenesisCheck, _this.pendingGenesisCheck) || other.pendingGenesisCheck == _this.pendingGenesisCheck)&&(identical(other.lastPlayerAnswer, _this.lastPlayerAnswer) || other.lastPlayerAnswer == _this.lastPlayerAnswer)&&(identical(other.genesisVasFormFillActive, _this.genesisVasFormFillActive) || other.genesisVasFormFillActive == _this.genesisVasFormFillActive)&&(identical(other.genesisAnswerInputReady, _this.genesisAnswerInputReady) || other.genesisAnswerInputReady == _this.genesisAnswerInputReady)&&(identical(other.genesisSubmitError, _this.genesisSubmitError) || other.genesisSubmitError == _this.genesisSubmitError)&&(identical(other.genesisHatchRevealPending, _this.genesisHatchRevealPending) || other.genesisHatchRevealPending == _this.genesisHatchRevealPending)&&(identical(other.genesisHatchMeetPrompt, _this.genesisHatchMeetPrompt) || other.genesisHatchMeetPrompt == _this.genesisHatchMeetPrompt));
}


@override
int get hashCode {
  final _this = this as ChatOverlayData;
  return Object.hashAll([runtimeType,_this.state,const DeepCollectionEquality().hash(_this.messages),_this.unreadCount,_this.isTyping,_this.currentSession,_this.hasNewMessages,_this.indexMessageId,_this.expandAnchorMessageId,_this.showingQuestionnaire,_this.v3State,_this.v3CurrentStep,_this.v3Scenario,_this.v3SystemResponse,_this.displayedEmbryoStage,_this.isNarrativeTyping,_this.cinematicText,_this.pendingGenesisCheck,_this.lastPlayerAnswer,_this.genesisVasFormFillActive,_this.genesisAnswerInputReady,_this.genesisSubmitError,_this.genesisHatchRevealPending,_this.genesisHatchMeetPrompt]);
}

@override
String toString() {
  final _this = this as ChatOverlayData;
  return 'ChatOverlayData(state: ${_this.state}, messages: ${_this.messages}, unreadCount: ${_this.unreadCount}, isTyping: ${_this.isTyping}, currentSession: ${_this.currentSession}, hasNewMessages: ${_this.hasNewMessages}, indexMessageId: ${_this.indexMessageId}, expandAnchorMessageId: ${_this.expandAnchorMessageId}, showingQuestionnaire: ${_this.showingQuestionnaire}, v3State: ${_this.v3State}, v3CurrentStep: ${_this.v3CurrentStep}, v3Scenario: ${_this.v3Scenario}, v3SystemResponse: ${_this.v3SystemResponse}, displayedEmbryoStage: ${_this.displayedEmbryoStage}, isNarrativeTyping: ${_this.isNarrativeTyping}, cinematicText: ${_this.cinematicText}, pendingGenesisCheck: ${_this.pendingGenesisCheck}, lastPlayerAnswer: ${_this.lastPlayerAnswer}, genesisVasFormFillActive: ${_this.genesisVasFormFillActive}, genesisAnswerInputReady: ${_this.genesisAnswerInputReady}, genesisSubmitError: ${_this.genesisSubmitError}, genesisHatchRevealPending: ${_this.genesisHatchRevealPending}, genesisHatchMeetPrompt: ${_this.genesisHatchMeetPrompt})';
}


}

/// @nodoc
abstract mixin class $ChatOverlayDataCopyWith<$Res>  {
  factory $ChatOverlayDataCopyWith(ChatOverlayData value, $Res Function(ChatOverlayData) _then) = _$ChatOverlayDataCopyWithImpl;
@useResult
$Res call({
 ChatOverlayState state, List<ChatMessage> messages, int unreadCount, bool isTyping, String? currentSession, bool hasNewMessages, String? indexMessageId, String? expandAnchorMessageId, bool showingQuestionnaire, GenesisV3State v3State, int v3CurrentStep, String? v3Scenario, String? v3SystemResponse, int displayedEmbryoStage, bool isNarrativeTyping, String? cinematicText, bool pendingGenesisCheck, String? lastPlayerAnswer, bool genesisVasFormFillActive, bool genesisAnswerInputReady, String? genesisSubmitError, bool genesisHatchRevealPending, String? genesisHatchMeetPrompt
});




}
/// @nodoc
class _$ChatOverlayDataCopyWithImpl<$Res>
    implements $ChatOverlayDataCopyWith<$Res> {
  _$ChatOverlayDataCopyWithImpl(this._self, this._then);

  final ChatOverlayData _self;
  final $Res Function(ChatOverlayData) _then;

/// Create a copy of ChatOverlayData
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? state = null,Object? messages = null,Object? unreadCount = null,Object? isTyping = null,Object? currentSession = freezed,Object? hasNewMessages = null,Object? indexMessageId = freezed,Object? expandAnchorMessageId = freezed,Object? showingQuestionnaire = null,Object? v3State = null,Object? v3CurrentStep = null,Object? v3Scenario = freezed,Object? v3SystemResponse = freezed,Object? displayedEmbryoStage = null,Object? isNarrativeTyping = null,Object? cinematicText = freezed,Object? pendingGenesisCheck = null,Object? lastPlayerAnswer = freezed,Object? genesisVasFormFillActive = null,Object? genesisAnswerInputReady = null,Object? genesisSubmitError = freezed,Object? genesisHatchRevealPending = null,Object? genesisHatchMeetPrompt = freezed,}) {
  return _then(ChatOverlayData(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as ChatOverlayState,messages: null == messages ? _self.messages : messages // ignore: cast_nullable_to_non_nullable
as List<ChatMessage>,unreadCount: null == unreadCount ? _self.unreadCount : unreadCount // ignore: cast_nullable_to_non_nullable
as int,isTyping: null == isTyping ? _self.isTyping : isTyping // ignore: cast_nullable_to_non_nullable
as bool,currentSession: freezed == currentSession ? _self.currentSession : currentSession // ignore: cast_nullable_to_non_nullable
as String?,hasNewMessages: null == hasNewMessages ? _self.hasNewMessages : hasNewMessages // ignore: cast_nullable_to_non_nullable
as bool,indexMessageId: freezed == indexMessageId ? _self.indexMessageId : indexMessageId // ignore: cast_nullable_to_non_nullable
as String?,expandAnchorMessageId: freezed == expandAnchorMessageId ? _self.expandAnchorMessageId : expandAnchorMessageId // ignore: cast_nullable_to_non_nullable
as String?,showingQuestionnaire: null == showingQuestionnaire ? _self.showingQuestionnaire : showingQuestionnaire // ignore: cast_nullable_to_non_nullable
as bool,v3State: null == v3State ? _self.v3State : v3State // ignore: cast_nullable_to_non_nullable
as GenesisV3State,v3CurrentStep: null == v3CurrentStep ? _self.v3CurrentStep : v3CurrentStep // ignore: cast_nullable_to_non_nullable
as int,v3Scenario: freezed == v3Scenario ? _self.v3Scenario : v3Scenario // ignore: cast_nullable_to_non_nullable
as String?,v3SystemResponse: freezed == v3SystemResponse ? _self.v3SystemResponse : v3SystemResponse // ignore: cast_nullable_to_non_nullable
as String?,displayedEmbryoStage: null == displayedEmbryoStage ? _self.displayedEmbryoStage : displayedEmbryoStage // ignore: cast_nullable_to_non_nullable
as int,isNarrativeTyping: null == isNarrativeTyping ? _self.isNarrativeTyping : isNarrativeTyping // ignore: cast_nullable_to_non_nullable
as bool,cinematicText: freezed == cinematicText ? _self.cinematicText : cinematicText // ignore: cast_nullable_to_non_nullable
as String?,pendingGenesisCheck: null == pendingGenesisCheck ? _self.pendingGenesisCheck : pendingGenesisCheck // ignore: cast_nullable_to_non_nullable
as bool,lastPlayerAnswer: freezed == lastPlayerAnswer ? _self.lastPlayerAnswer : lastPlayerAnswer // ignore: cast_nullable_to_non_nullable
as String?,genesisVasFormFillActive: null == genesisVasFormFillActive ? _self.genesisVasFormFillActive : genesisVasFormFillActive // ignore: cast_nullable_to_non_nullable
as bool,genesisAnswerInputReady: null == genesisAnswerInputReady ? _self.genesisAnswerInputReady : genesisAnswerInputReady // ignore: cast_nullable_to_non_nullable
as bool,genesisSubmitError: freezed == genesisSubmitError ? _self.genesisSubmitError : genesisSubmitError // ignore: cast_nullable_to_non_nullable
as String?,genesisHatchRevealPending: null == genesisHatchRevealPending ? _self.genesisHatchRevealPending : genesisHatchRevealPending // ignore: cast_nullable_to_non_nullable
as bool,genesisHatchMeetPrompt: freezed == genesisHatchMeetPrompt ? _self.genesisHatchMeetPrompt : genesisHatchMeetPrompt // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ChatOverlayData].
extension ChatOverlayDataPatterns on ChatOverlayData {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ChatOverlayData value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ChatOverlayData() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ChatOverlayData value)  $default,){
final _that = this;
switch (_that) {
case _ChatOverlayData():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ChatOverlayData value)?  $default,){
final _that = this;
switch (_that) {
case _ChatOverlayData() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ChatOverlayState state,  List<ChatMessage> messages,  int unreadCount,  bool isTyping,  String? currentSession,  bool hasNewMessages,  String? indexMessageId,  String? expandAnchorMessageId,  bool showingQuestionnaire,  GenesisV3State v3State,  int v3CurrentStep,  String? v3Scenario,  String? v3SystemResponse,  int displayedEmbryoStage,  bool isNarrativeTyping,  String? cinematicText,  bool pendingGenesisCheck,  String? lastPlayerAnswer,  bool genesisVasFormFillActive,  bool genesisAnswerInputReady,  String? genesisSubmitError,  bool genesisHatchRevealPending,  String? genesisHatchMeetPrompt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ChatOverlayData() when $default != null:
return $default(_that.state,_that.messages,_that.unreadCount,_that.isTyping,_that.currentSession,_that.hasNewMessages,_that.indexMessageId,_that.expandAnchorMessageId,_that.showingQuestionnaire,_that.v3State,_that.v3CurrentStep,_that.v3Scenario,_that.v3SystemResponse,_that.displayedEmbryoStage,_that.isNarrativeTyping,_that.cinematicText,_that.pendingGenesisCheck,_that.lastPlayerAnswer,_that.genesisVasFormFillActive,_that.genesisAnswerInputReady,_that.genesisSubmitError,_that.genesisHatchRevealPending,_that.genesisHatchMeetPrompt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ChatOverlayState state,  List<ChatMessage> messages,  int unreadCount,  bool isTyping,  String? currentSession,  bool hasNewMessages,  String? indexMessageId,  String? expandAnchorMessageId,  bool showingQuestionnaire,  GenesisV3State v3State,  int v3CurrentStep,  String? v3Scenario,  String? v3SystemResponse,  int displayedEmbryoStage,  bool isNarrativeTyping,  String? cinematicText,  bool pendingGenesisCheck,  String? lastPlayerAnswer,  bool genesisVasFormFillActive,  bool genesisAnswerInputReady,  String? genesisSubmitError,  bool genesisHatchRevealPending,  String? genesisHatchMeetPrompt)  $default,) {final _that = this;
switch (_that) {
case _ChatOverlayData():
return $default(_that.state,_that.messages,_that.unreadCount,_that.isTyping,_that.currentSession,_that.hasNewMessages,_that.indexMessageId,_that.expandAnchorMessageId,_that.showingQuestionnaire,_that.v3State,_that.v3CurrentStep,_that.v3Scenario,_that.v3SystemResponse,_that.displayedEmbryoStage,_that.isNarrativeTyping,_that.cinematicText,_that.pendingGenesisCheck,_that.lastPlayerAnswer,_that.genesisVasFormFillActive,_that.genesisAnswerInputReady,_that.genesisSubmitError,_that.genesisHatchRevealPending,_that.genesisHatchMeetPrompt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ChatOverlayState state,  List<ChatMessage> messages,  int unreadCount,  bool isTyping,  String? currentSession,  bool hasNewMessages,  String? indexMessageId,  String? expandAnchorMessageId,  bool showingQuestionnaire,  GenesisV3State v3State,  int v3CurrentStep,  String? v3Scenario,  String? v3SystemResponse,  int displayedEmbryoStage,  bool isNarrativeTyping,  String? cinematicText,  bool pendingGenesisCheck,  String? lastPlayerAnswer,  bool genesisVasFormFillActive,  bool genesisAnswerInputReady,  String? genesisSubmitError,  bool genesisHatchRevealPending,  String? genesisHatchMeetPrompt)?  $default,) {final _that = this;
switch (_that) {
case _ChatOverlayData() when $default != null:
return $default(_that.state,_that.messages,_that.unreadCount,_that.isTyping,_that.currentSession,_that.hasNewMessages,_that.indexMessageId,_that.expandAnchorMessageId,_that.showingQuestionnaire,_that.v3State,_that.v3CurrentStep,_that.v3Scenario,_that.v3SystemResponse,_that.displayedEmbryoStage,_that.isNarrativeTyping,_that.cinematicText,_that.pendingGenesisCheck,_that.lastPlayerAnswer,_that.genesisVasFormFillActive,_that.genesisAnswerInputReady,_that.genesisSubmitError,_that.genesisHatchRevealPending,_that.genesisHatchMeetPrompt);case _:
  return null;

}
}

}

/// @nodoc


class _ChatOverlayData implements ChatOverlayData {
  const _ChatOverlayData({this.state = ChatOverlayState.hidden,  List<ChatMessage> messages = const [], this.unreadCount = 0, this.isTyping = false, this.currentSession = null, this.hasNewMessages = false, this.indexMessageId = null, this.expandAnchorMessageId = null, this.showingQuestionnaire = false, this.v3State = GenesisV3State.notStarted, this.v3CurrentStep = 0, this.v3Scenario = null, this.v3SystemResponse = null, this.displayedEmbryoStage = 0, this.isNarrativeTyping = false, this.cinematicText = null, this.pendingGenesisCheck = false, this.lastPlayerAnswer = null, this.genesisVasFormFillActive = false, this.genesisAnswerInputReady = false, this.genesisSubmitError = null, this.genesisHatchRevealPending = false, this.genesisHatchMeetPrompt = null}): _messages = messages;
  

@override@JsonKey() final  ChatOverlayState state;
 final  List<ChatMessage> _messages;
@override@JsonKey() List<ChatMessage> get messages {
  if (_messages is EqualUnmodifiableListView) return _messages;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_messages);
}

@override@JsonKey() final  int unreadCount;
@override@JsonKey() final  bool isTyping;
@override@JsonKey() final  String? currentSession;
@override@JsonKey() final  bool hasNewMessages;
/// Message id used for the collapsed "index" bubble.
@override@JsonKey() final  String? indexMessageId;
/// Message id used as the anchor when expanding.
@override@JsonKey() final  String? expandAnchorMessageId;
/// Whether Genesis questionnaire overlay is currently showing.
@override@JsonKey() final  bool showingQuestionnaire;
/// Current backend genesis state (drives UI decisions).
@override@JsonKey() final  GenesisV3State v3State;
/// The current question step being shown to the user (1–10).
/// 0 means not yet started.
@override@JsonKey() final  int v3CurrentStep;
/// WHITE bubble — scenario/question prompt from server.
@override@JsonKey() final  String? v3Scenario;
/// BLUE bubble — narrator reaction to user's previous answer.
/// Null until the first answer is submitted.
@override@JsonKey() final  String? v3SystemResponse;
/// Embryo stage shown (driven by v3CurrentStep after each answer).
/// Stage 0–9 matching questions 1–10 (advances when answer is confirmed).
@override@JsonKey() final  int displayedEmbryoStage;
/// Whether the cinematic narrative typing animation is in progress.
@override@JsonKey() final  bool isNarrativeTyping;
/// Standalone cinematic message (XP-pending, hatch moment, errors).
@override@JsonKey() final  String? cinematicText;
/// Whether we're waiting on a genesis check before showing normal UI.
@override@JsonKey() final  bool pendingGenesisCheck;
/// The player's last submitted answer — shown briefly as a blue bubble
/// before the next question sequence begins. Cleared at the start of the
/// next [submitV3Answer] call.
@override@JsonKey() final  String? lastPlayerAnswer;
/// VAS: Halo mic is actively doing form-fill STT for a Genesis answer.
/// Drives home chat bar "Listening…" + locks manual send until complete.
@override@JsonKey() final  bool genesisVasFormFillActive;
/// True when the scenario bubble finished (typing + TTS on VAS) and the user
/// may answer via voice or the manual field. Hides home input until then.
@override@JsonKey() final  bool genesisAnswerInputReady;
/// Set when POST …/genesis/v3/interact fails; cleared on retry / reset.
/// UI shows a SnackBar once (see [UniversalInteractionOverlay]).
@override@JsonKey() final  String? genesisSubmitError;
/// After [genesis_hatch_completed]: stage 9 → avatar blast, then name prompt.
@override@JsonKey() final  bool genesisHatchRevealPending;
/// Step-10 meet copy from hatch FCM (shown after reveal).
@override@JsonKey() final  String? genesisHatchMeetPrompt;

/// Create a copy of ChatOverlayData
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ChatOverlayDataCopyWith<_ChatOverlayData> get copyWith => __$ChatOverlayDataCopyWithImpl<_ChatOverlayData>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ChatOverlayData&&(identical(other.state, state) || other.state == state)&&const DeepCollectionEquality().equals(other.messages, _messages)&&(identical(other.unreadCount, unreadCount) || other.unreadCount == unreadCount)&&(identical(other.isTyping, isTyping) || other.isTyping == isTyping)&&(identical(other.currentSession, currentSession) || other.currentSession == currentSession)&&(identical(other.hasNewMessages, hasNewMessages) || other.hasNewMessages == hasNewMessages)&&(identical(other.indexMessageId, indexMessageId) || other.indexMessageId == indexMessageId)&&(identical(other.expandAnchorMessageId, expandAnchorMessageId) || other.expandAnchorMessageId == expandAnchorMessageId)&&(identical(other.showingQuestionnaire, showingQuestionnaire) || other.showingQuestionnaire == showingQuestionnaire)&&(identical(other.v3State, v3State) || other.v3State == v3State)&&(identical(other.v3CurrentStep, v3CurrentStep) || other.v3CurrentStep == v3CurrentStep)&&(identical(other.v3Scenario, v3Scenario) || other.v3Scenario == v3Scenario)&&(identical(other.v3SystemResponse, v3SystemResponse) || other.v3SystemResponse == v3SystemResponse)&&(identical(other.displayedEmbryoStage, displayedEmbryoStage) || other.displayedEmbryoStage == displayedEmbryoStage)&&(identical(other.isNarrativeTyping, isNarrativeTyping) || other.isNarrativeTyping == isNarrativeTyping)&&(identical(other.cinematicText, cinematicText) || other.cinematicText == cinematicText)&&(identical(other.pendingGenesisCheck, pendingGenesisCheck) || other.pendingGenesisCheck == pendingGenesisCheck)&&(identical(other.lastPlayerAnswer, lastPlayerAnswer) || other.lastPlayerAnswer == lastPlayerAnswer)&&(identical(other.genesisVasFormFillActive, genesisVasFormFillActive) || other.genesisVasFormFillActive == genesisVasFormFillActive)&&(identical(other.genesisAnswerInputReady, genesisAnswerInputReady) || other.genesisAnswerInputReady == genesisAnswerInputReady)&&(identical(other.genesisSubmitError, genesisSubmitError) || other.genesisSubmitError == genesisSubmitError)&&(identical(other.genesisHatchRevealPending, genesisHatchRevealPending) || other.genesisHatchRevealPending == genesisHatchRevealPending)&&(identical(other.genesisHatchMeetPrompt, genesisHatchMeetPrompt) || other.genesisHatchMeetPrompt == genesisHatchMeetPrompt));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,state,const DeepCollectionEquality().hash(_messages),unreadCount,isTyping,currentSession,hasNewMessages,indexMessageId,expandAnchorMessageId,showingQuestionnaire,v3State,v3CurrentStep,v3Scenario,v3SystemResponse,displayedEmbryoStage,isNarrativeTyping,cinematicText,pendingGenesisCheck,lastPlayerAnswer,genesisVasFormFillActive,genesisAnswerInputReady,genesisSubmitError,genesisHatchRevealPending,genesisHatchMeetPrompt]);
}

@override
String toString() {
    return 'ChatOverlayData(state: $state, messages: $messages, unreadCount: $unreadCount, isTyping: $isTyping, currentSession: $currentSession, hasNewMessages: $hasNewMessages, indexMessageId: $indexMessageId, expandAnchorMessageId: $expandAnchorMessageId, showingQuestionnaire: $showingQuestionnaire, v3State: $v3State, v3CurrentStep: $v3CurrentStep, v3Scenario: $v3Scenario, v3SystemResponse: $v3SystemResponse, displayedEmbryoStage: $displayedEmbryoStage, isNarrativeTyping: $isNarrativeTyping, cinematicText: $cinematicText, pendingGenesisCheck: $pendingGenesisCheck, lastPlayerAnswer: $lastPlayerAnswer, genesisVasFormFillActive: $genesisVasFormFillActive, genesisAnswerInputReady: $genesisAnswerInputReady, genesisSubmitError: $genesisSubmitError, genesisHatchRevealPending: $genesisHatchRevealPending, genesisHatchMeetPrompt: $genesisHatchMeetPrompt)';
}


}

/// @nodoc
abstract mixin class _$ChatOverlayDataCopyWith<$Res> implements $ChatOverlayDataCopyWith<$Res> {
  factory _$ChatOverlayDataCopyWith(_ChatOverlayData value, $Res Function(_ChatOverlayData) _then) = __$ChatOverlayDataCopyWithImpl;
@override @useResult
$Res call({
 ChatOverlayState state, List<ChatMessage> messages, int unreadCount, bool isTyping, String? currentSession, bool hasNewMessages, String? indexMessageId, String? expandAnchorMessageId, bool showingQuestionnaire, GenesisV3State v3State, int v3CurrentStep, String? v3Scenario, String? v3SystemResponse, int displayedEmbryoStage, bool isNarrativeTyping, String? cinematicText, bool pendingGenesisCheck, String? lastPlayerAnswer, bool genesisVasFormFillActive, bool genesisAnswerInputReady, String? genesisSubmitError, bool genesisHatchRevealPending, String? genesisHatchMeetPrompt
});




}
/// @nodoc
class __$ChatOverlayDataCopyWithImpl<$Res>
    implements _$ChatOverlayDataCopyWith<$Res> {
  __$ChatOverlayDataCopyWithImpl(this._self, this._then);

  final _ChatOverlayData _self;
  final $Res Function(_ChatOverlayData) _then;

/// Create a copy of ChatOverlayData
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? state = null,Object? messages = null,Object? unreadCount = null,Object? isTyping = null,Object? currentSession = freezed,Object? hasNewMessages = null,Object? indexMessageId = freezed,Object? expandAnchorMessageId = freezed,Object? showingQuestionnaire = null,Object? v3State = null,Object? v3CurrentStep = null,Object? v3Scenario = freezed,Object? v3SystemResponse = freezed,Object? displayedEmbryoStage = null,Object? isNarrativeTyping = null,Object? cinematicText = freezed,Object? pendingGenesisCheck = null,Object? lastPlayerAnswer = freezed,Object? genesisVasFormFillActive = null,Object? genesisAnswerInputReady = null,Object? genesisSubmitError = freezed,Object? genesisHatchRevealPending = null,Object? genesisHatchMeetPrompt = freezed,}) {
  return _then(_ChatOverlayData(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as ChatOverlayState,messages: null == messages ? _self._messages : messages // ignore: cast_nullable_to_non_nullable
as List<ChatMessage>,unreadCount: null == unreadCount ? _self.unreadCount : unreadCount // ignore: cast_nullable_to_non_nullable
as int,isTyping: null == isTyping ? _self.isTyping : isTyping // ignore: cast_nullable_to_non_nullable
as bool,currentSession: freezed == currentSession ? _self.currentSession : currentSession // ignore: cast_nullable_to_non_nullable
as String?,hasNewMessages: null == hasNewMessages ? _self.hasNewMessages : hasNewMessages // ignore: cast_nullable_to_non_nullable
as bool,indexMessageId: freezed == indexMessageId ? _self.indexMessageId : indexMessageId // ignore: cast_nullable_to_non_nullable
as String?,expandAnchorMessageId: freezed == expandAnchorMessageId ? _self.expandAnchorMessageId : expandAnchorMessageId // ignore: cast_nullable_to_non_nullable
as String?,showingQuestionnaire: null == showingQuestionnaire ? _self.showingQuestionnaire : showingQuestionnaire // ignore: cast_nullable_to_non_nullable
as bool,v3State: null == v3State ? _self.v3State : v3State // ignore: cast_nullable_to_non_nullable
as GenesisV3State,v3CurrentStep: null == v3CurrentStep ? _self.v3CurrentStep : v3CurrentStep // ignore: cast_nullable_to_non_nullable
as int,v3Scenario: freezed == v3Scenario ? _self.v3Scenario : v3Scenario // ignore: cast_nullable_to_non_nullable
as String?,v3SystemResponse: freezed == v3SystemResponse ? _self.v3SystemResponse : v3SystemResponse // ignore: cast_nullable_to_non_nullable
as String?,displayedEmbryoStage: null == displayedEmbryoStage ? _self.displayedEmbryoStage : displayedEmbryoStage // ignore: cast_nullable_to_non_nullable
as int,isNarrativeTyping: null == isNarrativeTyping ? _self.isNarrativeTyping : isNarrativeTyping // ignore: cast_nullable_to_non_nullable
as bool,cinematicText: freezed == cinematicText ? _self.cinematicText : cinematicText // ignore: cast_nullable_to_non_nullable
as String?,pendingGenesisCheck: null == pendingGenesisCheck ? _self.pendingGenesisCheck : pendingGenesisCheck // ignore: cast_nullable_to_non_nullable
as bool,lastPlayerAnswer: freezed == lastPlayerAnswer ? _self.lastPlayerAnswer : lastPlayerAnswer // ignore: cast_nullable_to_non_nullable
as String?,genesisVasFormFillActive: null == genesisVasFormFillActive ? _self.genesisVasFormFillActive : genesisVasFormFillActive // ignore: cast_nullable_to_non_nullable
as bool,genesisAnswerInputReady: null == genesisAnswerInputReady ? _self.genesisAnswerInputReady : genesisAnswerInputReady // ignore: cast_nullable_to_non_nullable
as bool,genesisSubmitError: freezed == genesisSubmitError ? _self.genesisSubmitError : genesisSubmitError // ignore: cast_nullable_to_non_nullable
as String?,genesisHatchRevealPending: null == genesisHatchRevealPending ? _self.genesisHatchRevealPending : genesisHatchRevealPending // ignore: cast_nullable_to_non_nullable
as bool,genesisHatchMeetPrompt: freezed == genesisHatchMeetPrompt ? _self.genesisHatchMeetPrompt : genesisHatchMeetPrompt // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
