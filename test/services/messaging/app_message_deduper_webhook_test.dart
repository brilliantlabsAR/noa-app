import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

AppMessage _webhook(Map<String, dynamic> payload) {
  // Same envelope as noaapi program/api/webhook_views.py (WS only, no ids).
  return AppMessageParser.parseFromWebSocket({
    'userId': '42',
    'type': RealtimeAppMessageTypes.miniappWebhookReceived,
    'category': 'miniapp',
    'data': {
      'event': RealtimeAppMessageTypes.miniappWebhookReceived,
      'webhookId': '7',
      'programId': 'prog-1',
      'nodeId': 'node-1',
      'payload': payload,
    },
  })!;
}

void main() {
  group('AppMessageDeduper — miniapp webhook', () {
    test('every webhook delivery is processed, even with the same body', () {
      final deduper = AppMessageDeduper();

      expect(deduper.shouldProcess(_webhook({'n': 1})), isTrue);
      expect(deduper.shouldProcess(_webhook({'n': 1})), isTrue);
      expect(deduper.shouldProcess(_webhook({'n': 2})), isTrue);
    });
  });
}
