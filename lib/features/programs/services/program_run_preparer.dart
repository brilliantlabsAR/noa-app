import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/catalog/graph_validation_issue.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/providers/unsaved_changes_provider.dart';
import 'package:noa/features/programs/services/graph_auto_wire_service.dart';
import 'package:noa/features/programs/services/program_run_reporter.dart';
import 'package:noa/features/programs/services/halo_step_needs.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('ProgramRunPreparer');

/// Shared pre-run pipeline: flush saves, auto-wire, validate, execute.
class ProgramRunPreparer {
  ProgramRunPreparer(this._ref);

  final Ref _ref;

  String? _programName(String programId) {
    return _ref.read(programByIdProvider(programId))?.name;
  }

  /// Prepare graph (flush, optional sync, auto-wire) without executing.
  Future<List<GraphValidationIssue>> prepareGraph(
    String programId, {
    bool syncFromRemote = false,
  }) async {
    await _flushPendingSaves(programId);

    if (syncFromRemote) {
      final hasUnsaved = _ref
          .read(unsavedChangesNotifierProvider)
          .hasUnsavedChangesForProgram(programId);
      if (!hasUnsaved) {
        try {
          await _ref
              .read(programNodesNotifierProvider.notifier)
              .syncFromRemote(programId);
          await Future.delayed(const Duration(milliseconds: 50));
        } catch (e) {
          _log.warning('syncFromRemote before run failed: $e');
        }
      } else {
        _log.info(
          'Skipping syncFromRemote — unsaved local changes for $programId',
        );
      }
    }

    // In memory only: running an app never rewrites the saved app.
    _ref
        .read(graphAutoWireServiceProvider)
        .autoWireProgram(programId, persist: false);

    final graph = _ref.read(simpleGraphProvider(programId));
    return SimpleProgramExecutor.validateGraphIssues(graph);
  }

  /// Full prepare + execute. Returns structured [ProgramRunResult].
  Future<ProgramRunResult> runFull(
    String programId, {
    bool syncFromRemote = false,
    bool showValidationNotification = true,
    bool skipPrepare = false,
    ProgramRunTrigger trigger = ProgramRunTrigger.button,
  }) async {
    if (_rejectIfAnotherRunActive(programId)) {
      return const ProgramRunResult.busy();
    }
    // A voice or card run reads the graph with nothing watching it: hold the
    // auto-disposed notifier for the whole run so it is not torn down (with
    // its in-memory wiring) between the prepare and execute steps.
    final graphHold = _ref.listen(simpleGraphProvider(programId), (_, _) {});
    try {
      final status = _ref.read(programRunStatusProvider.notifier);
      final runId = status.preparing(programId);

      if (!skipPrepare) {
        final issues = await prepareGraph(
          programId,
          syncFromRemote: syncFromRemote,
        );
        if (issues.isNotEmpty) {
          final first = issues.first;
          final result = ProgramRunResult(
            ok: false,
            reason: first.displayMessage,
            nodeId: first.nodeId.isEmpty ? null : first.nodeId,
            kind: ProgramRunFailureKind.validation,
          );
          status.finished(runId, result);
          if (showValidationNotification) {
            LocalNotification.showError(
              result.displayMessage(programName: _programName(programId)),
              duration: const Duration(seconds: 5),
            );
          }
          return result;
        }
      }

      // Awaited so the hold lasts until the run ends, not until it starts.
      return await executeFull(
        programId,
        showErrorNotification: showValidationNotification,
        runId: runId,
        trigger: trigger,
      );
    } finally {
      graphHold.close();
    }
  }

  /// One run at a time, counting the preparing phase (sync + auto-wire) too,
  /// so a double tap or a voice command can't start a second copy.
  bool _rejectIfAnotherRunActive(String programId) {
    if (_ref
        .read(simpleProgramExecutorProvider)
        .rejectWhileAnotherRunActive(programId)) {
      return true;
    }
    if (!_ref.read(programRunStatusProvider.notifier).hasActiveRun) {
      return false;
    }
    _log.warning('[RUN_POPUP] Rejected $programId — another run is preparing.');
    LocalNotification.showError('Another mini-app is running. Stop it first.');
    return true;
  }

  /// Runs [programId] after [prepareGraph] (or when graph is already prepared).
  ///
  /// Records the run in [programRunStatusProvider]. Stop and "another mini-app
  /// is running" are not errors: no error toast, [ProgramRunResult.isFailure]
  /// is false.
  ///
  /// [runId] comes from [runFull]; without it (the editor) a new run starts.
  /// [trigger] is what started the run, for the run report.
  Future<ProgramRunResult> executeFull(
    String programId, {
    bool showErrorNotification = true,
    int? runId,
    ProgramRunTrigger trigger = ProgramRunTrigger.button,
  }) async {
    final status = _ref.read(programRunStatusProvider.notifier);
    final executor = _ref.read(simpleProgramExecutorProvider);
    if (runId == null) {
      if (_rejectIfAnotherRunActive(programId)) {
        return const ProgramRunResult.busy();
      }
      runId = status.preparing(programId);
    } else if (!status.isCurrent(runId)) {
      // Stopped while preparing.
      return const ProgramRunResult.cancelled(reason: 'Stopped.');
    }

    final bt = _bluetoothPreflightResult(programId);
    if (!bt.ok) {
      status.finished(runId, bt);
      if (showErrorNotification) {
        LocalNotification.showError(
          bt.displayMessage(programName: _programName(programId)),
          duration: const Duration(seconds: 4),
        );
      }
      return bt;
    }

    status.running(runId);
    final result = await _runWholeProgram(executor, programId, trigger);
    status.finished(runId, result);

    if (showErrorNotification) {
      if (result.isFailure) {
        LocalNotification.showError(
          result.displayMessage(programName: _programName(programId)),
          duration: const Duration(seconds: 4),
        );
      } else if (result.reason == _webhookIdleReason) {
        LocalNotification.showInfo(
          result.displayMessage(programName: _programName(programId)),
        );
      }
    }
    return result;
  }

