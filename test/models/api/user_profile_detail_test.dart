import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/api/auth_session_response.dart';

void main() {
  test('parses verify OTP user object (camelCase)', () {
    const sampleUser = {
      'userId': '695125cf00226c5e02a1',
      'username': 'user4',
      'email': 'user4@example.com',
      'isUserOnboarded': false,
      'selectedLanguage': 'en-US',
      'selectedVoice': 'Puck',
      'userOnboardingStep': 'start',
    };

    final session = AuthSessionResponse.fromJson({
      'user': sampleUser,
      'access': 'access-token',
      'refresh': 'refresh-token',
      'accessExpiresAt': 1779115362,
      'refreshExpiresAt': 1781703762,
    });

    expect(session.user.userId, '695125cf00226c5e02a1');
    expect(session.user.email, 'user4@example.com');
    expect(session.user.isUserOnboarded, isFalse);
    expect(session.user.resolvedLanguageCode, 'en-US');
    expect(session.user.resolvedVoice, 'Puck');
    expect(session.user.userOnboardingStep, 'start');
    expect(session.accessExpiresAt, 1779115362);
  });

  test('parses OAuth profile when userOnboardingStep is an int', () {
    final session = AuthSessionResponse.fromJson({
      'user': {
        'userId': 'd4e5f60718293a4b5c6d',
        'username': 'player_one',
        'email': 'alex@example.com',
        'userOnboardingStep': 3,
        'isUserOnboarded': true,
        'level': 5,
        'growth': 120,
      },
      'access': 'access-token',
      'refresh': 'refresh-token',
      'accessExpiresAt': 1779220450,
      'refreshExpiresAt': 1781808850,
    });

    expect(session.user.userOnboardingStep, '3');
    expect(session.user.level, 5);
    expect(session.user.isUserOnboarded, isTrue);
  });
}
