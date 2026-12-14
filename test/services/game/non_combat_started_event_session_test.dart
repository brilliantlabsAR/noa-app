import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/pve_session_fields.dart';

/// Payloads copied from a live run on noa-test (2026-10-06): the started
/// event and the session GET for the same encounter. The rebuilt session must
/// match the GET on every field the opening screen reads.
void main() {
  const clover = <String, dynamic>{
    'type': 'non_combat_pve_encounter_started',
    'status': 'completed',
    'session_id': '0c4cd0b4-7eaa-442a-8054-9ce18c6e7f44',
    'profile_slug': 'clover',
    'profile_name': 'Clover',
    'encounter_name': 'The Quiet Stitch',
    'carryover_text':
        'winding copper wire onto a spool\nHeard you were deep in tech work '
        'with Alex earlier today. Which ancient text is known as the song of '
        'the lord?',
    'prompt': 'Which one?',
    'interaction_type': 'quiz',
    'npc_question':
        'Heard you were deep in tech work with Alex earlier today. Which '
        'ancient text is known as the song of the lord?',
    'grading_mode': 'factual',
    'estimate_unit': null,
    'options': ['Bhagavad Gita', 'Upanishads', 'Rigveda', 'Ramayana'],
    'npc_avatar_url':
        'https://storage.googleapis.com/b/npc/base.png?X-Goog-Signature=x',
  };

  const faye = <String, dynamic>{
    'status': 'completed',
    'session_id': 'e528b5fe-f79c-44ad-ab7c-59395adff711',
    'profile_slug': 'faye',
    'profile_name': 'Faye',
    'encounter_name': 'A question',
    'carryover_text':
        "Everyone's got something that eats up their days. What's yours? Is "
        "it what you thought you'd end up doing?",
    'prompt': '',
    'interaction_type': 'profile_question',
    'npc_question':
        "Everyone's got something that eats up their days. What's yours? Is "
        "it what you thought you'd end up doing?",
    'grading_mode': 'open',
    'estimate_unit': null,
    'options': null,
  };

  test(
    'quiz with stage direction: scene_setup recovered as the GET had it',
    () {
      final s = nonCombatSessionFromStartedEvent(clover)!;
      final enc = s['encounter'] as Map<String, dynamic>;
      final profile = s['profile'] as Map<String, dynamic>;
      expect(enc['scene_setup'], 'winding copper wire onto a spool');
      expect(enc['encounter_name'], 'The Quiet Stitch');
      expect(enc['options'], hasLength(4));
      expect(enc['grading_mode'], 'factual');
      expect(s['carryover_text'], clover['carryover_text']);
      expect(s['prompt'], 'Which one?');
      expect(profile['name'], 'Clover');
      expect(profile['slug'], 'clover');
      expect(
        profile['image_url'],
        startsWith('https://storage.googleapis.com/'),
      );
      // The scene splits exactly as it does from the GET.
      expect(
        nonCombatSceneWithStageDirection(
          scene: s['carryover_text'] as String,
          sceneSetup: enc['scene_setup'] as String,
        ),
        startsWith('*winding copper wire onto a spool*\n\nHeard you were'),
      );
    },
  );

  test('npc_id is kept at the top level, number or string', () {
    final asNumber = nonCombatSessionFromStartedEvent({...faye, 'npc_id': 42})!;
    expect(asNumber['npc_id'], '42');
    final asString = nonCombatSessionFromStartedEvent({
      ...faye,
      'npc_id': ' 42 ',
    })!;
    expect(asString['npc_id'], '42');
    expect(nonCombatSessionFromStartedEvent(faye)!['npc_id'], isNull);
  });

  test('pveIdString: number, string, blank, missing', () {
    expect(pveIdString({'npc_id': 7}, 'npc_id'), '7');
    expect(pveIdString({'npc_id': '7'}, 'npc_id'), '7');
    expect(pveIdString({'npc_id': ''}, 'npc_id'), isNull);
    expect(pveIdString({'npc_id': null}, 'npc_id'), isNull);
    expect(pveIdString(const {}, 'npc_id'), isNull);
  });

  test('profile question: empty scene_setup, empty prompt, no options', () {
    final s = nonCombatSessionFromStartedEvent(faye)!;
    final enc = s['encounter'] as Map<String, dynamic>;
    expect(enc['scene_setup'], '');
    expect(enc['options'], isNull);
    expect(pveString(s, 'prompt'), isNull);
  });

  test('job status is never copied as the session status', () {
    expect(
      nonCombatSessionFromStartedEvent(clover)!.containsKey('status'),
      isFalse,
    );
  });

  test('explicit scene_setup from the server wins', () {
    final s = nonCombatSessionFromStartedEvent({
      ...faye,
      'scene_setup': 'leaning on a fence',
      'carryover_text': 'leaning on a fence\nHow was your day?',
      'npc_question': 'something else',
    })!;
    expect((s['encounter'] as Map)['scene_setup'], 'leaning on a fence');
  });

  test('falls back to GET when the scene cannot be rebuilt exactly', () {
    expect(
      nonCombatSessionFromStartedEvent({...clover, 'npc_question': null}),
      isNull,
    );
    expect(
      nonCombatSessionFromStartedEvent({
        ...clover,
        'npc_question': 'a different question',
      }),
      isNull,
    );
    expect(
      nonCombatSessionFromStartedEvent({...clover, 'session_id': ''}),
      isNull,
    );
    expect(
      nonCombatSessionFromStartedEvent({...clover, 'carryover_text': null}),
      isNull,
    );
    expect(
      nonCombatSessionFromStartedEvent({...clover, 'profile_name': null}),
      isNull,
    );
  });
}