  static final _webhookIdleReason =
      'Stopped: no webhook for '
      '${SimpleProgramExecutor.webhookIdleTimeout.inMinutes} min.';

  Future<ProgramRunResult> _runWholeProgram(
    SimpleProgramExecutor executor,
    String programId,
    ProgramRunTrigger trigger,
  ) async {
    try {
      final end = await executor.run(programId, trigger: trigger);
      return switch (end) {
        SimpleRunEnd.completed => const ProgramRunResult.success(),
        SimpleRunEnd.cancelled => const ProgramRunResult.cancelled(
          reason: 'Stopped.',
        ),
        SimpleRunEnd.webhookIdle => ProgramRunResult.cancelled(
          reason: _webhookIdleReason,
        ),
        SimpleRunEnd.busy => const ProgramRunResult.busy(),
      };
    } on GraphValidationFailedException catch (e) {
      _log.warning('executeFull invalid graph: $e');
      return ProgramRunResult(
        ok: false,
        reason: e.issue.displayMessage,
        nodeId: e.issue.nodeId.isEmpty ? null : e.issue.nodeId,
        kind: ProgramRunFailureKind.validation,
      );
    } on NodeExecutionFailedException catch (e) {
      _log.warning('executeFull failed: $e');
      return ProgramRunResult(
        ok: false,
        reason: e.message,
        nodeId: e.nodeId,
        kind: e.kind,
      );
    } catch (e) {
      _log.warning('executeFull failed: $e');
      return ProgramRunResult(
        ok: false,
        reason: e.toString(),
        kind: ProgramRunFailureKind.execution,
      );
    }
  }

  Future<ProgramRunResult> runThroughNode(
    String programId,
    String startNodeId, {
    bool syncFromRemote = false,
  }) async {
    await _flushPendingSaves(programId);

    if (syncFromRemote) {
      final hasUnsaved = _ref
          .read(unsavedChangesNotifierProvider)
          .hasUnsavedChangesForProgram(programId);
      if (!hasUnsaved) {
        try {
          await _ref
              .read(programNodesNotifierProvider.notifier)
              .syncFromRemote(programId);
          await Future.delayed(const Duration(milliseconds: 50));
        } catch (e) {
          _log.warning('syncFromRemote before runThroughNode failed: $e');
        }
      }
    }

    // In memory only: running an app never rewrites the saved app.
    _ref
        .read(graphAutoWireServiceProvider)
        .autoWireProgram(programId, persist: false);

    final bt = _bluetoothPreflightResult(programId);
    if (!bt.ok) {
      LocalNotification.showError(
        bt.displayMessage(programName: _programName(programId)),
        duration: const Duration(seconds: 4),
      );
      return bt;
    }

    final executor = _ref.read(simpleProgramExecutorProvider);
    try {
      final end = await executor.runFromNode(programId, startNodeId);
      return switch (end) {
        SimpleRunEnd.completed => const ProgramRunResult.success(),
        SimpleRunEnd.cancelled || SimpleRunEnd.webhookIdle =>
          const ProgramRunResult.cancelled(reason: 'Stopped.'),
        SimpleRunEnd.busy => const ProgramRunResult.busy(),
      };
    } on NodeExecutionFailedException catch (e) {
      _log.warning('runThroughNode failed: $e');
      final result = ProgramRunResult(
        ok: false,
        reason: e.message,
        nodeId: e.nodeId,
        kind: e.kind,
      );
      LocalNotification.showError(
        result.displayMessage(programName: _programName(programId)),
        duration: const Duration(seconds: 4),
      );
      return result;
    } catch (e) {
      _log.warning('runThroughNode failed: $e');
      final result = ProgramRunResult(
        ok: false,
        reason: e.toString(),
        nodeId: startNodeId,
        kind: ProgramRunFailureKind.execution,
      );
      LocalNotification.showError(
        result.displayMessage(programName: _programName(programId)),
        duration: const Duration(seconds: 4),
      );
      return result;
    }
  }

  Future<void> _flushPendingSaves(String programId) async {
    // Guided editor persists via [simpleGraphProvider] + [programNodesNotifier].
    // Repair legacy type ids (e.g. transcribe → stt) before run.
    try {
      _ref
          .read(simpleGraphNotifierProvider(programId).notifier)
          .repairLegacyNodeTypes();
    } catch (e) {
      _log.warning('repairLegacyNodeTypes before run failed: $e');
    }
  }

  /// Stops a run only for steps that need Halo hardware (Take Photo, Motion
  /// Sensor). Record Audio and Show on Glasses fall back to the phone.
  ProgramRunResult _bluetoothPreflightResult(String programId) {
    final graph = _ref.read(simpleGraphProvider(programId));
    final byId = graph.byId;
    final haloStep = HaloStepNeeds.firstHaloOnlyStep(
      graph.topologicalOrder.map((id) => byId[id]).nonNulls,
    );
    if (haloStep == null) {
      return const ProgramRunResult.success();
    }
    final bluetooth = _ref.read(bluetoothControllerProvider);
    if (bluetooth.connectionState == BluetoothConnectionState.connected) {
      return const ProgramRunResult.success();
    }
    return ProgramRunResult(
      ok: false,
      reason: HaloStepNeeds.connectMessage(haloStep),
      nodeId: haloStep.id,
      kind: ProgramRunFailureKind.bluetooth,
    );
  }
}

final programRunPreparerProvider = Provider<ProgramRunPreparer>((ref) {
  return ProgramRunPreparer(ref);
});
