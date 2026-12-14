import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/notes/glinerel_conversation_wire.dart';

void main() {
  group('IDs', () {
    test('new IDs match the server format and do not repeat', () {
      final ids = {
        for (var i = 0; i < 500; i++) GlinerelConversationWire.newId(),
      };
      expect(ids.length, 500);
      for (final id in ids) {
        expect(GlinerelConversationWire.isValidId(id), isTrue, reason: id);
        expect(id.length, lessThanOrEqualTo(64));
      }
    });

    test('server rule: 1-64 of A-Z a-z 0-9 . _ : -', () {
      expect(GlinerelConversationWire.isValidId('a'), isTrue);
      expect(GlinerelConversationWire.isValidId('p:ab.CD_9-x'), isTrue);
      expect(GlinerelConversationWire.isValidId('x' * 64), isTrue);
      expect(GlinerelConversationWire.isValidId('x' * 65), isFalse);
      expect(GlinerelConversationWire.isValidId(''), isFalse);
      expect(GlinerelConversationWire.isValidId('has space'), isFalse);
      expect(GlinerelConversationWire.isValidId('slash/no'), isFalse);
      expect(GlinerelConversationWire.isValidId(null), isFalse);
    });

    test('chat attributes carry the ID and nlp_expected', () {
      expect(GlinerelConversationWire.chatAttributes('p:1'), {
        'client_message_id': 'p:1',
        'nlp_expected': 'true',
      });
    });
  });

  group('noa.reply_id', () {
    test('parses id and exact text', () {
      final reply = GlinerelConversationWire.parseReplyId(
        jsonEncode({
          'client_message_id': 'a:1',
          'text': ' Sarah works at Google ',
        }),
      );
      expect(reply?.id, 'a:1');
      expect(reply?.text, ' Sarah works at Google ');
    });

    test('anything else is ignored, never throws', () {
      for (final raw in [
        'not json',
        '[]',
        '{}',
        jsonEncode({'client_message_id': 'bad id', 'text': 'x'}),
        jsonEncode({'client_message_id': 'a:1'}),
        jsonEncode({'client_message_id': 'a:1', 'text': '   '}),
        jsonEncode({'client_message_id': 3, 'text': 'x'}),
      ]) {
        expect(GlinerelConversationWire.parseReplyId(raw), isNull, reason: raw);
      }
    });
  });

  test('batch body: items with block or null', () {
    final body = GlinerelConversationWire.batchBody([
      (
        messageId: 'p:1',
        text: 'I met Sarah',
        nlp: {'labels_version': 'glinerel-v1'},
      ),
      (messageId: 'a:2', text: 'ok', nlp: null),
    ]);
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final items = decoded['items'] as List;
    expect(items, hasLength(2));
    expect(items.first, {
      'message_id': 'p:1',
      'text': 'I met Sarah',
      'nlp': {'labels_version': 'glinerel-v1'},
    });
    expect((items.last as Map)['nlp'], isNull);
    expect((items.last as Map).containsKey('nlp'), isTrue);
  });
}
