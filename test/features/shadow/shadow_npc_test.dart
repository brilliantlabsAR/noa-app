import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/shadow/models/shadow_npc.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/game/game_fcm_payload.dart';

void main() {
  group('ShadowNpc.fromJson', () {
    test('asked shadow: a trivia question with four answers', () {
      final s = ShadowNpc.fromJson({
        'shadow_id': '71827ce9',
        'status': 'asked',
        'encounter_name': 'The Quiet Harbour',
        'topic': 'Sailing',
        'question': 'Which sea is the saltiest?',
        'options': ['Dead Sea', 'Red Sea', 'Baltic Sea', 'North Sea'],
        'npc_id': 'b7c6a5e6',
      })!;
      expect(s.isAsked, isTrue);
      expect(s.encounterName, 'The Quiet Harbour');
      expect(s.question, startsWith('Which sea'));
      expect(s.options, hasLength(4));
      expect(s.options.first, 'Dead Sea');
      expect(s.picture, isNull);
    });

    test('a push carries the answers as JSON text; blanks dropped', () {
      final s = ShadowNpc.fromJson({
        'shadow_id': 'p',
        'status': 'asked',
        'options': '["A", " ", "B", "C", "D"]',
      })!;
      expect(s.options, ['A', 'B', 'C', 'D']);
      expect(ShadowNpc.fromJson({'shadow_id': 'q'})!.options, isEmpty);
    });

    test('a wrong answer: vanished, with the right one and the fact', () {
      final s = ShadowNpc.fromJson({
        'shadow_id': 'w',
        'status': 'vanished',
        'chosen_index': '2',
        'is_correct': 'false',
        'correct_option': 'Dead Sea',
        'fact': 'It is almost ten times saltier than the ocean.',
        'npc_text': 'It was the Dead Sea. I fade…',
      })!;
      expect(s.isVanished, isTrue);
      expect(s.isAsked, isFalse);
      expect(s.chosenIndex, 2);
      expect(s.isCorrect, isFalse);
      expect(s.correctOption, 'Dead Sea');
      expect(s.fact, startsWith('It is almost'));
    });

    test('a right answer keeps its result fields through the picture', () {
      final s = ShadowNpc.fromJson({
        'shadow_id': 'r',
        'status': 'awaiting_name',
        'chosen_index': 0,
        'is_correct': true,
        'correct_option': 'Dead Sea',
        'fact': 'Salty.',
      })!;
      final drawn = s.withPicture(
        const ShadowPicture(generationStatus: 'ready', imageUrl: 'u'),
      );
      expect(drawn.isCorrect, isTrue);
      expect(drawn.chosenIndex, 0);
      expect(drawn.fact, 'Salty.');
    });

    test('awaiting_name carries its line, first words and picture', () {
      final s = ShadowNpc.fromJson({
        'shadow_id': 'a',
        'status': 'awaiting_name',
        'npc_id': 'n1',
        'answer': 'It gives me quiet…',
        'npc_text': 'Quiet. I can feel my form taking shape.',
        'first_words': 'Thank you for setting me free.',
        'picture': {
          'generation_status': 'ready',
          'image_url': 'https://x/otter.png',
          'name': '??',
        },
      })!;
      expect(s.isAwaitingName, isTrue);
      expect(s.npcText, startsWith('Quiet.'));
      expect(s.picture!.isReady, isTrue);

      final pending = ShadowNpc.fromJson({
        'shadow_id': 'b',
        'status': 'awaiting_name',
        'picture': {'generation_status': 'pending'},
      })!;
      expect(pending.picture!.isReady, isFalse);
      // shadow_picture_ready fills it in.
      final drawn = pending.withPicture(
        const ShadowPicture(
          generationStatus: ShadowPicture.statusReady,
          imageUrl: 'https://x/fox.png',
        ),
        npcId: 'n2',
      );
      expect(drawn.picture!.isReady, isTrue);
      expect(drawn.npcId, 'n2');
    });

    test('null / no id → none', () {
      expect(ShadowNpc.fromJson(null), isNull);
      expect(ShadowNpc.fromJson({'status': 'asked'}), isNull);
    });
  });

  test('ShadowNameResult reads the freed, named NPC', () {
    final r = ShadowNameResult.fromJson({
      'success': true,
      'npc_id': 'npc-1',
      'name': 'Pip',
      'first_words': 'Thanks for setting me free.',
      'image_url': 'https://x/pip.png',
      'generation_status': 'ready',
    })!;
    expect(r.npcId, 'npc-1');
    expect(r.name, 'Pip');
    expect(ShadowNameResult.fromJson({'success': true}), isNull);
  });

  test('job results answer a game wait; visible pushes toast', () {
    for (final t in ShadowNpcFcmTypes.results) {
      expect(isClientGameFcmType(t), isTrue, reason: t);
      expect(shouldShowUserFacingAlertBanner(t), isFalse, reason: t);
    }
    for (final t in ShadowNpcFcmTypes.visible) {
      expect(shouldShowUserFacingAlertBanner(t), isTrue, reason: t);
      expect(ShadowNpcFcmTypes.matches(t), isTrue);
    }
    expect(ShadowNpcFcmTypes.matches(ShadowNpcFcmTypes.pictureReady), isTrue);
    expect(ShadowNpcFcmTypes.matches('shadow_npc_retry'), isFalse);
    expect(ShadowNpcFcmTypes.matches('player_npc_pin_ready'), isFalse);
  });

  test('own freed shadow still drawing: its pin carries the shadow id', () {
    final pending = FriendSearchUser.fromJson({
      'user_id': 'npc-1',
      'username': 'Pip',
      'origin': 'shadow',
      'shadow_id': 's-1',
      'generation_status': 'pending',
    });
    expect(pending.pendingShadowId, 's-1');
    // Survives the presence cache round trip.
    expect(
      FriendSearchUser.fromJson(pending.toPresenceJson()).pendingShadowId,
      's-1',
    );
    final ready = FriendSearchUser.fromJson({
      'user_id': 'npc-1',
      'username': 'Pip',
      'origin': 'shadow',
      'shadow_id': 's-1',
      'generation_status': 'ready',
    });
    expect(ready.pendingShadowId, isNull);
  });

  test('a phone push carries the shadow as JSON text', () {
    final s = ShadowNpc.fromJson('{"shadow_id":"s1","status":"asked"}');
    expect(s?.shadowId, 's1');
    expect(ShadowNpc.fromJson('not json'), isNull);
  });

  test('a picture given up on is settled: the shadow is named without one', () {
    const failed = ShadowPicture(generationStatus: ShadowPicture.statusFailed);
    expect(failed.isReady, isFalse);
    expect(failed.isSettled, isTrue);
    const pending = ShadowPicture(generationStatus: 'pending');
    expect(pending.isSettled, isFalse);
  });
}
