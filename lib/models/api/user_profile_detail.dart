import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/profile_evolution.dart';
import 'package:noa/models/api/profile_location.dart';
import 'package:noa/models/api/user_profile_api_json.dart';

part 'user_profile_detail.freezed.dart';
part 'user_profile_detail.g.dart';

/// `UserProfileDetail` — returned by OTP verify, OAuth login, and `GET /users/me/`.
///
/// App models use camelCase; `/api/users/me/` returns camelCase JSON.
///
/// Onboarding vs genesis (do not conflate):
/// - [userOnboardingStep] / [isUserOnboarded]: Noa tutorial (1..10); genesis + flag on server.
/// - [genesisOnboardingStep] / [isGenesisCompleted] / [genesisState]: genesis questionnaire only.
/// - [genesisNextOnboardingStep]: optional "next" hint from interact/FCM (not tutorial step).
@freezed
sealed class UserProfileDetail with _$UserProfileDetail {
  const UserProfileDetail._();

  const factory UserProfileDetail({
    @Default('') String userId,
    @Default('') String username,
    @Default('') String email,
    @Default('') String phone,
    @Default('') String name,
    @Default('') String avatarName,

    /// Avatar URLs + id/version (`avatarImages` on API).
    AvatarImages? avatarImages,
    @Default('') String genesisState,

    /// Current genesis questionnaire step (`genesisOnboardingStep` on API).
    int? genesisOnboardingStep,
    @Default(false) bool isGenesisCompleted,
    @Default(true) bool isActive,
    double? latitude,
    double? longitude,
    ProfileLocation? location,
    @Default('start') String userOnboardingStep,
    @Default(false) bool isUserOnboarded,
    @Default('free') String plan,
    String? planExpiry,
    @Default(0) int level,

    @Default('') String quote,

    /// Character bio from `GET /api/users/me/` (`character_bio`).
    /// Stable one-line character summary from the narrative pipeline.
    @Default('') String characterBio,

    /// Open avatar-evolution gate (`evolution`), null when nothing pending.
    ProfileEvolution? evolution,

    /// Soft Growth score from top-level `/users/me/` (`growth`).
    double? growth,

    /// Points remaining until next level (`growthPointsToNextLevel`).
    double? growthPointsToNextLevel,

    /// Points earned inside the current level (`pointsIntoCurrentLevel`).
    double? pointsIntoCurrentLevel,

    /// Soft leaderboard rank from top-level `/users/me/` (`rank`).
    int? rank,

    String? genesisScenario,
    String? genesisSystemResponse,
    int? genesisNextOnboardingStep,
    @Default('en-US') String languageCode,
    @Default('en-US') String selectedLanguage,
    @Default('') String voice,
    @Default('') String selectedVoice,
    @Default('') String tunePrompt,
    @Default(50) int tuneTemperature,
    @Default(2) int tuneLength,
    @Default(false) bool textToSpeech,
    @Default(false) bool promptless,
    @Default(false) bool customServer,
    String? apiEndpoint,
    String? apiHeader,
    String? apiToken,
    @Default(true) bool notificationsEnabled,

    /// From `/users/me/` (`emailVerified`). False for demo + Apple private-relay.
    @Default(true) bool emailVerified,

    /// Friend visibility for live location (`locationEnabled` on API).
    /// Defaults on. Does not stop location uploads — backend hides you from
    /// friends when off.
    @Default(true) bool locationEnabled,

    /// Game features on / off (`gameMode` on API). Only evolution checks it
    /// server-side today.
    @Default(true) bool gameMode,
    @Default('speaker') String audioOutputRoute,
    @Default(true) bool photoCapture,
    String? timezone,
    String? createdAt,
  }) = _UserProfileDetail;

  factory UserProfileDetail.fromJson(Map<String, dynamic> json) =>
      _$UserProfileDetailFromJson(normalizeUserProfileApiJson(json));

  String get resolvedLanguageCode {
    if (languageCode.isNotEmpty) {
      return languageCode;
    }
    if (selectedLanguage.isNotEmpty) {
      return selectedLanguage;
    }
    return 'en-US';
  }

  String get resolvedVoice {
    if (voice.isNotEmpty) {
      return voice;
    }
    if (selectedVoice.isNotEmpty) {
      return selectedVoice;
    }
    return 'alloy';
  }

  /// Medium URL from [avatarImages] (not legacy top-level `avatar`).
  String? get resolvedAvatarUrl => avatarImages?.mediumUrl;

  /// Cache key from [avatarImages] (`avatarId@version`).
  String? get resolvedAvatarCacheKey => avatarImages?.cacheKey;

  String get resolvedGenesisStateString {
    if (genesisState.isNotEmpty) {
      return genesisState;
    }
    if (isGenesisCompleted) {
      return 'hatched';
    }
    return 'not_started';
  }

  /// Points remaining until next level (`growthPointsToNextLevel`).
  double get resolvedGrowthPointsToNextLevel =>
      (growthPointsToNextLevel ?? 0).clamp(0, double.infinity);

  /// Points earned inside the current level (`pointsIntoCurrentLevel`).
  double? get resolvedPointsIntoCurrentLevel {
    final raw = pointsIntoCurrentLevel;
    if (raw == null) {
      return null;
    }
    return raw.clamp(0, double.infinity);
  }

  /// Genesis questionnaire step only (`genesisOnboardingStep` on API).
  int get resolvedGenesisOnboardingStep => genesisOnboardingStep ?? 0;

  /// Tutorial bubble should not show once the server marks tutorial complete.
  bool get shouldShowTutorialOnboarding => !isUserOnboarded;

  /// Shown when [name] is empty: a player who has not named themselves yet
  /// (the server's own default is "Player" too, 2026-10-07). `username` and
  /// `avatarName` are never fallbacks — they now carry the same value.
  static const String defaultDisplayName = 'Player';

  /// User-facing label from profile `name` only — never username or email.
  String get resolvedDisplayName {
    final trimmed = name.trim();
    return trimmed.isNotEmpty ? trimmed : defaultDisplayName;
  }

  /// Resolves any profile `name` string (e.g. friends API) with [defaultDisplayName].
  static String displayNameFrom(String? rawName) {
    final trimmed = rawName?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : defaultDisplayName;
  }
}
