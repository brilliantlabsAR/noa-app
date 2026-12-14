// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_profile_detail.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$UserProfileDetail {

 String get userId; String get username; String get email; String get phone; String get name; String get avatarName;/// Avatar URLs + id/version (`avatarImages` on API).
 AvatarImages? get avatarImages; String get genesisState;/// Current genesis questionnaire step (`genesisOnboardingStep` on API).
 int? get genesisOnboardingStep; bool get isGenesisCompleted; bool get isActive; double? get latitude; double? get longitude; ProfileLocation? get location; String get userOnboardingStep; bool get isUserOnboarded; String get plan; String? get planExpiry; int get level; String get quote;/// Character bio from `GET /api/users/me/` (`character_bio`).
/// Stable one-line character summary from the narrative pipeline.
 String get characterBio;/// Open avatar-evolution gate (`evolution`), null when nothing pending.
 ProfileEvolution? get evolution;/// Soft Growth score from top-level `/users/me/` (`growth`).
 double? get growth;/// Points remaining until next level (`growthPointsToNextLevel`).
 double? get growthPointsToNextLevel;/// Points earned inside the current level (`pointsIntoCurrentLevel`).
 double? get pointsIntoCurrentLevel;/// Soft leaderboard rank from top-level `/users/me/` (`rank`).
 int? get rank; String? get genesisScenario; String? get genesisSystemResponse; int? get genesisNextOnboardingStep; String get languageCode; String get selectedLanguage; String get voice; String get selectedVoice; String get tunePrompt; int get tuneTemperature; int get tuneLength; bool get textToSpeech; bool get promptless; bool get customServer; String? get apiEndpoint; String? get apiHeader; String? get apiToken; bool get notificationsEnabled;/// From `/users/me/` (`emailVerified`). False for demo + Apple private-relay.
 bool get emailVerified;/// Friend visibility for live location (`locationEnabled` on API).
/// Defaults on. Does not stop location uploads — backend hides you from
/// friends when off.
 bool get locationEnabled;/// Game features on / off (`gameMode` on API). Only evolution checks it
/// server-side today.
 bool get gameMode; String get audioOutputRoute; bool get photoCapture; String? get timezone; String? get createdAt;
/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserProfileDetailCopyWith<UserProfileDetail> get copyWith => _$UserProfileDetailCopyWithImpl<UserProfileDetail>(this as UserProfileDetail, _$identity);

  /// Serializes this UserProfileDetail to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UserProfileDetail;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserProfileDetail&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.username, _this.username) || other.username == _this.username)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.phone, _this.phone) || other.phone == _this.phone)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.avatarName, _this.avatarName) || other.avatarName == _this.avatarName)&&(identical(other.avatarImages, _this.avatarImages) || other.avatarImages == _this.avatarImages)&&(identical(other.genesisState, _this.genesisState) || other.genesisState == _this.genesisState)&&(identical(other.genesisOnboardingStep, _this.genesisOnboardingStep) || other.genesisOnboardingStep == _this.genesisOnboardingStep)&&(identical(other.isGenesisCompleted, _this.isGenesisCompleted) || other.isGenesisCompleted == _this.isGenesisCompleted)&&(identical(other.isActive, _this.isActive) || other.isActive == _this.isActive)&&(identical(other.latitude, _this.latitude) || other.latitude == _this.latitude)&&(identical(other.longitude, _this.longitude) || other.longitude == _this.longitude)&&(identical(other.location, _this.location) || other.location == _this.location)&&(identical(other.userOnboardingStep, _this.userOnboardingStep) || other.userOnboardingStep == _this.userOnboardingStep)&&(identical(other.isUserOnboarded, _this.isUserOnboarded) || other.isUserOnboarded == _this.isUserOnboarded)&&(identical(other.plan, _this.plan) || other.plan == _this.plan)&&(identical(other.planExpiry, _this.planExpiry) || other.planExpiry == _this.planExpiry)&&(identical(other.level, _this.level) || other.level == _this.level)&&(identical(other.quote, _this.quote) || other.quote == _this.quote)&&(identical(other.characterBio, _this.characterBio) || other.characterBio == _this.characterBio)&&(identical(other.evolution, _this.evolution) || other.evolution == _this.evolution)&&(identical(other.growth, _this.growth) || other.growth == _this.growth)&&(identical(other.growthPointsToNextLevel, _this.growthPointsToNextLevel) || other.growthPointsToNextLevel == _this.growthPointsToNextLevel)&&(identical(other.pointsIntoCurrentLevel, _this.pointsIntoCurrentLevel) || other.pointsIntoCurrentLevel == _this.pointsIntoCurrentLevel)&&(identical(other.rank, _this.rank) || other.rank == _this.rank)&&(identical(other.genesisScenario, _this.genesisScenario) || other.genesisScenario == _this.genesisScenario)&&(identical(other.genesisSystemResponse, _this.genesisSystemResponse) || other.genesisSystemResponse == _this.genesisSystemResponse)&&(identical(other.genesisNextOnboardingStep, _this.genesisNextOnboardingStep) || other.genesisNextOnboardingStep == _this.genesisNextOnboardingStep)&&(identical(other.languageCode, _this.languageCode) || other.languageCode == _this.languageCode)&&(identical(other.selectedLanguage, _this.selectedLanguage) || other.selectedLanguage == _this.selectedLanguage)&&(identical(other.voice, _this.voice) || other.voice == _this.voice)&&(identical(other.selectedVoice, _this.selectedVoice) || other.selectedVoice == _this.selectedVoice)&&(identical(other.tunePrompt, _this.tunePrompt) || other.tunePrompt == _this.tunePrompt)&&(identical(other.tuneTemperature, _this.tuneTemperature) || other.tuneTemperature == _this.tuneTemperature)&&(identical(other.tuneLength, _this.tuneLength) || other.tuneLength == _this.tuneLength)&&(identical(other.textToSpeech, _this.textToSpeech) || other.textToSpeech == _this.textToSpeech)&&(identical(other.promptless, _this.promptless) || other.promptless == _this.promptless)&&(identical(other.customServer, _this.customServer) || other.customServer == _this.customServer)&&(identical(other.apiEndpoint, _this.apiEndpoint) || other.apiEndpoint == _this.apiEndpoint)&&(identical(other.apiHeader, _this.apiHeader) || other.apiHeader == _this.apiHeader)&&(identical(other.apiToken, _this.apiToken) || other.apiToken == _this.apiToken)&&(identical(other.notificationsEnabled, _this.notificationsEnabled) || other.notificationsEnabled == _this.notificationsEnabled)&&(identical(other.emailVerified, _this.emailVerified) || other.emailVerified == _this.emailVerified)&&(identical(other.locationEnabled, _this.locationEnabled) || other.locationEnabled == _this.locationEnabled)&&(identical(other.gameMode, _this.gameMode) || other.gameMode == _this.gameMode)&&(identical(other.audioOutputRoute, _this.audioOutputRoute) || other.audioOutputRoute == _this.audioOutputRoute)&&(identical(other.photoCapture, _this.photoCapture) || other.photoCapture == _this.photoCapture)&&(identical(other.timezone, _this.timezone) || other.timezone == _this.timezone)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UserProfileDetail;
  return Object.hashAll([runtimeType,_this.userId,_this.username,_this.email,_this.phone,_this.name,_this.avatarName,_this.avatarImages,_this.genesisState,_this.genesisOnboardingStep,_this.isGenesisCompleted,_this.isActive,_this.latitude,_this.longitude,_this.location,_this.userOnboardingStep,_this.isUserOnboarded,_this.plan,_this.planExpiry,_this.level,_this.quote,_this.characterBio,_this.evolution,_this.growth,_this.growthPointsToNextLevel,_this.pointsIntoCurrentLevel,_this.rank,_this.genesisScenario,_this.genesisSystemResponse,_this.genesisNextOnboardingStep,_this.languageCode,_this.selectedLanguage,_this.voice,_this.selectedVoice,_this.tunePrompt,_this.tuneTemperature,_this.tuneLength,_this.textToSpeech,_this.promptless,_this.customServer,_this.apiEndpoint,_this.apiHeader,_this.apiToken,_this.notificationsEnabled,_this.emailVerified,_this.locationEnabled,_this.gameMode,_this.audioOutputRoute,_this.photoCapture,_this.timezone,_this.createdAt]);
}

