import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/services/livekit_tools_service.dart';

Map<String, dynamic> _reply(ProgramRunResult? early) =>
    jsonDecode(runMiniAppReply(early)) as Map<String, dynamic>;

void main() {
  test('still running tells the agent it is running', () {
    expect(_reply(null), {'status': 'mini-app running'});
  });

  test('a failed check before the first step is reported with its reason', () {
    final reply = _reply(
      const ProgramRunResult(
        ok: false,
        reason: 'Connect your Halo first.',
        kind: ProgramRunFailureKind.bluetooth,
      ),
    );
    expect(reply['status'], 'ERROR');
    expect(reply['message'], 'Connect your Halo first.');
  });

  test('another app running is reported', () {
    final reply = _reply(const ProgramRunResult.busy());
    expect(reply['status'], 'ERROR');
    expect(reply['message'], 'Another mini-app is running.');
  });

  test('stopped and finished', () {
    expect(_reply(const ProgramRunResult.cancelled()), {'status': 'stopped'});
    expect(_reply(const ProgramRunResult.success()), {
      'status': 'mini-app finished',
    });
  });

  test('a failure with no reason still says something', () {
    final reply = _reply(
      const ProgramRunResult(ok: false, kind: ProgramRunFailureKind.execution),
    );
    expect(reply['message'], 'The mini-app could not start.');
  });
}
