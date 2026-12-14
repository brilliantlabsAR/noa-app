import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/models/api/auth_session_response.dart';

/// Sample from backend `GET/POST` verify + `GET /api/users/me/`.
const kBackendUserProfileSample = {
  'userId': 'dummyuser00368c4498f5',
  'username': 'dummyuser',
  'email': 'dummyuser@dummyuser.com',
  'phone': '',
  'name': 'Dummy User',
  'avatarName': '',
  'avatarImages': {
    'avatarId': 'dummyuser00368c4498f5/avatar_update.png',
    'avatarVersion': 21,
    'avatars': {
      'original': 'https://storage.example.com/bucket/storage/avatars/0000example0000avatar.png',
      'medium': 'https://storage.example.com/bucket/storage/avatars/0000example0000avatar_256.png',
      'small': 'https://storage.example.com/bucket/storage/avatars/0000example0000avatar_128.png',
    },
  },
  'genesisState': 'hatched',
  'isGenesisCompleted': true,
  'genesisOnboardingStep': 10,
  'isActive': true,
  'latitude': 0.0,
  'longitude': 0.0,
  'location': {'latitude': 0.0, 'longitude': 0.0},
  'userOnboardingStep': 1,
  'isUserOnboarded': false,
  'plan': 'free',
  'planExpiry': null,
  'growth': 120.0,
  'growthPointsToNextLevel': 15.6,
  'pointsIntoCurrentLevel': 4.4,
  'level': 0,
  'stats': {'totalMessages': 0, 'dailyStreak': 0},
  'quote': '',
  'selectedLanguage': 'en-US',
  'voice': 'alloy',
  'selectedVoice': 'alloy',
  'tunePrompt': '',
  'tuneTemperature': 50,
  'tuneLength': 2,
  'textToSpeech': false,
  'promptless': false,
  'customServer': false,
  'apiEndpoint': null,
  'apiHeader': null,
  'apiToken': null,
  'deviceTokensCount': 1,
  'notificationsEnabled': true,
  'emailVerified': true,
  'locationEnabled': true,
  'audioOutputRoute': 'speaker',
  'photoCapture': false,
  'photoCaptureInterval': 0,
  'theme': 'system',
  'createdAt': '2026-05-06T09:41:18Z',
  'lastLogin': null,
};

void main() {
  test('userProfileDetailFromApiJson parses backend users/me shape', () {
    final profile = userProfileDetailFromApiJson(kBackendUserProfileSample);

    expect(profile.userId, 'dummyuser00368c4498f5');
    expect(profile.name, 'Dummy User');
    expect(profile.genesisState, 'hatched');
    expect(profile.isGenesisCompleted, isTrue);
    expect(profile.userOnboardingStep, '1');
    expect(profile.genesisOnboardingStep, 10);
    expect(profile.resolvedGenesisOnboardingStep, 10);
    expect(profile.shouldShowTutorialOnboarding, isTrue);
    expect(profile.growth, 120);
    expect(profile.growthPointsToNextLevel, 15.6);
    expect(profile.pointsIntoCurrentLevel, 4.4);
    expect(profile.level, 0);
    expect(profile.resolvedLanguageCode, 'en-US');
    expect(profile.resolvedVoice, 'alloy');
    expect(profile.resolvedAvatarUrl, contains('_256.png'));
    expect(
      profile.resolvedAvatarCacheKey,
      'dummyuser00368c4498f5/avatar_update.png@21',
    );
    expect(profile.locationEnabled, isTrue);
    expect(profile.emailVerified, isTrue);
  });

  test('AuthSessionResponse verify OTP embeds same user object', () {
    final session = AuthSessionResponse.fromJson({
      'user': kBackendUserProfileSample,
      'access': 'access-token',
      'refresh': 'refresh-token',
      'accessExpiresAt': 1779115362,
    });

    expect(session.user.email, 'dummyuser@dummyuser.com');
    expect(session.user.resolvedGenesisOnboardingStep, 10);
  });

  test('GenesisV3StatusResponse uses genesis step not tutorial step', () {
    final profile = userProfileDetailFromApiJson(kBackendUserProfileSample);
    final status = GenesisV3StatusResponse.fromProfile(profile);

    expect(status.onboardingStep, 4);
    expect(status.state, 'hatched');
    expect(status.isComplete, isTrue);
  });

  test('tutorial and genesis fields stay independent', () {
    final profile = userProfileDetailFromApiJson({
      ...kBackendUserProfileSample,
      'userOnboardingStep': 10,
      'isUserOnboarded': true,
      'genesisOnboardingStep': 3,
      'isGenesisCompleted': false,
      'genesisState': 'in_progress',
    });
    expect(profile.shouldShowTutorialOnboarding, isFalse);
    expect(profile.resolvedGenesisOnboardingStep, 3);
    expect(profile.isGenesisCompleted, isFalse);
  });
}
