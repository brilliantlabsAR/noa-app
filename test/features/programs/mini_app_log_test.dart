import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';

void main() {
  group('MiniAppLog.summarizeResult', () {
    test('summarizes text output by length', () {
      expect(
        MiniAppLog.summarizeResult({'data': 'Hello world'}),
        'ok text=11c',
      );
    });

    test('summarizes image bytes', () {
      final jpeg = Uint8List.fromList(List<int>.filled(2048, 0));
      // Valid JPEG magic bytes so it is recognised as image data.
      jpeg[0] = 0xFF;
      jpeg[1] = 0xD8;
      jpeg[2] = 0xFF;
      expect(
        MiniAppLog.summarizeResult({'imageBytes': jpeg}),
        'ok image=2.0KB',
      );
    });

    test('summarizes errors without dumping payload', () {
      expect(
        MiniAppLog.summarizeResult({'success': false, 'error': 'timeout'}),
        'err=timeout',
      );
    });
  });

  group('MiniAppLog.runSummary', () {
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> subscription;

    setUp(() {
      records = [];
      subscription = Logger('MiniApp').onRecord.listen(records.add);
    });

    tearDown(() async {
      await subscription.cancel();
    });

    test('tallies total, worked, ok, fail, and pending', () {
      MiniAppLog.runStart('program-abc', nodes: 4);
      MiniAppLog.nodeResult(
        index: 0,
        total: 4,
        type: 'tts',
        nodeId: 'node-1',
        result: {'data': 'hello'},
      );
      MiniAppLog.nodeResult(
        index: 1,
        total: 4,
        type: 'saveFile',
        nodeId: 'node-2',
        result: {'success': false, 'error': 'no data'},
      );
      MiniAppLog.nodeResult(
        index: 2,
        total: 4,
        type: 'play_media',
        nodeId: 'node-3',
        result: {'status': 'warning', 'message': 'empty'},
      );
      MiniAppLog.nodeFail(
        index: 3,
        total: 4,
        type: 'stt',
        nodeId: 'node-4',
        error: 'mic timeout',
      );
      MiniAppLog.runSummary('program-abc', ms: 1200, reason: 'complete');

      final summary = records
          .map((r) => r.message)
          .firstWhere((m) => m.startsWith('SUMMARY'));

      expect(summary, contains('total=4'));
      expect(summary, contains('worked=2'));
      expect(summary, contains('ok=1'));
      expect(summary, contains('warn=1'));
      expect(summary, contains('fail=2'));
      expect(summary, contains('1200ms'));
      expect(summary, contains('complete'));
    });

    test('reports pending when run stops early', () {
      MiniAppLog.runStart('program-xyz', nodes: 5);
      MiniAppLog.nodeResult(
        index: 0,
        total: 5,
        type: 'camera',
        nodeId: 'node-a',
        result: {'imageBytes': Uint8List(10)},
      );
      MiniAppLog.runSummary('program-xyz', reason: 'stopped');

      final summary = records
          .map((r) => r.message)
          .firstWhere((m) => m.startsWith('SUMMARY'));

      expect(summary, contains('total=5'));
      expect(summary, contains('worked=1'));
      expect(summary, contains('pending=4'));
      expect(summary, contains('stopped'));
    });
  });

  group('MiniAppLog.dump', () {
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> subscription;

    setUp(() {
      records = [];
      subscription = Logger('MiniApp').onRecord.listen(records.add);
    });

    tearDown(() async {
      await subscription.cancel();
    });

    test('truncates base64 imageBytes in dump output', () {
      final base64 = 'Z' * 10000;
      MiniAppLog.dump('CLOUD recv', {
        'output': {'imageBytes': base64, 'mimeType': 'image/jpeg'},
      });

      final dump = records
          .map((r) => r.message)
          .firstWhere((m) => m.startsWith('DUMP'));

      expect(dump, contains('imageBytes'));
      expect(dump, contains('len=10000'));
      expect(dump, contains('mimeType'));
      expect(dump.length, lessThan(500));
      expect(dump, isNot(contains('ZZZZZZZZ')));
    });
  });
}
