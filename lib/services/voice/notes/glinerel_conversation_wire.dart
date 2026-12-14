import 'dart:convert';
import 'dart:math';

import 'package:noa/services/voice/notes/captured_speech_nlp.dart';

/// One conversation line in a `user_nlp` batch: its ID, the exact text the
/// phone tagged, and the `glinerel-v1` block — or null when nothing will come
/// for it (not tagged in time, not English), so the server stops waiting.
typedef GlinerelBatchItem = ({
  String messageId,
  String text,
  Map<String, dynamic>? nlp,
});

/// Wire names for GLiNEREL on conversations (server NLP contract, §9):
/// IDs on your `lk.chat` turns, Noa's reply IDs from the agent, and the
/// `user_nlp` batch. Pure helpers; nothing here touches LiveKit.
abstract final class GlinerelConversationWire {
  GlinerelConversationWire._();

  /// `lk.chat` stream attributes on your turn.
  static const String idAttribute = 'client_message_id';
  static const String expectedAttribute = 'nlp_expected';

  /// Participant attribute: this phone sends `user_nlp` batches, so the agent
  /// marks Noa's replies `nlp_expected`.
  static const String batchParticipantAttribute = 'nlp_batch';

  /// Agent → phone: `{"client_message_id": "<id>", "text": "<reply>"}`.
  static const String replyIdTopic = 'noa.reply_id';

  /// Phone → agent → `narrative.user_nlp`.
  static const String batchTopic = 'user_nlp';

  /// The server takes 1 to 256 items per batch.
  static const int maxBatchItems = 256;

  static final RegExp _validId = RegExp(r'^[A-Za-z0-9._:-]{1,64}$');
  static final Random _random = Random.secure();

  /// Phones send IDs only while GLiNEREL is wanted (a Dev Tools mode on,
  /// English, full on-device speech); otherwise turns go exactly as today.
  static bool get batching => CapturedSpeechNlp.isWanted;

  static bool isValidId(String? id) => id != null && _validId.hasMatch(id);

  /// A new line ID: `p:` + 32 hex characters (unique per user in practice).
  static String newId() {
    final b = StringBuffer('p:');
    for (var i = 0; i < 16; i++) {
      b.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }

  /// `lk.chat` attributes for your turn [id].
  static Map<String, String> chatAttributes(String id) => {
    idAttribute: id,
    expectedAttribute: 'true',
  };

  /// `noa.reply_id` payload → (id, text), or null when it is not one.
  static ({String id, String text})? parseReplyId(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final id = decoded['client_message_id'];
      final text = decoded['text'];
      if (id is! String || !isValidId(id) || text is! String) {
        return null;
      }
      if (text.trim().isEmpty) {
        return null;
      }
      return (id: id, text: text);
    } catch (_) {
      return null;
    }
  }

  /// `user_nlp` JSON for [items] (at most [maxBatchItems]).
  static String batchBody(List<GlinerelBatchItem> items) {
    return jsonEncode({
      'items': [
        for (final item in items)
          {'message_id': item.messageId, 'text': item.text, 'nlp': item.nlp},
      ],
    });
  }
}
