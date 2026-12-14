import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/notifications/pending_program_fcm_cache.dart';
import 'package:noa/features/programs/utils/miniapp_pending_request_parser.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

void main() {
  group('parsePendingProgramRequestFromFcm', () {
    test('parses requestType miniapp terminal push', () {
      final req = parsePendingProgramRequestFromFcm({
        'requestType': 'miniapp',
        'jobRequestId': '599',
        'programId': 'abc123',
        'status': 'completed',
        'body': 'Your miniapp has been created.',
      });
      expect(req, isNotNull);
      expect(req!.id, '599');
      expect(req.programId, 'abc123');
      expect(req.status, 'completed');
      expect(req.isDone, isTrue);
      expect(req.error, isNull);
    });

    test('failed push uses body as the error text', () {
      final req = parsePendingProgramRequestFromFcm({
        'requestType': 'miniapp',
        'jobRequestId': '600',
        'status': 'failed',
        'body': 'Program name already exists.',
      });
      expect(req!.error, 'Program name already exists.');
    });

    test('explicit error key wins over body', () {
      final req = parsePendingProgramRequestFromFcm({
        'requestType': 'miniapp',
        'jobRequestId': '601',
        'status': 'failed',
        'body': 'Miniapp request failed',
        'error': 'Timed out',
      });
      expect(req!.error, 'Timed out');
    });
  });

  group('PendingProgramFcmCache', () {
    test('persistFromFcmData ignores non-miniapp payloads', () async {
      await PendingProgramFcmCache.persistFromFcmData({
        'type': 'game',
        'jobRequestId': '1',
      });
      expect(PendingProgramFcmCache.drainAll(), isEmpty);
    });

    // MMKV requires a device/embedder; covered by integration / manual QA.
  });

  test('isMiniappJobFcm accepts camelCase ids', () {
    expect(
      isMiniappJobFcm({
        'requestType': 'miniapp',
        'jobRequestId': '1',
        'programId': 'p',
        'status': 'pending',
      }),
      isTrue,
    );
  });
}
