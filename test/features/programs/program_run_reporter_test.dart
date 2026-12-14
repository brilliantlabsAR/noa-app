import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/services/program_run_reporter.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

void main() {
  final t0 = DateTime.utc(2026, 5, 1, 10, 0, 0);

  ProgramRunReporter reporter(
    List<Map<String, dynamic>> sent, {
    String? userId = 'u1',
    Future<Map<String, dynamic>> Function(Map<String, dynamic>)? post,
  }) {
    var ids = 0;
    return ProgramRunReporter(
      post:
          post ??
          (body) async {
            sent.add(body);
            return body;
          },
      userId: () => userId,
      now: () => t0,
      newId: () => 'run-${++ids}',
    );
  }

  test('start then finish share one executionId; no version sent', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent);

    final id = r.start('p1', trigger: ProgramRunTrigger.voice);
    r.finish(
      id,
      'p1',
      result: const ProgramRunResult.success(),
      trigger: ProgramRunTrigger.voice,
    );
    await Future<void>.delayed(Duration.zero);

    expect(id, 'run-1');
    expect(sent, [
      {
        'programId': 'p1',
        'executionId': 'run-1',
        'trigger': 'voice',
        'status': 'running',
        'startedAt': '2026-05-01T10:00:00.000Z',
      },
      {
        'programId': 'p1',
        'executionId': 'run-1',
        'trigger': 'voice',
        'status': 'succeeded',
        'completedAt': '2026-05-01T10:00:00.000Z',
      },
    ]);
  });

  test('a failed run reports failed with the reason', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent);
    final id = r.start('p2', trigger: ProgramRunTrigger.button);
    r.finish(
      id,
      'p2',
      result: const ProgramRunResult(
        ok: false,
        reason: 'Node timed out',
        kind: ProgramRunFailureKind.execution,
      ),
      trigger: ProgramRunTrigger.button,
    );
    await Future<void>.delayed(Duration.zero);

    expect(sent.last['status'], 'failed');
    expect(sent.last['error'], 'Node timed out');
  });

  test('Stop (and webhook idle) reports cancelled, with no error', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent);
    final id = r.start('p1', trigger: ProgramRunTrigger.button);
    r.finish(
      id,
      'p1',
      result: const ProgramRunResult.cancelled(reason: 'Stopped.'),
      trigger: ProgramRunTrigger.button,
    );
    await Future<void>.delayed(Duration.zero);

    expect(sent.last['status'], 'cancelled');
    expect(sent.last.containsKey('error'), isFalse);
  });

  test('editor runs are sent with trigger editor', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent);
    r.start('p1', trigger: ProgramRunTrigger.editor);
    await Future<void>.delayed(Duration.zero);
    expect(sent.single['trigger'], 'editor');
  });

  test('a webhook call uses its delivery id as executionId', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent);
    final id = r.start(
      'p1',
      trigger: ProgramRunTrigger.webhook,
      executionId: 'delivery-42',
    );
    await Future<void>.delayed(Duration.zero);
    expect(id, 'delivery-42');
    expect(sent.single['executionId'], 'delivery-42');
    expect(sent.single['trigger'], 'webhook');
  });

  test('an empty delivery id (older server) gets a minted id', () {
    final r = reporter(<Map<String, dynamic>>[]);
    final id = r.start(
      'p1',
      trigger: ProgramRunTrigger.webhook,
      executionId: '  ',
    );
    expect(id, 'run-1');
  });

  test('nothing is sent while signed out', () async {
    final sent = <Map<String, dynamic>>[];
    final r = reporter(sent, userId: null);
    final id = r.start('p1', trigger: ProgramRunTrigger.button);
    r.finish(
      id,
      'p1',
      result: const ProgramRunResult.success(),
      trigger: ProgramRunTrigger.button,
    );
    await Future<void>.delayed(Duration.zero);

    expect(id, isNull);
    expect(sent, isEmpty);
  });

  test('a failing post never reaches the caller', () async {
    final r = reporter(
      <Map<String, dynamic>>[],
      post: (_) async => throw StateError('offline'),
    );
    final id = r.start('p1', trigger: ProgramRunTrigger.editor);
    r.finish(
      id,
      'p1',
      result: const ProgramRunResult.success(),
      trigger: ProgramRunTrigger.editor,
    );
    await Future<void>.delayed(Duration.zero);
    expect(id, 'run-1');
  });

  test(
    'run-end waits for a slow run-start: never lands out of order',
    () async {
      final order = <String>[];
      final startGate = Completer<void>();
      final r = ProgramRunReporter(
        post: (body) async {
          if (body['status'] == 'running') {
            await startGate.future;
          }
          order.add(body['status'] as String);
          return body;
        },
        userId: () => 'u1',
        newId: () => 'run-1',
      );
      final id = r.start('p1', trigger: ProgramRunTrigger.webhook);
      r.finish(
        id,
        'p1',
        result: const ProgramRunResult.success(),
        trigger: ProgramRunTrigger.webhook,
      );
      await Future<void>.delayed(Duration.zero);
      expect(order, isEmpty);

      startGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(order, ['running', 'succeeded']);
    },
  );

  test('a failed start post still lets the end through', () async {
    final sent = <String>[];
    final r = ProgramRunReporter(
      post: (body) async {
        if (body['status'] == 'running') {
          throw StateError('offline');
        }
        sent.add(body['status'] as String);
        return body;
      },
      userId: () => 'u1',
      newId: () => 'run-1',
    );
    final id = r.start('p1', trigger: ProgramRunTrigger.button);
    r.finish(
      id,
      'p1',
      result: const ProgramRunResult.success(),
      trigger: ProgramRunTrigger.button,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(sent, ['succeeded']);
  });
}
