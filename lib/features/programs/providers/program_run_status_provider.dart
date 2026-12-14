import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

/// Where the latest whole-program run is.
enum ProgramRunPhase {
  /// Syncing / auto-wiring / validating before any step runs.
  preparing,

  /// Steps are executing (see `simpleExecutionStateNotifierProvider` for the
  /// current step).
  running,

  /// Ended — [ProgramRunStatus.result] says how.
  finished,
}

/// The latest whole-program run, whether started by tap, voice or the editor.
///
/// Written only by `ProgramRunPreparer` (and Stop) so every trigger reports
/// the same way. Every run gets its own [runId]; a write for an older run is
/// ignored, so a stopped run that is still unwinding can't overwrite the next.
class ProgramRunStatus {
  const ProgramRunStatus({
    required this.runId,
    required this.programId,
    required this.phase,
    required this.startedAt,
    this.result,
    this.finishedAt,
  });

  final int runId;
  final String programId;
  final ProgramRunPhase phase;
  final DateTime startedAt;

  /// Set when [phase] is [ProgramRunPhase.finished].
  final ProgramRunResult? result;
  final DateTime? finishedAt;

  bool get isActive => phase != ProgramRunPhase.finished;
}

class ProgramRunStatusNotifier extends Notifier<ProgramRunStatus?> {
  static final _log = Logger('ProgramRunStatus');

  var _nextRunId = 0;

  @override
  ProgramRunStatus? build() => null;

  /// True while any run is preparing or running.
  bool get hasActiveRun => state?.isActive ?? false;

  /// True while [runId] is the current run and has not ended.
  bool isCurrent(int runId) {
    final current = state;
    return current != null && current.runId == runId && current.isActive;
  }

  /// Starts a new run in [ProgramRunPhase.preparing]. Returns its id.
  int preparing(String programId) {
    final runId = ++_nextRunId;
    state = ProgramRunStatus(
      runId: runId,
      programId: programId,
      phase: ProgramRunPhase.preparing,
      startedAt: DateTime.now(),
    );
    _logState('preparing');
    return runId;
  }

  /// Steps start for [runId]. Keeps the preparing start time.
  void running(int runId) {
    final current = state;
    if (current == null || !isCurrent(runId)) {
      _log.info('[RUN_POPUP] running ignored run=$runId (not current)');
      return;
    }
    state = ProgramRunStatus(
      runId: runId,
      programId: current.programId,
      phase: ProgramRunPhase.running,
      startedAt: current.startedAt,
    );
    _logState('running');
  }

  /// Ends [runId]. Ignored when a newer run owns the status, or when this run
  /// already ended (e.g. Stop marked it before its steps unwound).
  void finished(int runId, ProgramRunResult result) {
    final current = state;
    if (current == null || !isCurrent(runId)) {
      _log.info(
        '[RUN_POPUP] finished ignored run=$runId kind=${result.kind.name} '
        '(not current)',
      );
      return;
    }
    state = ProgramRunStatus(
      runId: runId,
      programId: current.programId,
      phase: ProgramRunPhase.finished,
      startedAt: current.startedAt,
      result: result,
      finishedAt: DateTime.now(),
    );
    _logState('finished');
  }

  /// Stop tapped: the run ends now for the UI, even if its current step is
  /// still unwinding. Its own late [finished] is then ignored.
  void stopRequested() {
    final current = state;
    if (current == null || !current.isActive) {
      return;
    }
    finished(
      current.runId,
      const ProgramRunResult.cancelled(reason: 'Stopped.'),
    );
  }

  void _logState(String event) {
    final s = state;
    if (s == null) {
      return;
    }
    final prog = s.programId.length > 8
        ? s.programId.substring(s.programId.length - 8)
        : s.programId;
    final end = s.result == null
        ? ''
        : ' ok=${s.result!.ok} kind=${s.result!.kind.name}';
    _log.info('[RUN_POPUP] $event prog=$prog run=${s.runId}$end');
  }
}

final programRunStatusProvider =
    NotifierProvider<ProgramRunStatusNotifier, ProgramRunStatus?>(
      ProgramRunStatusNotifier.new,
    );
