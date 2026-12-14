import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/daily_chapter/models/world_chapter.dart';
import 'package:noa/features/daily_chapter/providers/world_chapter_provider.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';

void main() {
  test('parses the push and the latest route', () {
    final push = WorldChapter.fromJson({
      'chapter_id': 'ch12',
      'number': '12',
      'date': '2026-11-08',
      'title': 'The Otter Who Remembered the Tide',
      'text': 'Across the city, shadows found their shape…',
      'image_url': 'https://x/ch12.png',
    })!;
    expect(push.number, 12);
    expect(push.imageUrl, 'https://x/ch12.png');

    // The route sends `id` too; `image_url` may be null (no picture).
    final route = WorldChapter.fromJson({
      'id': 'ch13',
      'title': 'T',
      'text': 'Words',
      'image_url': null,
    })!;
    expect(route.chapterId, 'ch13');
    expect(route.imageUrl, isNull);
    expect(WorldChapter.fromJson({'chapter_id': 'x', 'title': 'T'}), isNull);
  });

  test('read like Story: title, line fade, spoken, picture by chapter', () {
    final talk = worldChapterTalk(
      const WorldChapter(
        chapterId: 'ch12',
        title: 'The Otter',
        text: 'Words',
        number: 12,
        date: '2026-11-08',
        imageUrl: 'https://x/ch12.png',
      ),
    );
    expect(talk.speaker.name, 'The Otter');
    expect(talk.lineFade, isTrue);
    expect(talk.speaks, isTrue);
    expect(talk.reply, isNull);
    expect(talk.header, 'Sunday, 8 Nov');
    expect(talk.pictureCacheKey, 'world_chapter:ch12');
    expect(talk.earlier, isEmpty);
  });

  test('past chapters sit above, oldest first', () {
    const today = WorldChapter(chapterId: 'c3', title: 'Three', text: 't3');
    final talk = worldChapterTalk(
      today,
      earlier: const [
        WorldChapter(chapterId: 'c2', title: 'Two', text: 't2', number: 2),
        WorldChapter(chapterId: 'c1', title: 'One', text: 't1', number: 1),
      ],
    );
    expect(talk.earlier.map((e) => e.title), ['One', 'Two']);
    expect(talk.earlier.last.header, isNull);
  });

  test('chapter push toasts in the foreground', () {
    expect(
      shouldShowUserFacingAlertBanner(WorldChapterFcmTypes.chapter),
      isTrue,
    );
  });

  test('teaser goal becomes the footer; none without a teaser', () {
    final c = WorldChapter.fromJson({
      'chapter_id': 'w1',
      'title': 'The Gate',
      'text': 'The old gate is stirring.',
      'teaser': {
        'text': 'Free a shadow today to wake it.',
        'goal': 'shadow_freed',
        'reward_first': true,
      },
    })!;
    expect(c.teaserGoal, 'shadow_freed');
    expect(
      worldChapterTalk(c).footer,
      "Today's goal: free a shadow · the first one is remembered",
    );
    final quiet = WorldChapter.fromJson({
      'chapter_id': 'w2',
      'title': 'Rain',
      'text': 'Rain fell on the world.',
      'teaser': null,
    })!;
    expect(worldChapterTalk(quiet).footer, isNull);
    expect(worldChapterTalk(quiet).pictureUrl, isNull);
  });
}