@override
String toString() {
  final _this = this as UserProfileDetail;
  return 'UserProfileDetail(userId: ${_this.userId}, username: ${_this.username}, email: ${_this.email}, phone: ${_this.phone}, name: ${_this.name}, avatarName: ${_this.avatarName}, avatarImages: ${_this.avatarImages}, genesisState: ${_this.genesisState}, genesisOnboardingStep: ${_this.genesisOnboardingStep}, isGenesisCompleted: ${_this.isGenesisCompleted}, isActive: ${_this.isActive}, latitude: ${_this.latitude}, longitude: ${_this.longitude}, location: ${_this.location}, userOnboardingStep: ${_this.userOnboardingStep}, isUserOnboarded: ${_this.isUserOnboarded}, plan: ${_this.plan}, planExpiry: ${_this.planExpiry}, level: ${_this.level}, quote: ${_this.quote}, characterBio: ${_this.characterBio}, evolution: ${_this.evolution}, growth: ${_this.growth}, growthPointsToNextLevel: ${_this.growthPointsToNextLevel}, pointsIntoCurrentLevel: ${_this.pointsIntoCurrentLevel}, rank: ${_this.rank}, genesisScenario: ${_this.genesisScenario}, genesisSystemResponse: ${_this.genesisSystemResponse}, genesisNextOnboardingStep: ${_this.genesisNextOnboardingStep}, languageCode: ${_this.languageCode}, selectedLanguage: ${_this.selectedLanguage}, voice: ${_this.voice}, selectedVoice: ${_this.selectedVoice}, tunePrompt: ${_this.tunePrompt}, tuneTemperature: ${_this.tuneTemperature}, tuneLength: ${_this.tuneLength}, textToSpeech: ${_this.textToSpeech}, promptless: ${_this.promptless}, customServer: ${_this.customServer}, apiEndpoint: ${_this.apiEndpoint}, apiHeader: ${_this.apiHeader}, apiToken: ${_this.apiToken}, notificationsEnabled: ${_this.notificationsEnabled}, emailVerified: ${_this.emailVerified}, locationEnabled: ${_this.locationEnabled}, gameMode: ${_this.gameMode}, audioOutputRoute: ${_this.audioOutputRoute}, photoCapture: ${_this.photoCapture}, timezone: ${_this.timezone}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $UserProfileDetailCopyWith<$Res>  {
  factory $UserProfileDetailCopyWith(UserProfileDetail value, $Res Function(UserProfileDetail) _then) = _$UserProfileDetailCopyWithImpl;
@useResult
$Res call({
 String userId, String username, String email, String phone, String name, String avatarName, AvatarImages? avatarImages, String genesisState, int? genesisOnboardingStep, bool isGenesisCompleted, bool isActive, double? latitude, double? longitude, ProfileLocation? location, String userOnboardingStep, bool isUserOnboarded, String plan, String? planExpiry, int level, String quote, String characterBio, ProfileEvolution? evolution, double? growth, double? growthPointsToNextLevel, double? pointsIntoCurrentLevel, int? rank, String? genesisScenario, String? genesisSystemResponse, int? genesisNextOnboardingStep, String languageCode, String selectedLanguage, String voice, String selectedVoice, String tunePrompt, int tuneTemperature, int tuneLength, bool textToSpeech, bool promptless, bool customServer, String? apiEndpoint, String? apiHeader, String? apiToken, bool notificationsEnabled, bool emailVerified, bool locationEnabled, bool gameMode, String audioOutputRoute, bool photoCapture, String? timezone, String? createdAt
});


$AvatarImagesCopyWith<$Res>? get avatarImages;$ProfileLocationCopyWith<$Res>? get location;$ProfileEvolutionCopyWith<$Res>? get evolution;

}
/// @nodoc
class _$UserProfileDetailCopyWithImpl<$Res>
    implements $UserProfileDetailCopyWith<$Res> {
  _$UserProfileDetailCopyWithImpl(this._self, this._then);

  final UserProfileDetail _self;
  final $Res Function(UserProfileDetail) _then;

/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? userId = null,Object? username = null,Object? email = null,Object? phone = null,Object? name = null,Object? avatarName = null,Object? avatarImages = freezed,Object? genesisState = null,Object? genesisOnboardingStep = freezed,Object? isGenesisCompleted = null,Object? isActive = null,Object? latitude = freezed,Object? longitude = freezed,Object? location = freezed,Object? userOnboardingStep = null,Object? isUserOnboarded = null,Object? plan = null,Object? planExpiry = freezed,Object? level = null,Object? quote = null,Object? characterBio = null,Object? evolution = freezed,Object? growth = freezed,Object? growthPointsToNextLevel = freezed,Object? pointsIntoCurrentLevel = freezed,Object? rank = freezed,Object? genesisScenario = freezed,Object? genesisSystemResponse = freezed,Object? genesisNextOnboardingStep = freezed,Object? languageCode = null,Object? selectedLanguage = null,Object? voice = null,Object? selectedVoice = null,Object? tunePrompt = null,Object? tuneTemperature = null,Object? tuneLength = null,Object? textToSpeech = null,Object? promptless = null,Object? customServer = null,Object? apiEndpoint = freezed,Object? apiHeader = freezed,Object? apiToken = freezed,Object? notificationsEnabled = null,Object? emailVerified = null,Object? locationEnabled = null,Object? gameMode = null,Object? audioOutputRoute = null,Object? photoCapture = null,Object? timezone = freezed,Object? createdAt = freezed,}) {
  return _then(UserProfileDetail(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,username: null == username ? _self.username : username // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,avatarName: null == avatarName ? _self.avatarName : avatarName // ignore: cast_nullable_to_non_nullable
as String,avatarImages: freezed == avatarImages ? _self.avatarImages : avatarImages // ignore: cast_nullable_to_non_nullable
as AvatarImages?,genesisState: null == genesisState ? _self.genesisState : genesisState // ignore: cast_nullable_to_non_nullable
as String,genesisOnboardingStep: freezed == genesisOnboardingStep ? _self.genesisOnboardingStep : genesisOnboardingStep // ignore: cast_nullable_to_non_nullable
as int?,isGenesisCompleted: null == isGenesisCompleted ? _self.isGenesisCompleted : isGenesisCompleted // ignore: cast_nullable_to_non_nullable
as bool,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,latitude: freezed == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double?,longitude: freezed == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double?,location: freezed == location ? _self.location : location // ignore: cast_nullable_to_non_nullable
as ProfileLocation?,userOnboardingStep: null == userOnboardingStep ? _self.userOnboardingStep : userOnboardingStep // ignore: cast_nullable_to_non_nullable
as String,isUserOnboarded: null == isUserOnboarded ? _self.isUserOnboarded : isUserOnboarded // ignore: cast_nullable_to_non_nullable
as bool,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,planExpiry: freezed == planExpiry ? _self.planExpiry : planExpiry // ignore: cast_nullable_to_non_nullable
as String?,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,quote: null == quote ? _self.quote : quote // ignore: cast_nullable_to_non_nullable
as String,characterBio: null == characterBio ? _self.characterBio : characterBio // ignore: cast_nullable_to_non_nullable
as String,evolution: freezed == evolution ? _self.evolution : evolution // ignore: cast_nullable_to_non_nullable
as ProfileEvolution?,growth: freezed == growth ? _self.growth : growth // ignore: cast_nullable_to_non_nullable
as double?,growthPointsToNextLevel: freezed == growthPointsToNextLevel ? _self.growthPointsToNextLevel : growthPointsToNextLevel // ignore: cast_nullable_to_non_nullable
as double?,pointsIntoCurrentLevel: freezed == pointsIntoCurrentLevel ? _self.pointsIntoCurrentLevel : pointsIntoCurrentLevel // ignore: cast_nullable_to_non_nullable
as double?,rank: freezed == rank ? _self.rank : rank // ignore: cast_nullable_to_non_nullable
as int?,genesisScenario: freezed == genesisScenario ? _self.genesisScenario : genesisScenario // ignore: cast_nullable_to_non_nullable
as String?,genesisSystemResponse: freezed == genesisSystemResponse ? _self.genesisSystemResponse : genesisSystemResponse // ignore: cast_nullable_to_non_nullable
as String?,genesisNextOnboardingStep: freezed == genesisNextOnboardingStep ? _self.genesisNextOnboardingStep : genesisNextOnboardingStep // ignore: cast_nullable_to_non_nullable
as int?,languageCode: null == languageCode ? _self.languageCode : languageCode // ignore: cast_nullable_to_non_nullable
as String,selectedLanguage: null == selectedLanguage ? _self.selectedLanguage : selectedLanguage // ignore: cast_nullable_to_non_nullable
as String,voice: null == voice ? _self.voice : voice // ignore: cast_nullable_to_non_nullable
as String,selectedVoice: null == selectedVoice ? _self.selectedVoice : selectedVoice // ignore: cast_nullable_to_non_nullable
as String,tunePrompt: null == tunePrompt ? _self.tunePrompt : tunePrompt // ignore: cast_nullable_to_non_nullable
as String,tuneTemperature: null == tuneTemperature ? _self.tuneTemperature : tuneTemperature // ignore: cast_nullable_to_non_nullable
as int,tuneLength: null == tuneLength ? _self.tuneLength : tuneLength // ignore: cast_nullable_to_non_nullable
as int,textToSpeech: null == textToSpeech ? _self.textToSpeech : textToSpeech // ignore: cast_nullable_to_non_nullable
as bool,promptless: null == promptless ? _self.promptless : promptless // ignore: cast_nullable_to_non_nullable
as bool,customServer: null == customServer ? _self.customServer : customServer // ignore: cast_nullable_to_non_nullable
as bool,apiEndpoint: freezed == apiEndpoint ? _self.apiEndpoint : apiEndpoint // ignore: cast_nullable_to_non_nullable
as String?,apiHeader: freezed == apiHeader ? _self.apiHeader : apiHeader // ignore: cast_nullable_to_non_nullable
as String?,apiToken: freezed == apiToken ? _self.apiToken : apiToken // ignore: cast_nullable_to_non_nullable
as String?,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,locationEnabled: null == locationEnabled ? _self.locationEnabled : locationEnabled // ignore: cast_nullable_to_non_nullable
as bool,gameMode: null == gameMode ? _self.gameMode : gameMode // ignore: cast_nullable_to_non_nullable
as bool,audioOutputRoute: null == audioOutputRoute ? _self.audioOutputRoute : audioOutputRoute // ignore: cast_nullable_to_non_nullable
as String,photoCapture: null == photoCapture ? _self.photoCapture : photoCapture // ignore: cast_nullable_to_non_nullable
as bool,timezone: freezed == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AvatarImagesCopyWith<$Res>? get avatarImages {
    if (_self.avatarImages == null) {
    return null;
  }

  return $AvatarImagesCopyWith<$Res>(_self.avatarImages!, (value) {
    return _then(_self.copyWith(avatarImages: value));
  });
}/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileLocationCopyWith<$Res>? get location {
    if (_self.location == null) {
    return null;
  }

  return $ProfileLocationCopyWith<$Res>(_self.location!, (value) {
    return _then(_self.copyWith(location: value));
  });
}/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileEvolutionCopyWith<$Res>? get evolution {
    if (_self.evolution == null) {
    return null;
  }

  return $ProfileEvolutionCopyWith<$Res>(_self.evolution!, (value) {
    return _then(_self.copyWith(evolution: value));
  });
}
}


/// Adds pattern-matching-related methods to [UserProfileDetail].
extension UserProfileDetailPatterns on UserProfileDetail {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserProfileDetail value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserProfileDetail() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserProfileDetail value)  $default,){
final _that = this;
switch (_that) {
case _UserProfileDetail():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserProfileDetail value)?  $default,){
final _that = this;
switch (_that) {
case _UserProfileDetail() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String userId,  String username,  String email,  String phone,  String name,  String avatarName,  AvatarImages? avatarImages,  String genesisState,  int? genesisOnboardingStep,  bool isGenesisCompleted,  bool isActive,  double? latitude,  double? longitude,  ProfileLocation? location,  String userOnboardingStep,  bool isUserOnboarded,  String plan,  String? planExpiry,  int level,  String quote,  String characterBio,  ProfileEvolution? evolution,  double? growth,  double? growthPointsToNextLevel,  double? pointsIntoCurrentLevel,  int? rank,  String? genesisScenario,  String? genesisSystemResponse,  int? genesisNextOnboardingStep,  String languageCode,  String selectedLanguage,  String voice,  String selectedVoice,  String tunePrompt,  int tuneTemperature,  int tuneLength,  bool textToSpeech,  bool promptless,  bool customServer,  String? apiEndpoint,  String? apiHeader,  String? apiToken,  bool notificationsEnabled,  bool emailVerified,  bool locationEnabled,  bool gameMode,  String audioOutputRoute,  bool photoCapture,  String? timezone,  String? createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserProfileDetail() when $default != null:
return $default(_that.userId,_that.username,_that.email,_that.phone,_that.name,_that.avatarName,_that.avatarImages,_that.genesisState,_that.genesisOnboardingStep,_that.isGenesisCompleted,_that.isActive,_that.latitude,_that.longitude,_that.location,_that.userOnboardingStep,_that.isUserOnboarded,_that.plan,_that.planExpiry,_that.level,_that.quote,_that.characterBio,_that.evolution,_that.growth,_that.growthPointsToNextLevel,_that.pointsIntoCurrentLevel,_that.rank,_that.genesisScenario,_that.genesisSystemResponse,_that.genesisNextOnboardingStep,_that.languageCode,_that.selectedLanguage,_that.voice,_that.selectedVoice,_that.tunePrompt,_that.tuneTemperature,_that.tuneLength,_that.textToSpeech,_that.promptless,_that.customServer,_that.apiEndpoint,_that.apiHeader,_that.apiToken,_that.notificationsEnabled,_that.emailVerified,_that.locationEnabled,_that.gameMode,_that.audioOutputRoute,_that.photoCapture,_that.timezone,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String userId,  String username,  String email,  String phone,  String name,  String avatarName,  AvatarImages? avatarImages,  String genesisState,  int? genesisOnboardingStep,  bool isGenesisCompleted,  bool isActive,  double? latitude,  double? longitude,  ProfileLocation? location,  String userOnboardingStep,  bool isUserOnboarded,  String plan,  String? planExpiry,  int level,  String quote,  String characterBio,  ProfileEvolution? evolution,  double? growth,  double? growthPointsToNextLevel,  double? pointsIntoCurrentLevel,  int? rank,  String? genesisScenario,  String? genesisSystemResponse,  int? genesisNextOnboardingStep,  String languageCode,  String selectedLanguage,  String voice,  String selectedVoice,  String tunePrompt,  int tuneTemperature,  int tuneLength,  bool textToSpeech,  bool promptless,  bool customServer,  String? apiEndpoint,  String? apiHeader,  String? apiToken,  bool notificationsEnabled,  bool emailVerified,  bool locationEnabled,  bool gameMode,  String audioOutputRoute,  bool photoCapture,  String? timezone,  String? createdAt)  $default,) {final _that = this;
switch (_that) {
case _UserProfileDetail():
return $default(_that.userId,_that.username,_that.email,_that.phone,_that.name,_that.avatarName,_that.avatarImages,_that.genesisState,_that.genesisOnboardingStep,_that.isGenesisCompleted,_that.isActive,_that.latitude,_that.longitude,_that.location,_that.userOnboardingStep,_that.isUserOnboarded,_that.plan,_that.planExpiry,_that.level,_that.quote,_that.characterBio,_that.evolution,_that.growth,_that.growthPointsToNextLevel,_that.pointsIntoCurrentLevel,_that.rank,_that.genesisScenario,_that.genesisSystemResponse,_that.genesisNextOnboardingStep,_that.languageCode,_that.selectedLanguage,_that.voice,_that.selectedVoice,_that.tunePrompt,_that.tuneTemperature,_that.tuneLength,_that.textToSpeech,_that.promptless,_that.customServer,_that.apiEndpoint,_that.apiHeader,_that.apiToken,_that.notificationsEnabled,_that.emailVerified,_that.locationEnabled,_that.gameMode,_that.audioOutputRoute,_that.photoCapture,_that.timezone,_that.createdAt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String userId,  String username,  String email,  String phone,  String name,  String avatarName,  AvatarImages? avatarImages,  String genesisState,  int? genesisOnboardingStep,  bool isGenesisCompleted,  bool isActive,  double? latitude,  double? longitude,  ProfileLocation? location,  String userOnboardingStep,  bool isUserOnboarded,  String plan,  String? planExpiry,  int level,  String quote,  String characterBio,  ProfileEvolution? evolution,  double? growth,  double? growthPointsToNextLevel,  double? pointsIntoCurrentLevel,  int? rank,  String? genesisScenario,  String? genesisSystemResponse,  int? genesisNextOnboardingStep,  String languageCode,  String selectedLanguage,  String voice,  String selectedVoice,  String tunePrompt,  int tuneTemperature,  int tuneLength,  bool textToSpeech,  bool promptless,  bool customServer,  String? apiEndpoint,  String? apiHeader,  String? apiToken,  bool notificationsEnabled,  bool emailVerified,  bool locationEnabled,  bool gameMode,  String audioOutputRoute,  bool photoCapture,  String? timezone,  String? createdAt)?  $default,) {final _that = this;
switch (_that) {
case _UserProfileDetail() when $default != null:
return $default(_that.userId,_that.username,_that.email,_that.phone,_that.name,_that.avatarName,_that.avatarImages,_that.genesisState,_that.genesisOnboardingStep,_that.isGenesisCompleted,_that.isActive,_that.latitude,_that.longitude,_that.location,_that.userOnboardingStep,_that.isUserOnboarded,_that.plan,_that.planExpiry,_that.level,_that.quote,_that.characterBio,_that.evolution,_that.growth,_that.growthPointsToNextLevel,_that.pointsIntoCurrentLevel,_that.rank,_that.genesisScenario,_that.genesisSystemResponse,_that.genesisNextOnboardingStep,_that.languageCode,_that.selectedLanguage,_that.voice,_that.selectedVoice,_that.tunePrompt,_that.tuneTemperature,_that.tuneLength,_that.textToSpeech,_that.promptless,_that.customServer,_that.apiEndpoint,_that.apiHeader,_that.apiToken,_that.notificationsEnabled,_that.emailVerified,_that.locationEnabled,_that.gameMode,_that.audioOutputRoute,_that.photoCapture,_that.timezone,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UserProfileDetail extends UserProfileDetail {
  const _UserProfileDetail({this.userId = '', this.username = '', this.email = '', this.phone = '', this.name = '', this.avatarName = '', this.avatarImages, this.genesisState = '', this.genesisOnboardingStep, this.isGenesisCompleted = false, this.isActive = true, this.latitude, this.longitude, this.location, this.userOnboardingStep = 'start', this.isUserOnboarded = false, this.plan = 'free', this.planExpiry, this.level = 0, this.quote = '', this.characterBio = '', this.evolution, this.growth, this.growthPointsToNextLevel, this.pointsIntoCurrentLevel, this.rank, this.genesisScenario, this.genesisSystemResponse, this.genesisNextOnboardingStep, this.languageCode = 'en-US', this.selectedLanguage = 'en-US', this.voice = '', this.selectedVoice = '', this.tunePrompt = '', this.tuneTemperature = 50, this.tuneLength = 2, this.textToSpeech = false, this.promptless = false, this.customServer = false, this.apiEndpoint, this.apiHeader, this.apiToken, this.notificationsEnabled = true, this.emailVerified = true, this.locationEnabled = true, this.gameMode = true, this.audioOutputRoute = 'speaker', this.photoCapture = true, this.timezone, this.createdAt}): super._();
  factory _UserProfileDetail.fromJson(Map<String, dynamic> json) => _$UserProfileDetailFromJson(json);

@override@JsonKey() final  String userId;
@override@JsonKey() final  String username;
@override@JsonKey() final  String email;
@override@JsonKey() final  String phone;
@override@JsonKey() final  String name;
@override@JsonKey() final  String avatarName;
/// Avatar URLs + id/version (`avatarImages` on API).
@override final  AvatarImages? avatarImages;
@override@JsonKey() final  String genesisState;
/// Current genesis questionnaire step (`genesisOnboardingStep` on API).
@override final  int? genesisOnboardingStep;
@override@JsonKey() final  bool isGenesisCompleted;
@override@JsonKey() final  bool isActive;
@override final  double? latitude;
@override final  double? longitude;
@override final  ProfileLocation? location;
@override@JsonKey() final  String userOnboardingStep;
@override@JsonKey() final  bool isUserOnboarded;
@override@JsonKey() final  String plan;
@override final  String? planExpiry;
@override@JsonKey() final  int level;
@override@JsonKey() final  String quote;
/// Character bio from `GET /api/users/me/` (`character_bio`).
/// Stable one-line character summary from the narrative pipeline.
@override@JsonKey() final  String characterBio;
/// Open avatar-evolution gate (`evolution`), null when nothing pending.
@override final  ProfileEvolution? evolution;
/// Soft Growth score from top-level `/users/me/` (`growth`).
@override final  double? growth;
/// Points remaining until next level (`growthPointsToNextLevel`).
@override final  double? growthPointsToNextLevel;
/// Points earned inside the current level (`pointsIntoCurrentLevel`).
@override final  double? pointsIntoCurrentLevel;
/// Soft leaderboard rank from top-level `/users/me/` (`rank`).
@override final  int? rank;
@override final  String? genesisScenario;
@override final  String? genesisSystemResponse;
@override final  int? genesisNextOnboardingStep;
@override@JsonKey() final  String languageCode;
@override@JsonKey() final  String selectedLanguage;
@override@JsonKey() final  String voice;
@override@JsonKey() final  String selectedVoice;
@override@JsonKey() final  String tunePrompt;
@override@JsonKey() final  int tuneTemperature;
@override@JsonKey() final  int tuneLength;
@override@JsonKey() final  bool textToSpeech;
@override@JsonKey() final  bool promptless;
@override@JsonKey() final  bool customServer;
@override final  String? apiEndpoint;
@override final  String? apiHeader;
@override final  String? apiToken;
@override@JsonKey() final  bool notificationsEnabled;
/// From `/users/me/` (`emailVerified`). False for demo + Apple private-relay.
@override@JsonKey() final  bool emailVerified;
/// Friend visibility for live location (`locationEnabled` on API).
/// Defaults on. Does not stop location uploads — backend hides you from
/// friends when off.
@override@JsonKey() final  bool locationEnabled;
/// Game features on / off (`gameMode` on API). Only evolution checks it
/// server-side today.
@override@JsonKey() final  bool gameMode;
@override@JsonKey() final  String audioOutputRoute;
@override@JsonKey() final  bool photoCapture;
@override final  String? timezone;
@override final  String? createdAt;

/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserProfileDetailCopyWith<_UserProfileDetail> get copyWith => __$UserProfileDetailCopyWithImpl<_UserProfileDetail>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UserProfileDetailToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserProfileDetail&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.username, username) || other.username == username)&&(identical(other.email, email) || other.email == email)&&(identical(other.phone, phone) || other.phone == phone)&&(identical(other.name, name) || other.name == name)&&(identical(other.avatarName, avatarName) || other.avatarName == avatarName)&&(identical(other.avatarImages, avatarImages) || other.avatarImages == avatarImages)&&(identical(other.genesisState, genesisState) || other.genesisState == genesisState)&&(identical(other.genesisOnboardingStep, genesisOnboardingStep) || other.genesisOnboardingStep == genesisOnboardingStep)&&(identical(other.isGenesisCompleted, isGenesisCompleted) || other.isGenesisCompleted == isGenesisCompleted)&&(identical(other.isActive, isActive) || other.isActive == isActive)&&(identical(other.latitude, latitude) || other.latitude == latitude)&&(identical(other.longitude, longitude) || other.longitude == longitude)&&(identical(other.location, location) || other.location == location)&&(identical(other.userOnboardingStep, userOnboardingStep) || other.userOnboardingStep == userOnboardingStep)&&(identical(other.isUserOnboarded, isUserOnboarded) || other.isUserOnboarded == isUserOnboarded)&&(identical(other.plan, plan) || other.plan == plan)&&(identical(other.planExpiry, planExpiry) || other.planExpiry == planExpiry)&&(identical(other.level, level) || other.level == level)&&(identical(other.quote, quote) || other.quote == quote)&&(identical(other.characterBio, characterBio) || other.characterBio == characterBio)&&(identical(other.evolution, evolution) || other.evolution == evolution)&&(identical(other.growth, growth) || other.growth == growth)&&(identical(other.growthPointsToNextLevel, growthPointsToNextLevel) || other.growthPointsToNextLevel == growthPointsToNextLevel)&&(identical(other.pointsIntoCurrentLevel, pointsIntoCurrentLevel) || other.pointsIntoCurrentLevel == pointsIntoCurrentLevel)&&(identical(other.rank, rank) || other.rank == rank)&&(identical(other.genesisScenario, genesisScenario) || other.genesisScenario == genesisScenario)&&(identical(other.genesisSystemResponse, genesisSystemResponse) || other.genesisSystemResponse == genesisSystemResponse)&&(identical(other.genesisNextOnboardingStep, genesisNextOnboardingStep) || other.genesisNextOnboardingStep == genesisNextOnboardingStep)&&(identical(other.languageCode, languageCode) || other.languageCode == languageCode)&&(identical(other.selectedLanguage, selectedLanguage) || other.selectedLanguage == selectedLanguage)&&(identical(other.voice, voice) || other.voice == voice)&&(identical(other.selectedVoice, selectedVoice) || other.selectedVoice == selectedVoice)&&(identical(other.tunePrompt, tunePrompt) || other.tunePrompt == tunePrompt)&&(identical(other.tuneTemperature, tuneTemperature) || other.tuneTemperature == tuneTemperature)&&(identical(other.tuneLength, tuneLength) || other.tuneLength == tuneLength)&&(identical(other.textToSpeech, textToSpeech) || other.textToSpeech == textToSpeech)&&(identical(other.promptless, promptless) || other.promptless == promptless)&&(identical(other.customServer, customServer) || other.customServer == customServer)&&(identical(other.apiEndpoint, apiEndpoint) || other.apiEndpoint == apiEndpoint)&&(identical(other.apiHeader, apiHeader) || other.apiHeader == apiHeader)&&(identical(other.apiToken, apiToken) || other.apiToken == apiToken)&&(identical(other.notificationsEnabled, notificationsEnabled) || other.notificationsEnabled == notificationsEnabled)&&(identical(other.emailVerified, emailVerified) || other.emailVerified == emailVerified)&&(identical(other.locationEnabled, locationEnabled) || other.locationEnabled == locationEnabled)&&(identical(other.gameMode, gameMode) || other.gameMode == gameMode)&&(identical(other.audioOutputRoute, audioOutputRoute) || other.audioOutputRoute == audioOutputRoute)&&(identical(other.photoCapture, photoCapture) || other.photoCapture == photoCapture)&&(identical(other.timezone, timezone) || other.timezone == timezone)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,userId,username,email,phone,name,avatarName,avatarImages,genesisState,genesisOnboardingStep,isGenesisCompleted,isActive,latitude,longitude,location,userOnboardingStep,isUserOnboarded,plan,planExpiry,level,quote,characterBio,evolution,growth,growthPointsToNextLevel,pointsIntoCurrentLevel,rank,genesisScenario,genesisSystemResponse,genesisNextOnboardingStep,languageCode,selectedLanguage,voice,selectedVoice,tunePrompt,tuneTemperature,tuneLength,textToSpeech,promptless,customServer,apiEndpoint,apiHeader,apiToken,notificationsEnabled,emailVerified,locationEnabled,gameMode,audioOutputRoute,photoCapture,timezone,createdAt]);
}

@override
String toString() {
    return 'UserProfileDetail(userId: $userId, username: $username, email: $email, phone: $phone, name: $name, avatarName: $avatarName, avatarImages: $avatarImages, genesisState: $genesisState, genesisOnboardingStep: $genesisOnboardingStep, isGenesisCompleted: $isGenesisCompleted, isActive: $isActive, latitude: $latitude, longitude: $longitude, location: $location, userOnboardingStep: $userOnboardingStep, isUserOnboarded: $isUserOnboarded, plan: $plan, planExpiry: $planExpiry, level: $level, quote: $quote, characterBio: $characterBio, evolution: $evolution, growth: $growth, growthPointsToNextLevel: $growthPointsToNextLevel, pointsIntoCurrentLevel: $pointsIntoCurrentLevel, rank: $rank, genesisScenario: $genesisScenario, genesisSystemResponse: $genesisSystemResponse, genesisNextOnboardingStep: $genesisNextOnboardingStep, languageCode: $languageCode, selectedLanguage: $selectedLanguage, voice: $voice, selectedVoice: $selectedVoice, tunePrompt: $tunePrompt, tuneTemperature: $tuneTemperature, tuneLength: $tuneLength, textToSpeech: $textToSpeech, promptless: $promptless, customServer: $customServer, apiEndpoint: $apiEndpoint, apiHeader: $apiHeader, apiToken: $apiToken, notificationsEnabled: $notificationsEnabled, emailVerified: $emailVerified, locationEnabled: $locationEnabled, gameMode: $gameMode, audioOutputRoute: $audioOutputRoute, photoCapture: $photoCapture, timezone: $timezone, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$UserProfileDetailCopyWith<$Res> implements $UserProfileDetailCopyWith<$Res> {
  factory _$UserProfileDetailCopyWith(_UserProfileDetail value, $Res Function(_UserProfileDetail) _then) = __$UserProfileDetailCopyWithImpl;
@override @useResult
$Res call({
 String userId, String username, String email, String phone, String name, String avatarName, AvatarImages? avatarImages, String genesisState, int? genesisOnboardingStep, bool isGenesisCompleted, bool isActive, double? latitude, double? longitude, ProfileLocation? location, String userOnboardingStep, bool isUserOnboarded, String plan, String? planExpiry, int level, String quote, String characterBio, ProfileEvolution? evolution, double? growth, double? growthPointsToNextLevel, double? pointsIntoCurrentLevel, int? rank, String? genesisScenario, String? genesisSystemResponse, int? genesisNextOnboardingStep, String languageCode, String selectedLanguage, String voice, String selectedVoice, String tunePrompt, int tuneTemperature, int tuneLength, bool textToSpeech, bool promptless, bool customServer, String? apiEndpoint, String? apiHeader, String? apiToken, bool notificationsEnabled, bool emailVerified, bool locationEnabled, bool gameMode, String audioOutputRoute, bool photoCapture, String? timezone, String? createdAt
});


@override $AvatarImagesCopyWith<$Res>? get avatarImages;@override $ProfileLocationCopyWith<$Res>? get location;@override $ProfileEvolutionCopyWith<$Res>? get evolution;

}
/// @nodoc
class __$UserProfileDetailCopyWithImpl<$Res>
    implements _$UserProfileDetailCopyWith<$Res> {
  __$UserProfileDetailCopyWithImpl(this._self, this._then);

  final _UserProfileDetail _self;
  final $Res Function(_UserProfileDetail) _then;

/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? userId = null,Object? username = null,Object? email = null,Object? phone = null,Object? name = null,Object? avatarName = null,Object? avatarImages = freezed,Object? genesisState = null,Object? genesisOnboardingStep = freezed,Object? isGenesisCompleted = null,Object? isActive = null,Object? latitude = freezed,Object? longitude = freezed,Object? location = freezed,Object? userOnboardingStep = null,Object? isUserOnboarded = null,Object? plan = null,Object? planExpiry = freezed,Object? level = null,Object? quote = null,Object? characterBio = null,Object? evolution = freezed,Object? growth = freezed,Object? growthPointsToNextLevel = freezed,Object? pointsIntoCurrentLevel = freezed,Object? rank = freezed,Object? genesisScenario = freezed,Object? genesisSystemResponse = freezed,Object? genesisNextOnboardingStep = freezed,Object? languageCode = null,Object? selectedLanguage = null,Object? voice = null,Object? selectedVoice = null,Object? tunePrompt = null,Object? tuneTemperature = null,Object? tuneLength = null,Object? textToSpeech = null,Object? promptless = null,Object? customServer = null,Object? apiEndpoint = freezed,Object? apiHeader = freezed,Object? apiToken = freezed,Object? notificationsEnabled = null,Object? emailVerified = null,Object? locationEnabled = null,Object? gameMode = null,Object? audioOutputRoute = null,Object? photoCapture = null,Object? timezone = freezed,Object? createdAt = freezed,}) {
  return _then(_UserProfileDetail(
userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,username: null == username ? _self.username : username // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,avatarName: null == avatarName ? _self.avatarName : avatarName // ignore: cast_nullable_to_non_nullable
as String,avatarImages: freezed == avatarImages ? _self.avatarImages : avatarImages // ignore: cast_nullable_to_non_nullable
as AvatarImages?,genesisState: null == genesisState ? _self.genesisState : genesisState // ignore: cast_nullable_to_non_nullable
as String,genesisOnboardingStep: freezed == genesisOnboardingStep ? _self.genesisOnboardingStep : genesisOnboardingStep // ignore: cast_nullable_to_non_nullable
as int?,isGenesisCompleted: null == isGenesisCompleted ? _self.isGenesisCompleted : isGenesisCompleted // ignore: cast_nullable_to_non_nullable
as bool,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,latitude: freezed == latitude ? _self.latitude : latitude // ignore: cast_nullable_to_non_nullable
as double?,longitude: freezed == longitude ? _self.longitude : longitude // ignore: cast_nullable_to_non_nullable
as double?,location: freezed == location ? _self.location : location // ignore: cast_nullable_to_non_nullable
as ProfileLocation?,userOnboardingStep: null == userOnboardingStep ? _self.userOnboardingStep : userOnboardingStep // ignore: cast_nullable_to_non_nullable
as String,isUserOnboarded: null == isUserOnboarded ? _self.isUserOnboarded : isUserOnboarded // ignore: cast_nullable_to_non_nullable
as bool,plan: null == plan ? _self.plan : plan // ignore: cast_nullable_to_non_nullable
as String,planExpiry: freezed == planExpiry ? _self.planExpiry : planExpiry // ignore: cast_nullable_to_non_nullable
as String?,level: null == level ? _self.level : level // ignore: cast_nullable_to_non_nullable
as int,quote: null == quote ? _self.quote : quote // ignore: cast_nullable_to_non_nullable
as String,characterBio: null == characterBio ? _self.characterBio : characterBio // ignore: cast_nullable_to_non_nullable
as String,evolution: freezed == evolution ? _self.evolution : evolution // ignore: cast_nullable_to_non_nullable
as ProfileEvolution?,growth: freezed == growth ? _self.growth : growth // ignore: cast_nullable_to_non_nullable
as double?,growthPointsToNextLevel: freezed == growthPointsToNextLevel ? _self.growthPointsToNextLevel : growthPointsToNextLevel // ignore: cast_nullable_to_non_nullable
as double?,pointsIntoCurrentLevel: freezed == pointsIntoCurrentLevel ? _self.pointsIntoCurrentLevel : pointsIntoCurrentLevel // ignore: cast_nullable_to_non_nullable
as double?,rank: freezed == rank ? _self.rank : rank // ignore: cast_nullable_to_non_nullable
as int?,genesisScenario: freezed == genesisScenario ? _self.genesisScenario : genesisScenario // ignore: cast_nullable_to_non_nullable
as String?,genesisSystemResponse: freezed == genesisSystemResponse ? _self.genesisSystemResponse : genesisSystemResponse // ignore: cast_nullable_to_non_nullable
as String?,genesisNextOnboardingStep: freezed == genesisNextOnboardingStep ? _self.genesisNextOnboardingStep : genesisNextOnboardingStep // ignore: cast_nullable_to_non_nullable
as int?,languageCode: null == languageCode ? _self.languageCode : languageCode // ignore: cast_nullable_to_non_nullable
as String,selectedLanguage: null == selectedLanguage ? _self.selectedLanguage : selectedLanguage // ignore: cast_nullable_to_non_nullable
as String,voice: null == voice ? _self.voice : voice // ignore: cast_nullable_to_non_nullable
as String,selectedVoice: null == selectedVoice ? _self.selectedVoice : selectedVoice // ignore: cast_nullable_to_non_nullable
as String,tunePrompt: null == tunePrompt ? _self.tunePrompt : tunePrompt // ignore: cast_nullable_to_non_nullable
as String,tuneTemperature: null == tuneTemperature ? _self.tuneTemperature : tuneTemperature // ignore: cast_nullable_to_non_nullable
as int,tuneLength: null == tuneLength ? _self.tuneLength : tuneLength // ignore: cast_nullable_to_non_nullable
as int,textToSpeech: null == textToSpeech ? _self.textToSpeech : textToSpeech // ignore: cast_nullable_to_non_nullable
as bool,promptless: null == promptless ? _self.promptless : promptless // ignore: cast_nullable_to_non_nullable
as bool,customServer: null == customServer ? _self.customServer : customServer // ignore: cast_nullable_to_non_nullable
as bool,apiEndpoint: freezed == apiEndpoint ? _self.apiEndpoint : apiEndpoint // ignore: cast_nullable_to_non_nullable
as String?,apiHeader: freezed == apiHeader ? _self.apiHeader : apiHeader // ignore: cast_nullable_to_non_nullable
as String?,apiToken: freezed == apiToken ? _self.apiToken : apiToken // ignore: cast_nullable_to_non_nullable
as String?,notificationsEnabled: null == notificationsEnabled ? _self.notificationsEnabled : notificationsEnabled // ignore: cast_nullable_to_non_nullable
as bool,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,locationEnabled: null == locationEnabled ? _self.locationEnabled : locationEnabled // ignore: cast_nullable_to_non_nullable
as bool,gameMode: null == gameMode ? _self.gameMode : gameMode // ignore: cast_nullable_to_non_nullable
as bool,audioOutputRoute: null == audioOutputRoute ? _self.audioOutputRoute : audioOutputRoute // ignore: cast_nullable_to_non_nullable
as String,photoCapture: null == photoCapture ? _self.photoCapture : photoCapture // ignore: cast_nullable_to_non_nullable
as bool,timezone: freezed == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AvatarImagesCopyWith<$Res>? get avatarImages {
    if (_self.avatarImages == null) {
    return null;
  }

  return $AvatarImagesCopyWith<$Res>(_self.avatarImages!, (value) {
    return _then(_self.copyWith(avatarImages: value));
  });
}/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileLocationCopyWith<$Res>? get location {
    if (_self.location == null) {
    return null;
  }

  return $ProfileLocationCopyWith<$Res>(_self.location!, (value) {
    return _then(_self.copyWith(location: value));
  });
}/// Create a copy of UserProfileDetail
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ProfileEvolutionCopyWith<$Res>? get evolution {
    if (_self.evolution == null) {
    return null;
  }

  return $ProfileEvolutionCopyWith<$Res>(_self.evolution!, (value) {
    return _then(_self.copyWith(evolution: value));
  });
}
}

// dart format on
