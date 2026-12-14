import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/profile/profile_prefs_sync.dart';

void main() {
  test('preferenceUpdatesToProfilePatch duplicates language and voice', () {
    final patch = ProfilePrefsSync.preferenceUpdatesToProfilePatch({
      'languageCode': 'fr-FR',
      'voice': 'Puck',
      'tunePrompt': 'hi',
    });

    expect(patch['languageCode'], 'fr-FR');
    expect(patch['selectedLanguage'], 'fr-FR');
    expect(patch['voice'], 'Puck');
    expect(patch['selectedVoice'], 'Puck');
    expect(patch['tunePrompt'], 'hi');
  });
}
