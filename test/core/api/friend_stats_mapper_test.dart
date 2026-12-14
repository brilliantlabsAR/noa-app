import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/friend_stats_mapper.dart';

void main() {
  test('friendStatsDetailFromJson parses level and lastChallengeData', () {
    final detail = friendStatsDetailFromJson({
      'quote': 'Ready when you are.',
      'level': 12,
    });

    expect(detail.quote, 'Ready when you are.');
    expect(detail.level, 12);
  });

  test('friendStatsDetailFromJson reads the friend card sections', () {
    final detail = friendStatsDetailFromJson({
      'level': 7,
      'pointsIntoCurrentLevel': 120.0,
      'growthPointsToNextLevel': 300,
      'characterBio': 'Likes long walks.',
      'npcs': [
        {'id': 'n1', 'name': 'Moss', 'imageUrl': null, 'profileSlug': 'moss'},
        {'id': 'n2', 'name': 'Fern', 'imageUrl': 'https://x/fern.png'},
        {'name': 'no id'},
      ],
    });

    expect(detail.pointsIntoCurrentLevel, 120.0);
    expect(detail.growthPointsToNextLevel, 300.0);
    expect(detail.characterBio, 'Likes long walks.');
    expect(detail.npcs!.map((n) => n.id), ['n1', 'n2']);
    expect(detail.npcs!.first.imageUrl, isNull);
    expect(detail.npcs!.first.profileSlug, 'moss');
    expect(detail.npcs![1].imageUrl, 'https://x/fern.png');
  });

  test('friend card sections the server left out stay null', () {
    final detail = friendStatsDetailFromJson({'level': 3});

    expect(detail.pointsIntoCurrentLevel, isNull);
    expect(detail.growthPointsToNextLevel, isNull);
    expect(detail.characterBio, isNull);
    expect(detail.npcs, isNull);
  });

  test('parseLastChallengeData extracts challenge id and display text', () {
    final preview = parseLastChallengeData({
      'challenge_id': 'ch-99',
      'challenge_description': 'Face me at noon',
      'in_app_notification_id': 'notif-42',
      'challenger_id': 'user-a',
    });

    expect(preview, isNotNull);
    expect(preview!.challengeId, 'ch-99');
    expect(preview.displayText, 'Face me at noon');
    expect(preview.inAppNotificationId, 'notif-42');
    expect(preview.challengerId, 'user-a');
  });

  test('parseLastChallengeData ignores notification_id key', () {
    final preview = parseLastChallengeData({
      'challenge_id': 'ch-1',
      'notification_id': 'legacy-should-not-use',
    });

    expect(preview, isNotNull);
    expect(preview!.challengeId, 'ch-1');
    expect(preview.inAppNotificationId, isNull);
  });

  test('parseLastChallengeData returns null without challenge id', () {
    expect(parseLastChallengeData({'in_app_notification_id': 'n1'}), isNull);
  });
}
