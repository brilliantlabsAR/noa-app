import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

void main() {
  group('isMiniappJobFcm', () {
    test('accepts inbox type miniapp_job', () {
      expect(
        isMiniappJobFcm({'type': 'miniapp_job', 'jobRequestId': '1'}),
        isTrue,
      );
    });

    test('accepts category miniapp', () {
      expect(
        isMiniappJobFcm({'category': 'miniapp', 'jobRequestId': '1'}),
        isTrue,
      );
    });

    test('accepts requestType miniapp from vibe build push', () {
      expect(
        isMiniappJobFcm({
          'requestType': 'miniapp',
          'jobRequestId': '599',
          'programId': '94321e24df7fca79a0ab',
          'status': 'completed',
          'title': 'Miniapp is ready',
          'body': 'Your miniapp has been created.',
        }),
        isTrue,
      );
    });

    test('rejects unrelated game FCM with job id', () {
      expect(
        isMiniappJobFcm({
          'category': 'game',
          'type': 'pvc_round_result',
          'jobRequestId': '1',
          'programId': 'p1',
          'status': 'completed',
        }),
        isFalse,
      );
    });

    test('rejects inbound miniapp webhook envelopes', () {
      expect(
        isMiniappJobFcm({
          'type': 'miniapp.webhook.received',
          'category': 'miniapp',
          'data': {
            'programId': 'p1',
            'nodeId': 'n1',
            'payload': {'hello': 'world'},
          },
        }),
        isFalse,
      );
    });
  });
}
