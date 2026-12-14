import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/advice/models/advice_pending.dart';
import 'package:noa/features/advice/models/advice_summary.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';

void main() {
  test('parses the advice_summary push data', () {
    final s = AdviceSummary.fromJson({
      'challenge_id': '0d7e3a52',
      'message': 'Three players had ideas for Leo\'s homework…',
      'tips': ['Try a 20-minute timer', 'Praise the effort, not the grade'],
      'count': 3,
    })!;
    expect(s.tips, hasLength(2));
    expect(s.count, 3);
    expect(AdviceSummary.fromJson({'message': 'x'}), isNull);
    expect(s.shadow, isNull);
  });

  test('summary carries the freed shadow (object or FCM JSON string)', () {
    final fromObject = AdviceSummary.fromJson({
      'challenge_id': 'c',
      'message': 'm',
      'shadow': {
        'npc_id': 'n-1',
        'slug': 'ember',
        'name': 'Ember',
        'image_url': 'https://x/ember.png',
      },
    })!;
    expect(fromObject.shadow!.name, 'Ember');
    expect(fromObject.shadow!.npcId, 'n-1');

    final fromString = AdviceSummary.fromJson({
      'challenge_id': 'c',
      'message': 'm',
      'shadow': '{"npc_id":"n-1","slug":"ember","name":"Ember"}',
    })!;
    expect(fromString.shadow!.slug, 'ember');
    expect(fromString.shadow!.imageUrl, isNull);
  });

  test('advice ask headline and summary toast', () {
    expect(
      InteractionConstants.adviceIntro('Milton'),
      'Milton needs your advice for another player',
    );
    expect(shouldShowUserFacingAlertBanner(AdviceFcmTypes.summary), isTrue);
  });

  test('summary is told in the overlay with its tips and count', () {
    final talk = adviceSummaryTalk(
      const AdviceSummary(
        challengeId: 'c',
        message: 'Here is what they said.',
        tips: ['Try a timer'],
        count: 3,
      ),
    );
    expect(talk.message, 'Here is what they said.');
    expect(talk.points, ['Try a timer']);
    expect(talk.footer, 'From 3 players');
    expect(talk.speaks, isTrue);
    expect(talk.speaker.name, 'Noa');
  });

  test('summary is told by the freed shadow when present', () {
    final talk = adviceSummaryTalk(
      const AdviceSummary(
        challengeId: 'c',
        message: 'I never forgot how you helped me.',
        shadow: AdviceShadow(name: 'Ember', imageUrl: 'https://x/ember.png'),
      ),
    );
    expect(talk.speaker.name, 'Ember');
    expect(talk.speaker.imageUrl, 'https://x/ember.png');
    expect(talk.footer, isNull);
  });

  test('pending ask parses the push / advice/pending/ shape', () {
    final p = AdvicePending.fromJson({
      'challenge_id': 'c1',
      'question': 'How do you help a child who freezes on word problems?',
      'shadow': {'npc_id': 'n1', 'name': 'Pip', 'image_url': 'https://x/p'},
      'expires_at': '2026-11-09T10:00:00Z',
    })!;
    expect(p.challengeId, 'c1');
    expect(p.shadow!.name, 'Pip');
    expect(p.expiresAt, DateTime.utc(2026, 11, 9, 10));
    expect(AdvicePending.fromJson({'challenge_id': 'c1'}), isNull);
    expect(AdvicePending.fromJson(null), isNull);
  });

  test('advice pushes toast in the foreground', () {
    for (final t in AdviceFcmTypes.all) {
      expect(shouldShowUserFacingAlertBanner(t), isTrue, reason: t);
    }
  });

  test('summary talk is keyed so its picture caches by npc id', () {
    final talk = adviceSummaryTalk(
      const AdviceSummary(
        challengeId: 'c9',
        message: 'm',
        shadow: AdviceShadow(name: 'Pip', npcId: 'n1', imageUrl: 'https://x'),
      ),
    );
    expect(talk.id, 'advice_summary:c9');
    expect(talk.speaker.cacheKey, 'n1');
  });

  test('a phone push carries tips as JSON text', () {
    final s = AdviceSummary.fromJson({
      'challenge_id': 'c1',
      'message': 'Here is what others said.',
      'tips': '["Sleep at the same time", "No screens late"]',
    })!;
    expect(s.tips, ['Sleep at the same time', 'No screens late']);
  });

  test('a history row knows whether it was read', () {
    final unread = AdviceSummary.fromJson({
      'challenge_id': 'c2',
      'message': 'Two players answered.',
      'challenge': 'Keeping a sleep routine',
      'count': 2,
      'read_at': null,
    })!;
    expect(unread.read, isFalse);
    expect(unread.challenge, 'Keeping a sleep routine');
    final read = AdviceSummary.fromJson({
      'challenge_id': 'c3',
      'message': 'Three players answered.',
      'read_at': '2026-11-08T12:00:00Z',
    })!;
    expect(read.read, isTrue);
  });

  test('Say thanks shows until thanked, then the footer says so', () {
    const summary = AdviceSummary(challengeId: 'c1', message: 'm', count: 2);
    final open = adviceSummaryTalk(summary, onThanks: () {});
    expect(open.actions.single.label, 'Say thanks');
    expect(open.footer, 'From 2 players');
    final done = adviceSummaryTalk(summary, onThanks: () {}, thanked: true);
    expect(done.actions, isEmpty);
    expect(done.footer, 'From 2 players · You said thanks');
    // Nobody to thank without helpers.
    expect(
      adviceSummaryTalk(
        const AdviceSummary(challengeId: 'c2', message: 'm'),
        onThanks: () {},
      ).actions,
      isEmpty,
    );
  });

  test('history rows carry thanked; the npc carries helped_count', () {
    final s = AdviceSummary.fromJson({
      'challenge_id': 'c1',
      'message': 'm',
      'thanked': true,
      'shadow': '{"name":"Pip","helped_count":4}',
    })!;
    expect(s.thanked, isTrue);
    expect(s.shadow!.helpedCount, 4);
  });

  test('advice_thanks shows the helper\'s own count, not the NPC\'s', () {
    final talk = adviceThanksTalk({
      'message': 'Someone you helped says thanks.',
      'npc': {'npc_id': 'n1', 'name': 'Pip', 'helped_count': 7},
      // FCM data delivers numbers as strings.
      'helped_count': '1',
    });
    expect(talk.speaker.name, 'Pip');
    expect(talk.message, 'Someone you helped says thanks.');
    expect(talk.footer, 'Helped 1 person');
    expect(helpedCountLabel(0), isNull);
    expect(helpedCountLabel(5), 'Helped 5 people');
    expect(AdviceFcmTypes.all, contains('advice_thanks'));
  });
}
