import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_received.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

Map<String, dynamic> _webhookEnvelope({
  required Map<String, dynamic> payload,
  String programId = 'prog-1',
  String nodeId = 'node-1',
  String webhookId = 'hook-1',
}) {
  return {
    'type': RealtimeAppMessageTypes.miniappWebhookReceived,
    'category': 'miniapp',
    'data': {
      'event': RealtimeAppMessageTypes.miniappWebhookReceived,
      'programId': programId,
      'nodeId': nodeId,
      'webhookId': webhookId,
      'payload': payload,
    },
  };
}

void main() {
  group('MiniappWebhookReceived.tryParse', () {
    test('preserves nested data.payload object', () {
      final raw = _webhookEnvelope(
        payload: {
          'contactId': 'contact-42',
          'action': 'created',
          'type': 'should-stay-inside-payload',
        },
      );

      final event = MiniappWebhookReceived.tryParse(raw);
      expect(event, isNotNull);
      expect(event!.programId, 'prog-1');
      expect(event.nodeId, 'node-1');
      expect(event.webhookId, 'hook-1');
      expect(event.payload['contactId'], 'contact-42');
      expect(event.payload['action'], 'created');
      expect(event.payload['type'], 'should-stay-inside-payload');
    });

    test('toNodeResult publishes payload under webhookPayload', () {
      final event = MiniappWebhookReceived(
        programId: 'p',
        nodeId: 'n',
        webhookId: 'w',
        payload: const {'hello': 'world'},
      );
      final result = event.toNodeResult();
      expect(result['webhookPayload'], {'hello': 'world'});
      expect(result['payload'], {'hello': 'world'});
      expect(result['webhookId'], 'w');
    });

    test('returns null for unrelated envelopes', () {
      expect(
        MiniappWebhookReceived.tryParse({
          'type': 'miniapp_job',
          'category': 'miniapp',
          'data': {'programId': 'p', 'nodeId': 'n'},
        }),
        isNull,
      );
    });
  });

  group('webhook vs miniapp job', () {
    test('webhook envelope is not classified as a miniapp job', () {
      final raw = _webhookEnvelope(payload: const {'x': 1});
      expect(isMiniappJobFcm(raw), isFalse);

      final message = AppMessageParser.parseFromWebSocket(raw);
      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.miniappWebhookReceived);
    });

    test('flattening does not steal nested payload for the parser', () {
      final raw = _webhookEnvelope(payload: const {'nested': true, 'count': 2});
      flattenNotificationFcmData(raw);
      final event = MiniappWebhookReceived.tryParse(raw);
      expect(event!.payload['nested'], isTrue);
      expect(event.payload['count'], 2);
    });
  });
}
