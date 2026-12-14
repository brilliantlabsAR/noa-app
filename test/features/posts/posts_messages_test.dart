import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/posts/services/posts_halo_cards.dart';

void main() {
  group('PostsFcmTypes', () {
    final dm = {
      'dm_id': 'd1',
      'thread_id': 't1',
      'from': {'user_id': 'u2', 'name': 'Ana'},
      'text': 'hi',
    };

    test('matches only with the posts category', () {
      expect(PostsFcmTypes.matches(type: 'dm', category: 'posts'), isTrue);
      expect(PostsFcmTypes.matches(type: 'dm', category: 'game'), isFalse);
      expect(PostsFcmTypes.matches(type: 'other', category: 'posts'), isFalse);
    });

    test('dedupe id is the same on socket (map) and push (JSON string)', () {
      final socket = PostsFcmTypes.dedupeId({'type': 'dm', 'dm': dm});
      final push = PostsFcmTypes.dedupeId({'type': 'dm', 'dm': jsonEncode(dm)});
      expect(socket, 'dm:d1');
      expect(push, socket);
      expect(
        PostsFcmTypes.dedupeId({'type': 'post_expired', 'post_id': 'p1'}),
        'post_expired:p1',
      );
      expect(PostsFcmTypes.dedupeId({'type': 'user_wave'}), '');
      // Each read of a chat is its own event (else "Seen" stops after one).
      final r1 = PostsFcmTypes.dedupeId({
        'type': 'dm_read',
        'thread_id': 't1',
        'read_at': '2026-11-20T10:00:00Z',
      });
      final r2 = PostsFcmTypes.dedupeId({
        'type': 'dm_read',
        'thread_id': 't1',
        'read_at': '2026-11-20T10:05:00Z',
      });
      expect(r1, isNot(r2));
    });

    test('talk id of the chat or thread that already shows it', () {
      expect(
        PostsFcmTypes.talkIdFor({'type': 'dm', 'dm': jsonEncode(dm)}),
        'posts:dm:u2',
      );
      expect(
        PostsFcmTypes.talkIdFor({
          'type': 'post_reply',
          'reply': {'reply_id': 'r1', 'post_id': 'p9'},
        }),
        'posts:thread:p9',
      );
      expect(PostsFcmTypes.talkIdFor({'type': 'post_daily'}), isNull);
    });
  });

  group('PostsHaloCards paging', () {
    test('short text is one page', () {
      expect(PostsHaloCards.pages('Ana: hi'), ['Ana: hi']);
    });

    test('long text pages, keeps every word, and is capped', () {
      final words = List.generate(30, (i) => 'word$i').join(' ');
      final pages = PostsHaloCards.pages('Mack: $words');
      expect(pages.length, greaterThan(1));
      final joined = pages.join(' ').replaceAll('\n', ' ');
      expect(joined, contains('word0'));
      expect(joined, contains('word29'));
      final huge = PostsHaloCards.pages('x ' * 600);
      final chars = huge.join().replaceAll(RegExp(r'\s'), '').length;
      expect(chars, lessThanOrEqualTo(PostsHaloCards.maxChars));
    });

    test('a page stays 3–7 s', () {
      expect(PostsHaloCards.dwellFor('hi'), const Duration(seconds: 3));
      expect(PostsHaloCards.dwellFor('x' * 200), const Duration(seconds: 7));
    });
  });
}
