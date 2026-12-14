import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/circles/models/circle.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';

void main() {
  test('an invite names nobody: the thing, counts and the NPC line', () {
    final c = CircleCurrent.fromJson({
      'circle': null,
      'invite': {
        'circle_id': 'c1',
        'thing': 'Spanish',
        'title': 'Spanish circle',
        'circle_status': 'forming',
        'invited_count': 5,
        'joined_count': 2,
        'npc': '{"npc_id":"n1","name":"Ember","image_url":"https://x/e.png"}',
        'npc_line': 'You and 4 others have been talking about Spanish lately.',
      },
    });
    expect(c.circle, isNull);
    expect(c.invite!.title, 'Spanish circle');
    expect(c.invite!.joinedCount, 2);
    expect(c.invite!.npc!.name, 'Ember');
    expect(c.needsPlayer, isTrue);
  });

  test('a circle: members, question with replies, story and unread', () {
    final c = CircleCurrent.fromJson({
      'invite': null,
      'circle': {
        'circle_id': 'c1',
        'thing': 'Spanish',
        'status': 'active',
        'my_status': 'joined',
        'round': 1,
        'members': [
          {'other_user_id': 'me', 'is_me': true, 'avatar_name': 'Alex'},
          {'other_user_id': 'u2', 'avatar_name': 'Mia', 'avatar_id': 'a2'},
        ],
        'question': {
          'question_id': 'q1',
          'question': 'What did you order in Spanish this week?',
          'week': 2,
          'replies': [
            {'reply_id': 'r1', 'avatar_name': 'Mia', 'text': 'Paella!'},
          ],
          'my_reply': null,
          'can_reply': true,
        },
        'latest_story': {'story_id': 's1', 'week': 1, 'text': 'Mia ordered…'},
        'unread': {'replies': 1, 'stories': 0},
        'can_continue': false,
        'continuing': false,
      },
    }).circle!;
    expect(c.title, 'Spanish circle');
    expect(c.status, CircleStatus.active);
    expect(c.isMember, isTrue);
    expect(c.others.single.name, 'Mia');
    expect(c.question!.othersReplies.single.text, 'Paella!');
    expect(c.question!.canReply, isTrue);
    expect(c.latestStory!.week, 1);
    expect(c.needsPlayer, isTrue);
  });

  test('an ended circle keeps members but nothing is owed', () {
    final c = Circle.fromJson({
      'circle_id': 'c1',
      'title': 'Spanish circle',
      'status': 'ended',
      'my_status': 'done',
      'members': [
        {'other_user_id': 'u2', 'avatar_name': 'Mia'},
      ],
      'question': {'question_id': 'q1', 'question': 'q', 'can_reply': false},
      'unread': {'replies': 0, 'stories': 0},
    })!;
    expect(c.isMember, isFalse);
    expect(c.needsPlayer, isFalse);
    expect(c.others, hasLength(1));
  });

  test('no circle, no invite: nothing to show', () {
    final c = CircleCurrent.fromJson({'circle': null, 'invite': null});
    expect(c.needsPlayer, isFalse);
  });

  test('circle pushes are routed and toast in the foreground', () {
    for (final t in [
      'circle_invite',
      'circle_started',
      'circle_question',
      'circle_story',
      'circle_ending',
    ]) {
      expect(CircleFcmTypes.matches(t), isTrue, reason: t);
      expect(shouldShowUserFacingAlertBanner(t), isTrue, reason: t);
    }
    expect(StoryConnectionFcmTypes.matches('player_nearby'), isTrue);
    expect(StoryConnectionFcmTypes.matches('same_place'), isTrue);
    expect(shouldShowUserFacingAlertBanner('month_recap'), isTrue);
  });
}
