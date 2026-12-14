import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_talks.dart';

void main() {
  String? headerFor(PostThreadState s) => postTalk(
    thread: s,
    now: DateTime(2026, 11, 21),
    onSend: (_) async => false,
    onLoadEarlier: () {},
    onPostMenu: (_, _) {},
    onReplyMenu: (_, _, _) {},
  ).header;

  test('a taken-down post says removed, an expired one ended', () {
    expect(
      headerFor(const PostThreadState(postId: 'p', gone: true, removed: true)),
      'This post was removed',
    );
    expect(
      headerFor(const PostThreadState(postId: 'p', gone: true)),
      'This post has ended',
    );
  });

  test('the illegal-content report reason uses the server value', () {
    expect(ReportReason.illegal.wire, 'illegal');
  });

  test('no Halo: you still read DMs, and are asked to get one to reply', () {
    String? footer({required bool canDm, bool? iHaveHalo}) => dmTalk(
      chat: DmChatState(
        friend: const PostAuthor(userId: 'f', name: 'Ana', isFriend: true),
        canDm: canDm,
      ),
      now: DateTime(2026, 11, 21),
      onSend: (_) async => false,
      onLoadEarlier: () {},
      onMessageMenu: (_, _, _) {},
      iHaveHalo: iHaveHalo,
    ).footer;

    expect(
      footer(canDm: false, iHaveHalo: false),
      'Get a Halo to reply. You can still read every message.',
    );
    expect(
      footer(canDm: false, iHaveHalo: true),
      "You can't message Ana right now.",
    );
    expect(footer(canDm: true, iHaveHalo: true), isNull);
  });

  test('the rules say an AI checks what is written', () {
    final talk = rulesTalk(onAgree: () {});
    expect(talk.points.any((p) => p.contains('Google AI')), isTrue);
  });
}
