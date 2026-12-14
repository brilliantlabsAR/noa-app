import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';

void main() {
  group('normalizeAppMessageType', () {
    test('maps camelCase WS types to snake_case', () {
      expect(
        normalizeAppMessageType(RealtimeAppMessageTypes.miniappJobCamel),
        RealtimeAppMessageTypes.miniappJob,
      );
      expect(
        normalizeAppMessageType(
          RealtimeAppMessageTypes.programNodeExecutionCamel,
        ),
        RealtimeAppMessageTypes.programNodeExecution,
      );
    });

    test('preserves existing snake_case game types', () {
      expect(normalizeAppMessageType('pvc_round_result'), 'pvc_round_result');
      expect(
        normalizeAppMessageType('genesis_step_complete'),
        'genesis_step_complete',
      );
    });
  });

  group('AppMessageParser', () {
    test('parses WebSocket miniappJob envelope', () {
      final message = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.miniappJobCamel,
        RealtimePayloadKeys.category: 'miniapp',
        RealtimePayloadKeys.data: {
          'jobRequestId': '42',
          'status': 'completed',
          'programId': 'prog-1',
        },
      });

      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.miniappJob);
      expect(message.channel, AppMessageChannel.websocket);
      expect(message.flat['jobRequestId'], '42');
      expect(message.flat['programId'], 'prog-1');
    });

    test('parses FCM-style flat genesis payload', () {
      final message = AppMessageParser.parseFromFcm({
        'type': 'genesis_step_complete',
        'category': 'genesis',
        'session_id': 'abc',
        'system_response': 'Hello',
      });

      expect(message, isNotNull);
      expect(message!.type, 'genesis_step_complete');
      expect(message.channel, AppMessageChannel.fcmForeground);
      expect(message.flat['system_response'], 'Hello');
    });

    test('ignores WebSocket control messages', () {
      expect(
        AppMessageParser.parseFromWebSocket({
          RealtimePayloadKeys.type: RealtimeControlTypes.connectionReady,
        }),
        isNull,
      );
      expect(
        AppMessageParser.parseFromWebSocket({
          RealtimePayloadKeys.type: RealtimeControlTypes.pong,
        }),
        isNull,
      );
      expect(
        AppMessageParser.parseFromWebSocket({
          RealtimePayloadKeys.type: RealtimeControlTypes.error,
        }),
        isNull,
      );
    });

    test('routes type=error category=game as app message', () {
      final message = AppMessageParser.parseFromWebSocket({
        'user_id': 'a1b2c3d4e5f60718293a',
        'title': 'Action Failed',
        'body': 'An error occurred while processing your action.',
        'fcm': true,
        'silent': true,
        'type': 'error',
        'category': 'game',
        'data': {
          'jobRequestId': 2153,
          'requestType': 'game',
          'status': 'failed',
          'type': 'error',
          'category': 'game',
          'in_app_notification_id': '3096',
        },
        'realtime': true,
      });

      expect(message, isNotNull);
      expect(message!.type, 'error');
      expect(message.category, 'game');
      expect(message.channel, AppMessageChannel.websocket);
      expect(isRoutableAsyncJobErrorEnvelope(message.raw), isTrue);
    });
  });

  group('AppMessageDeduper', () {
    test('drops duplicate deliveries across channels', () {
      final deduper = AppMessageDeduper();
      final first = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.miniappJobCamel,
        RealtimePayloadKeys.category: 'miniapp',
        RealtimePayloadKeys.data: {
          'jobRequestId': '99',
          'status': 'completed',
          'programId': 'p1',
        },
      });
      final second = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.miniappJob,
        'category': 'miniapp',
        'jobRequestId': '99',
        'status': 'completed',
        'programId': 'p1',
      }, channel: AppMessageChannel.fcmForeground);

      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(deduper.shouldProcess(first!), isTrue);
      expect(deduper.shouldProcess(second!), isFalse);
    });

    test('FCM messageId does not split the key from a WS twin', () {
      final deduper = AppMessageDeduper();
      // FCM carries a transport messageId; the WS copy never does. With a
      // stable business id (in_app_notification_id) both must map to one key.
      final fcm = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'pve_start',
        'category': 'game',
        'profile_slug': 'marla',
        'in_app_notification_id': '1832',
      }, messageId: 'fcm-transport-id-123');
      final ws = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: 'pve_start',
        RealtimePayloadKeys.category: 'game',
        RealtimePayloadKeys.data: {
          'profile_slug': 'marla',
          'in_app_notification_id': '1832',
          'type': 'pve_start',
        },
      });

      expect(fcm, isNotNull);
      expect(ws, isNotNull);
      expect(deduper.shouldProcess(fcm!), isTrue);
      expect(deduper.shouldProcess(ws!), isFalse);
    });

    test('messageId still discriminates payloads without business ids', () {
      final deduper = AppMessageDeduper();
      final first = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'assistant_ping',
        'category': 'assistant',
      }, messageId: 'id-1');
      final second = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'assistant_ping',
        'category': 'assistant',
      }, messageId: 'id-2');

      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(deduper.shouldProcess(first!), isTrue);
      expect(deduper.shouldProcess(second!), isTrue);
    });

    test('friend_request keys on requestId across WS and FCM', () {
      final deduper = AppMessageDeduper();
      final ws = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: 'friend_request',
        RealtimePayloadKeys.category: 'social',
        RealtimePayloadKeys.data: {
          'type': 'friend_request',
          'requestId': 501,
          'senderId': 'user-a',
        },
      });
      final fcmTwin = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'friend_request',
        'category': 'social',
        'requestId': '501',
        'senderId': 'user-a',
      }, messageId: 'fcm-transport-9');
      final otherSender = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: 'friend_request',
        RealtimePayloadKeys.category: 'social',
        RealtimePayloadKeys.data: {
          'type': 'friend_request',
          'requestId': 502,
          'senderId': 'user-b',
        },
      });

      expect(ws, isNotNull);
      expect(fcmTwin, isNotNull);
      expect(otherSender, isNotNull);
      expect(deduper.shouldProcess(ws!), isTrue);
      expect(deduper.shouldProcess(fcmTwin!), isFalse);
      expect(deduper.shouldProcess(otherSender!), isTrue);
    });

    test('prunes oldest keys first (LRU)', () {
      final deduper = AppMessageDeduper();
      for (var i = 0; i < AppMessageDeduper.maxKeys + 5; i++) {
        final message = AppMessageParser.parseFromFcm({
          RealtimePayloadKeys.type: 'pvc_round_result',
          'category': 'game',
          'session_id': 'session-$i',
        });
        expect(message, isNotNull);
        expect(deduper.shouldProcess(message!), isTrue);
      }

      final oldest = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'pvc_round_result',
        'category': 'game',
        'session_id': 'session-0',
      });
      final newest = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'pvc_round_result',
        'category': 'game',
        'session_id': 'session-${AppMessageDeduper.maxKeys + 4}',
      });

      expect(oldest, isNotNull);
      expect(newest, isNotNull);
      expect(deduper.shouldProcess(oldest!), isTrue);
      expect(deduper.shouldProcess(newest!), isFalse);
    });

    test('genesis_step_complete with same inbox id is unique per progress', () {
      final deduper = AppMessageDeduper();
      final step1 = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'genesis_step_complete',
        'category': 'genesis',
        'in_app_notification_id': '2878',
        'onboarding_step': 0,
        'next_onboarding_step': 1,
        'state': 'answering',
        'scenario': 'Question one?',
      });
      final step2 = AppMessageParser.parseFromFcm({
        RealtimePayloadKeys.type: 'genesis_step_complete',
        'category': 'genesis',
        'in_app_notification_id': '2878',
        'onboarding_step': 1,
        'next_onboarding_step': 2,
        'state': 'answering',
        'scenario': 'Question two?',
      });
      final step1Twin = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: 'genesis_step_complete',
        RealtimePayloadKeys.category: 'genesis',
        RealtimePayloadKeys.data: {
          'type': 'genesis_step_complete',
          'in_app_notification_id': '2878',
          'onboarding_step': 0,
          'next_onboarding_step': 1,
          'state': 'answering',
          'scenario': 'Question one?',
        },
      });

      expect(step1, isNotNull);
      expect(step2, isNotNull);
      expect(step1Twin, isNotNull);
      expect(deduper.shouldProcess(step1!), isTrue);
      expect(deduper.shouldProcess(step2!), isTrue);
      expect(deduper.shouldProcess(step1Twin!), isFalse);
    });
  });
}
