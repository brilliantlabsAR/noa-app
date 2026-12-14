import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';
import 'package:noa/core/utils/unique_id.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

final _log = Logger('ProgramRunReporter');

/// What started a mini-app run. Sent as `trigger` (the enum name).
enum ProgramRunTrigger {
  /// Noa's `run_mini_app` tool.
  voice,

  /// Run from the Library card or the run popup.
  button,

  /// Run inside the editor: a test run, split out in the digest.
  editor,

  /// One inbound webhook call to a running webhook mini-app.
  webhook,
}

/// Best-effort run telemetry: posts run-start and run-end to
/// `/api/program-executions/`, so each mini-app run becomes a row the
/// server's digest can count ("ran X 3× today").
///
/// Never blocks or fails a run: posts are fire-and-forget, failures are
/// logged at `fine`, and nothing is sent while signed out. Both ends carry
/// the same `executionId` and the server upserts on it, so a lost start
/// still leaves the end as a complete row. Runs that never start (busy,
/// broken setup) are never reported: callers only call [start] once the run
/// is really under way.
class ProgramRunReporter {
  ProgramRunReporter({
    required Future<Map<String, dynamic>> Function(Map<String, dynamic> body)
    post,
    required String? Function() userId,
    DateTime Function()? now,
    String Function()? newId,
  }) : _post = post,
       _userId = userId,
       _now = now ?? DateTime.now,
       _newId = newId ?? generateUniqueId;

  final Future<Map<String, dynamic>> Function(Map<String, dynamic> body) _post;
  final String? Function() _userId;
  final DateTime Function() _now;
  final String Function() _newId;

  /// In-flight run-start posts by `executionId`. A run-end waits for its
  /// start, so a quick run can never land `running` after its end.
  final Map<String, Future<void>> _starts = {};

  /// Reports run-start. [executionId] is used when given (a webhook call's
  /// delivery id), else a new one is minted. Returns the id to hand back to
  /// [finish], or null when nothing is reported.
  String? start(
    String programId, {
    required ProgramRunTrigger trigger,
    String? executionId,
  }) {
    if (_userId() == null) {
      return null;
    }
    final given = executionId?.trim();
    final id = given == null || given.isEmpty ? _newId() : given;
    final posted = _deliver({
      'programId': programId,
      'executionId': id,
      'trigger': trigger.name,
      'status': 'running',
      'startedAt': _now().toUtc().toIso8601String(),
    });
    _starts[id] = posted;
    unawaited(posted);
    return id;
  }

  /// Reports run-end for a run [start] returned an id for. Stop (and a
  /// webhook run going idle) is `cancelled`, not an error.
  void finish(
    String? executionId,
    String programId, {
    required ProgramRunResult result,
    required ProgramRunTrigger trigger,
  }) {
    if (executionId == null) {
      return;
    }
    final String status;
    if (result.ok) {
      status = 'succeeded';
    } else if (result.isFailure) {
      status = 'failed';
    } else {
      status = 'cancelled';
    }
    final body = {
      'programId': programId,
      'executionId': executionId,
      'trigger': trigger.name,
      'status': status,
      'completedAt': _now().toUtc().toIso8601String(),
      'error': ?(status == 'failed' ? result.reason : null),
    };
    final started = _starts.remove(executionId);
    unawaited(_deliverAfter(started, body));
  }

  Future<void> _deliverAfter(
    Future<void>? started,
    Map<String, dynamic> body,
  ) async {
    if (started != null) {
      await started;
    }
    await _deliver(body);
  }

  Future<void> _deliver(Map<String, dynamic> body) async {
    try {
      await _post(body);
    } catch (e) {
      _log.fine('run report dropped (${body['status']}): $e');
    }
  }
}

final programRunReporterProvider = Provider<ProgramRunReporter>((ref) {
  final api = ref.watch(programsApiRepositoryProvider);
  return ProgramRunReporter(
    post: api.reportProgramExecution,
    userId: () => ref.read(userIdProvider),
  );
});
