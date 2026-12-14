import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/daily_chapter/models/world_chapter.dart';
import 'package:noa/features/daily_chapter/models/world_chapter_avatar_event.dart';

void main() {
  const chapter = WorldChapter(
    chapterId: 'c7',
    title: 'The New Arrivals',
    text: 'The mist parted.',
    number: 7,
  );

  test('a chapter not opened yet waits over the avatar, like Story did', () {
    final event = worldChapterAvatarEvent(chapter, null)!;
    expect(event.kind, AvatarEventKind.chapter);
    expect(event.calloutLabel, 'Daily chapter');
    expect(event.subtitle, 'The New Arrivals');
    expect(event.needsPlayer, isTrue);
  });

  test('once opened (or with no chapter) the bubble is gone', () {
    expect(worldChapterAvatarEvent(chapter, 'c7'), isNull);
    expect(worldChapterAvatarEvent(null, null), isNull);
  });

  test('a newer chapter brings it back, never with a number', () {
    const next = WorldChapter(chapterId: 'c8', title: '', text: 'Dawn.');
    final event = worldChapterAvatarEvent(next, 'c7')!;
    expect(event.calloutLabel, 'Daily chapter');
  });
}
