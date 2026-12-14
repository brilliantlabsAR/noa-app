import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/posts/models/post_avatar_event.dart';
import 'package:noa/features/posts/models/post_models.dart';

Post _post(String text) => Post(
  id: 'p1',
  author: const PostAuthor(userId: 'me', name: 'Me'),
  text: text,
  isMine: true,
);

const _chapter = AvatarEvent(
  kind: AvatarEventKind.chapter,
  calloutLabel: 'Daily chapter',
  title: 'DAILY CHAPTER',
  subtitle: 'x',
  needsPlayer: true,
);

const _pvp = AvatarEvent(
  kind: AvatarEventKind.pvp,
  calloutLabel: 'Your turn',
  title: 'PVP',
  subtitle: 'x',
  needsPlayer: true,
  id: 'u2',
);

void main() {
  test('no post: no event', () {
    expect(myPostAvatarEvent(null), isNull);
    expect(myPostAvatarEvent(_post('   ')), isNull);
  });

  test('own post: blue status with its text, keyed by post id', () {
    final e = myPostAvatarEvent(_post('Coffee  at the\npark?'))!;
    expect(e.kind, AvatarEventKind.post);
    expect(e.id, 'p1');
    expect(e.calloutLabel, 'Coffee at the park?');
    expect(e.needsPlayer, isFalse);
    expect(e.isBlue, isTrue);
  });

  test('long post is cut with an ellipsis', () {
    final e = myPostAvatarEvent(_post('a' * 100))!;
    expect(e.calloutLabel, '${'a' * postCalloutMaxChars}…');
  });

  group('callout with the post', () {
    final post = myPostAvatarEvent(_post('hi'))!;

    test('only the post: it owns the callout', () {
      expect(avatarCalloutFor([post])!.event, post);
    });

    test('post + one event that needs the player: that event shows', () {
      expect(avatarCalloutFor([_chapter, post])!.event, _chapter);
    });

    test('post + two events: picker, post last', () {
      final callout = avatarCalloutFor([_chapter, _pvp, post])!;
      expect(callout.isPicker, isTrue);
      expect(callout.choices.last, post);
    });
  });
}
