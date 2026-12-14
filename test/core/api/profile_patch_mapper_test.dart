import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/profile_patch_mapper.dart';

void main() {
  test('passes through API keys and duplicates language/voice aliases', () {
    final body = toProfilePatchBody({
      'isUserOnboarded': true,
      'languageCode': 'fr-FR',
      'voice': 'Puck',
      'tunePrompt': 'hello',
    });

    expect(body['isUserOnboarded'], isTrue);
    expect(body.containsKey('selectedAgent'), isFalse);
    expect(body.containsKey('agentId'), isFalse);
    expect(body['languageCode'], 'fr-FR');
    expect(body['selectedLanguage'], 'fr-FR');
    expect(body['voice'], 'Puck');
    expect(body['selectedVoice'], 'Puck');
    expect(body['tunePrompt'], 'hello');
  });

  test('drops removed agent selection fields from PATCH body', () {
    final body = toProfilePatchBody({
      'selectedAgent': 'agent-1',
      'agentId': '42',
      'selectedAgents': ['NoaClassic'],
    });

    expect(body.containsKey('selectedAgent'), isFalse);
    expect(body.containsKey('agentId'), isFalse);
    expect(body.containsKey('selectedAgents'), isFalse);
  });
}
