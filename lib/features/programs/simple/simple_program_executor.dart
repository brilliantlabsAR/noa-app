import 'dart:async';
import 'dart:convert';
import 'dart:io' show InternetAddress;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/api/plain_dio.dart';
import 'package:noa/core/api/repositories/program_cloud_audio_repository.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/core/utils/audio_resampler.dart';
import 'package:noa/core/utils/location.dart';
import 'package:noa/core/utils/phone_call_audio_gate.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/core/utils/quota_api_error.dart';
import 'package:noa/core/utils/subscription_access.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/catalog/graph_validation_issue.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/constants/node_save_as_defaults.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_handler.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_received.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/teleprompter/teleprompter_session.dart';
import 'package:noa/features/programs/services/captions/live_captions_session.dart';
import 'package:noa/features/programs/services/halo_step_needs.dart';
import 'package:noa/features/programs/services/program_run_reporter.dart';
import 'package:noa/features/programs/utils/mini_app_http_guard.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/simple/constants/cloud_upload_limits.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/utils/cloud_execute_context.dart';
import 'package:noa/features/programs/utils/graph_auto_wire_live_result.dart';
import 'package:noa/features/programs/utils/mini_app_halo_result_pref.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';
import 'package:noa/features/programs/utils/miniapp_cloud_audio_fallback.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';
import 'package:noa/features/programs/utils/transcribed_audio.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';
import 'package:noa/services/node_exec_service.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/voice_policy.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

import 'execution_cancel_provider.dart';
import 'executors/index.dart';
import 'simple_execution_results_provider.dart';
import 'simple_execution_state_provider.dart';
import 'simple_graph.dart';
import 'simple_graph_provider.dart';
import 'utils/node_result_media.dart';
import 'utils/slot_ownership.dart';

part 'program_executor/executor_context.dart';
part 'program_executor/executor_failures.dart';
part 'program_executor/executor_teleprompter.dart';
part 'program_executor/executor_http.dart';
part 'program_executor/executor_live_captions.dart';
part 'program_executor/executor_play_media.dart';
part 'program_executor/executor_routing.dart';
part 'program_executor/executor_session.dart';
part 'program_executor/executor_speech.dart';
part 'program_executor/executor_templates.dart';
part 'program_executor/executor_wiring.dart';

final _log = Logger('SimpleProgramExecutor');

/// Thrown when the user taps Stop mid-execution.
class _ExecutionCancelledException implements Exception {
  @override
  String toString() => 'Execution cancelled by user';
}

/// No inbound webhook within [SimpleProgramExecutor.webhookIdleTimeout].
/// Unwinds like a Stop so standby / charging sleep / conversation are freed.
class _WebhookIdleException extends _ExecutionCancelledException {
  @override
  String toString() => 'No webhook received — mini-app stopped';
}

/// How [SimpleProgramExecutor.run] / [SimpleProgramExecutor.runFromNode]
/// ended when no step failed (a failed step throws
/// [NodeExecutionFailedException]; an invalid graph throws
/// [GraphValidationFailedException]).
enum SimpleRunEnd {
  completed,

  /// User tapped Stop (or Halo dropped mid-run).
  cancelled,

  /// Webhook-trigger run with no webhook for
  /// [SimpleProgramExecutor.webhookIdleTimeout].
  webhookIdle,

  /// Refused: another mini-app was already running. Nothing ran.
  busy,
}

/// Thrown by [SimpleProgramExecutor.run] when the graph fails validation.
/// Nothing ran.
class GraphValidationFailedException implements Exception {
  GraphValidationFailedException(this.issue);

  final GraphValidationIssue issue;

  @override
  String toString() => issue.displayMessage;
}

/// Thrown when a node returns a hard failure (`status: error`) or throws.
///
/// Carries [nodeId] so the guided editor can highlight the failed step.
class NodeExecutionFailedException implements Exception {
  NodeExecutionFailedException({
    required this.nodeId,
    required this.message,
    this.kind = ProgramRunFailureKind.execution,
  });

  final String nodeId;
  final String message;
  final ProgramRunFailureKind kind;

  @override
  String toString() => message;
}

/// Lightweight cooperative cancel token.
/// Call [cancel()] to signal cancellation; every await site checks [isCancelled]
/// or races against [asFuture] to stop immediately.
class _CancelToken {
  var isCancelled = false;

  /// Whole-program runs report each inbound webhook call as its own run;
  /// partial editor runs ([SimpleProgramExecutor.runFromNode]) do not.
  var reportsWebhookCalls = false;

  /// Run-report id of the webhook call being handled, from its arrival to the
  /// end of its pass; null while waiting for the next call.
  String? webhookCallId;

  /// Webhook calls handled in this run, and when the last one started
  /// ([SimpleProgramExecutor.maxWebhookCallsPerRun],
  /// [SimpleProgramExecutor.minWebhookCallGap]).
  int webhookCalls = 0;
  DateTime? lastWebhookCallAt;
  final _completer = Completer<void>();

  /// A future that completes when this token is cancelled.
  Future<void> get asFuture => _completer.future;

  void cancel() {
    if (!isCancelled) {
      isCancelled = true;
      if (!_completer.isCompleted) {
        _completer.complete();
      }
    }
  }

  void throwIfCancelled() {
    if (isCancelled) throw _ExecutionCancelledException();
  }
}

/// Helper for Future.any() races: carries either a result or a cancel signal.
class _RaceResult<T> {
  final T? value;
  final bool cancelled;
  _RaceResult({this.value, this.cancelled = false});
}

final simpleProgramExecutorProvider = Provider<SimpleProgramExecutor>((ref) {
  final exec = ref.read(nodeExecServiceProvider);
  final deviceExecutor = ref.read(simpleDeviceExecutorProvider);
  final dataProcessor = ref.read(simpleDataProcessorProvider);
  return SimpleProgramExecutor(ref, exec, deviceExecutor, dataProcessor);
});

class SimpleProgramExecutor {
  final Ref ref;
  final NodeExecService _exec;
  final SimpleDeviceExecutor _deviceExecutor;
  final SimpleDataProcessor _dataProcessor;

  // Store execution results by node ID for wired connections
  final Map<String, dynamic> _executionResults = {};

  // Store variables from 'Save As' configurations
  final Map<String, dynamic> _globalContext = {};

  /// Per node id: the exact `{{…}}` placeholders [_applyTemplates] could not
  /// fill, so the cloud call drops only those (not braces inside a value).
  final Map<String, Set<String>> _unresolvedTemplates = {};

  /// Recordings Speech to Text turned into text this run; Noa AI does not
  /// attach them again unless the user picked that recording as its audio.
  final TranscribedAudio _transcribedAudio = TranscribedAudio();

  /// A webhook-trigger run ends after this long with no inbound webhook.
  static const webhookIdleTimeout = Duration(minutes: 10);

  /// A webhook sender can't drive the camera, mic or cloud steps without
  /// limit: calls are at least this far apart, and a run ends after this many.
  static const minWebhookCallGap = Duration(seconds: 2);
  static const maxWebhookCallsPerRun = 200;

  /// Active cancellation token for the currently running execution.
  /// Null when no execution is in progress.
  _CancelToken? _cancelToken;

  SimpleProgramExecutor(
    this.ref,
    this._exec,
    this._deviceExecutor,
    this._dataProcessor,
  );

  /// Drops in-memory run maps — used when leaving the guided editor.
  void clearSession() {
    _executionResults.clear();
    _globalContext.clear();
    _transcribedAudio.clear();
  }

  /// Called when the user taps Stop. Signals both the async token (for node-level
  /// cancellation) and the shared [executionCancelledProvider] flag (for the
  /// display-chunk ticker loop in SimpleDeviceExecutor).
  void cancelExecution() {
    final programId =
        ref.read(simpleExecutionStateNotifierProvider).programId ?? '?';
    MiniAppLog.runStop(programId);
    _cancelToken?.cancel();
    // The popup and cards show "Stopped" now, not when the step unwinds.
    ref.read(programRunStatusProvider.notifier).stopRequested();
    // Flip the shared cancel flag so the device display loop breaks quickly.
    ref.read(executionCancelledProvider.notifier).cancel();
    // Stop in-flight TTS so overlay release does not race active playback.
    ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    _log.fine('[Cancel] Execution cancel requested — token signalled.');
  }

  /// True while a run is in progress and has not been stopped. A stopped run
  /// that is still unwinding does not count; its late results are dropped via
  /// its own token.
  bool get isRunActive {
    final active = _cancelToken;
    return active != null && !active.isCancelled;
  }

  /// One run at a time. Logs + toasts and returns true when [programId] must
  /// not start because another run is active.
  bool rejectWhileAnotherRunActive(String programId) {
    if (!isRunActive) {
      return false;
    }
    _log.warning('[Run] Rejected $programId — another mini-app is running.');
    LocalNotification.showError('Another mini-app is running. Stop it first.');
    return true;
  }

  /// Returns true while a Stop has been requested and the async chain is
  /// still unwinding. Device executors can poll this to exit long delays.
  bool get isCurrentlyCancelled => _cancelToken?.isCancelled ?? false;

  /// Runs [programId]. [trigger] is what started it, for the run report.
  Future<SimpleRunEnd> run(
    String programId, {
    ProgramRunTrigger trigger = ProgramRunTrigger.button,
  }) async {
    if (rejectWhileAnotherRunActive(programId)) {
      return SimpleRunEnd.busy;
    }
    // Create a fresh cancel token for this run and reset the cancel flag.
    final token = _CancelToken();
    _cancelToken = token;
    ref.read(executionCancelledProvider.notifier).reset();

    // Clear previous results and context
    ref.read(simpleExecutionResultsProvider.notifier).clearAll();
    _executionResults.clear();
    _globalContext.clear();
    _transcribedAudio.clear();

    final graph = ref.read(simpleGraphProvider(programId));
    final order = graph.topologicalOrder;
    final userId = ref.read(userIdProvider) ?? 'anonymous';

    final quotaBlockedNode = _quotaBlockedCloudAiNode(order, graph);
    if (quotaBlockedNode != null) {
      _cancelToken = null;
      unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true));
      throw NodeExecutionFailedException(
        nodeId: quotaBlockedNode.id,
        message: _quotaReachedMessage,
      );
    }

    // ── Graph-level validation BEFORE any execution ────────────────────────
    // Catches unsatisfied required node inputs (e.g. aiImageEdit with no
    // image source) before wasting a device interrupt or a cloud call.
    final issues = validateGraphIssues(graph);
    if (issues.isNotEmpty) {
      final first = issues.first;
      _log.severe('[Validate] Graph validation failed: ${first.fullMessage}');
      // Token was set above; release it so the next run is not refused.
      _cancelToken = null;
      throw GraphValidationFailedException(first);
    }

    var summaryReason = 'complete';
    var end = SimpleRunEnd.completed;
    final runStartedAt = DateTime.now();

    // Only past every refusal above does the run count as started. A webhook
    // mini-app reports each inbound call instead (see
    // [_waitForWebhookTrigger]); its waiting session is not a run.
    final reporter = ref.read(programRunReporterProvider);
    token.reportsWebhookCalls = true;
    ProgramRunResult? failure;
    MiniAppLog.runPlan(programId: programId, steps: _planSteps(graph, order));
    MiniAppLog.runStart(programId, nodes: order.length);

    // Signal to LK controller (and any other listeners) that a mini-app is now
    // running. This causes _interruptConversingForOverlay() to fire, switching
    // the Halo from speechLayout to textLayout and silencing the agent while
    // the program owns the display. completeExecution() in the finally block
    // triggers resumeNoaPipelineAfterOverlay() (mode-routed resume) when done.
    ref
        .read(simpleExecutionStateNotifierProvider.notifier)
        .startExecution(programId);

    await _showProgramRunningOnHalo(programId);

    // Reported here, right before the try, so every start has its finish.
    // Stopped during the Halo "running" screen: nothing ran, nothing sent.
    final sessionReportId =
        token.isCancelled || _webhookTriggerIndex(order, graph) >= 0
        ? null
        : reporter.start(programId, trigger: trigger);
    try {
      var passStartIndex = 0;
      while (true) {
        token.throwIfCancelled();
        // Newest image (cloud step or camera photo) and newest text this pass,
        // for "Show result on Halo".
        Uint8List? haloResultImage;
        String? haloResultText;
        for (
          var nodeIndex = passStartIndex;
          nodeIndex < order.length;
          nodeIndex++
        ) {
          final id = order[nodeIndex];
          // ── Stop check between nodes ──────────────────────────────────────────
          token.throwIfCancelled();

          final node = graph.byId[id];
          if (node == null) {
            _log.warning('Node $id not found in graph, skipping');
            MiniAppLog.nodeSkipped(
              index: nodeIndex,
              total: order.length,
              nodeId: id,
            );
            continue;
          }

          MiniAppLog.nodeStart(
            index: nodeIndex,
            total: order.length,
            type: node.type,
            nodeId: node.id,
          );
          final nodeStartedAt = DateTime.now();

          // Set the currently running node for UI feedback
          ref
              .read(simpleExecutionStateNotifierProvider.notifier)
              .setCurrentNode(node.id);

          try {
            // Resolve wired inputs from previous execution results using persistent context
            final nodeWithWiredInputs = await _resolveWiredInputs(
              node,
              graph,
              _executionResults,
              _globalContext,
            );

            // Apply {{template}} expressions across all string config fields
            final nodeResolved = _applyTemplates(
              _rescueApiTextSlots(nodeWithWiredInputs, graph, _globalContext),
              graph,
              _executionResults,
              _globalContext,
            );

            _validateNodeExecution(nodeResolved, _globalContext);

            // Inject upstream context variables respecting per-variable send toggles.
            // Any node can opt variables in/out via config['contextVarsSend'].
            _applyContextVarsSend(
              nodeResolved,
              graph,
              _executionResults,
              _globalContext,
            );

            MiniAppLog.nodeInputs(
              index: nodeIndex,
              total: order.length,
              type: nodeResolved.type,
              nodeId: nodeResolved.id,
              slots: _describeNodeInputs(nodeResolved, _globalContext),
            );

            final result = await _routeExecution(
              nodeResolved,
              _globalContext,
              programId,
              userId,
              token,
            );

            // Soft maps with status=error must fail the run so the UI can
            // highlight the step (e.g. STT Whisper failure).
            _throwIfNodeResultError(nodeResolved, result);
            // A node that ignores cancel can return after Stop; a newer run
            // may already own the shared maps.
            token.throwIfCancelled();

            // Store result for future wired connections
            _executionResults[id] = result;
            final haloResult = haloResultOf(node, result);
            haloResultImage = haloResult.image ?? haloResultImage;
            haloResultText = haloResult.text ?? haloResultText;

            ref
                .read(simpleExecutionResultsProvider.notifier)
                .updateResult(id, _resultForUi(result));
            _pruneConsumedBinaryResults(id, order, graph);

            _publishNodeResultToContext(node, result, _globalContext);

            MiniAppLog.nodeResult(
              index: nodeIndex,
              total: order.length,
              type: node.type,
              nodeId: node.id,
              result: result,
              ms: DateTime.now().difference(nodeStartedAt).inMilliseconds,
            );
          } catch (e) {
            if (e is _ExecutionCancelledException) {
              rethrow; // propagate cancel up to the outer try/finally
            }
            MiniAppLog.nodeFail(
              index: nodeIndex,
              total: order.length,
              type: node.type,
              nodeId: node.id,
              error: e,
            );
            _log.severe('Node ${node.id} execution failed: $e');

            // Handle error based on node configuration
            final onError =
                node.config[NodeFieldKeys.onError]?.toString() ??
                NodeConfigValues.errorPolicyThrow;
            switch (onError) {
              case NodeConfigValues.errorPolicyContinue:
                _log.fine(
                  'Continuing execution despite error in node ${node.id}',
                );
                continue;
              case NodeConfigValues.errorPolicyStop:
                MiniAppLog.runFail(programId, nodeId: node.id, error: e);
                summaryReason = 'stopped';
                final stopMessage = e is NodeExecutionFailedException
                    ? e.message
                    : _humanizeNodeFailure(node, e);
                throw NodeExecutionFailedException(
                  nodeId: node.id,
                  message: stopMessage,
                  kind: e is NodeExecutionFailedException
                      ? e.kind
                      : ProgramRunFailureKind.execution,
                );
              case NodeConfigValues.errorPolicyThrow:
              default:
                if (e is NodeExecutionFailedException) {
                  rethrow;
                }
                throw NodeExecutionFailedException(
                  nodeId: node.id,
                  message: _humanizeNodeFailure(node, e),
                );
            }
          }
        } // End of for loop

        if (haloResultImage != null || haloResultText != null) {
          await _showResultOnHaloIfNoDisplayStep(
            programId,
            graph,
            token,
            image: haloResultImage,
            text: haloResultText,
          );
        }

        // Stopped mid-pass: the finally block reports this call as cancelled.
        token.throwIfCancelled();

        // A webhook call's pass ran to the end: that call succeeded.
        final passCallId = token.webhookCallId;
        token.webhookCallId = null;
        reporter.finish(
          passCallId,
          programId,
          result: const ProgramRunResult.success(),
          trigger: ProgramRunTrigger.webhook,
        );

        final triggerIndex = _webhookTriggerIndex(order, graph);
        if (triggerIndex < 0) {
          break;
        }
        _resetExecutionFromIndex(order, triggerIndex, graph);
        passStartIndex = triggerIndex;
      }
    } on _WebhookIdleException {
      summaryReason = 'webhook_idle';
      end = SimpleRunEnd.webhookIdle;
      _log.info('[Webhook] No webhook for $webhookIdleTimeout — run ended.');
    } on _ExecutionCancelledException {
      summaryReason = 'cancelled';
      end = SimpleRunEnd.cancelled;
      _log.fine('[Cancel] run() exited cleanly after stop request.');
    } on NodeExecutionFailedException catch (e) {
      failure = ProgramRunResult(
        ok: false,
        reason: e.message,
        nodeId: e.nodeId,
        kind: e.kind,
      );
      rethrow;
    } catch (e) {
      failure = ProgramRunResult(
        ok: false,
        reason: e.toString(),
        kind: ProgramRunFailureKind.execution,
      );
      rethrow;
    } finally {
      final outcome =
          failure ??
          (end == SimpleRunEnd.completed
              ? const ProgramRunResult.success()
              : const ProgramRunResult.cancelled());
      // A call cut off mid-pass (Stop or a failed step) ends with the run.
      final cutCallId = token.webhookCallId;
      token.webhookCallId = null;
      reporter.finish(
        cutCallId,
        programId,
        result: outcome,
        trigger: ProgramRunTrigger.webhook,
      );
      reporter.finish(
        sessionReportId,
        programId,
        result: outcome,
        trigger: trigger,
      );
      MiniAppLog.runSummary(
        programId,
        ms: DateTime.now().difference(runStartedAt).inMilliseconds,
        reason: summaryReason,
      );
      // A stopped run that unwinds after a newer run started must not tear
      // down that run's token, maps, overlay session or Halo display.
      if (identical(_cancelToken, token)) {
        _cancelToken = null;
        // Reset the shared cancel flag so the next execution starts clean.
        ref.read(executionCancelledProvider.notifier).reset();
        // Release UI immediately; drain voice surface + restore Halo in background.
        unawaited(_endProgramExecutionSession());

        _executionResults.clear();
        _globalContext.clear();
        _transcribedAudio.clear();
        _log.fine('[Memory] Execution maps cleared after run.');
      } else {
        _log.fine('[Cancel] Superseded run finished — left newer run alone.');
      }
    }
    return end;
  }

  /// Cloud steps whose image output can be the app's result. Camera photos
  /// count too ([_isImageOnlySourceNode]): anything an app made or took is
  /// worth showing.
  static const Set<String> _haloResultSourceTypes = {
    NodeTypeIds.aiImageEdit,
    NodeTypeIds.noaAi,
    NodeTypeIds.httpApi,
    NodeTypeIds.n8n,
    NodeTypeIds.openclaw,
  };

  /// Steps whose text output is shown when the app made no image.
  static const Set<String> _haloResultTextTypes = {
    NodeTypeIds.noaAi,
    NodeTypeIds.aiText,
    NodeTypeIds.aiTranslate,
    NodeTypeIds.httpApi,
    NodeTypeIds.n8n,
    NodeTypeIds.openclaw,
    NodeTypeIds.caption,
  };

  /// What one step adds to "Show result on Halo": its image (generated or a
  /// camera photo), else its text for a text-making step.
  @visibleForTesting
  static ({Uint8List? image, String? text}) haloResultOf(
    SimpleNode node,
    Map<String, dynamic> result,
  ) {
    if (_haloResultSourceTypes.contains(node.type) ||
        _isImageOnlySourceNode(node)) {
      final image = NodeResultMedia.extractImageBytes(result);
      if (image != null) {
        return (image: image, text: null);
      }
    }
    if (_haloResultTextTypes.contains(node.type)) {
      final text = NodeResultMedia.extractDisplayText(result);
      if (text.isNotEmpty) {
        return (image: null, text: text);
      }
    }
    return (image: null, text: null);
  }

  /// Run a node and all its upstream dependencies in topological order.
  ///
  /// Runs every node from the beginning of the graph up to and including
  /// [startNodeId]. This ensures that if "Noa AI" depends on a "Camera" node
  /// via [imageInputPath], the Camera fires first and its output is available.
  ///
  /// Intermediate nodes update [simpleExecutionResultsProvider] normally so
  /// the editor UI reflects their results. [startNodeId]'s result is the
  /// primary outcome shown in the detail screen.
  Future<SimpleRunEnd> runFromNode(String programId, String startNodeId) async {
    if (rejectWhileAnotherRunActive(programId)) {
      return SimpleRunEnd.busy;
    }
    // Create a fresh cancel token for this run and reset the cancel flag.
    final token = _CancelToken();
    _cancelToken = token;
    ref.read(executionCancelledProvider.notifier).reset();

    final graph = ref.read(simpleGraphProvider(programId));
    final order = graph.topologicalOrder;

    // Find where the target sits in the topological order.
    final targetIndex = order.indexOf(startNodeId);
    if (targetIndex < 0) {
      throw Exception('Node $startNodeId not found in program order');
    }

    // Nodes to run: everything up to and including the target.
    final nodesToRun = order.sublist(0, targetIndex + 1);

    if (_quotaBlockedCloudAiNode(nodesToRun, graph) != null) {
      _cancelToken = null;
      unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true));
      return SimpleRunEnd.cancelled;
    }

    final userId = ref.read(userIdProvider) ?? 'anonymous';

    var summaryReason = 'complete';
    var end = SimpleRunEnd.completed;
    final runStartedAt = DateTime.now();
    MiniAppLog.runPlan(
      programId: programId,
      steps: _planSteps(graph, nodesToRun),
    );
    MiniAppLog.runStart(
      programId,
      nodes: nodesToRun.length,
      mode: 'node',
      targetNode: startNodeId,
    );

    ref
        .read(simpleExecutionStateNotifierProvider.notifier)
        .startExecution(programId);

    await _showProgramRunningOnHalo(programId);

    try {
      // Rebuild context from any previously stored results so re-runs work.
      if (_globalContext.isEmpty && _executionResults.isNotEmpty) {
        for (final entry in _executionResults.entries) {
          final n = graph.byId[entry.key];
          final sAs = n?.config['saveAs']?.toString();
          if (sAs != null && sAs.isNotEmpty) {
            _globalContext[sAs] = entry.value;
          }
        }
      }

      for (var nodeIndex = 0; nodeIndex < nodesToRun.length; nodeIndex++) {
        final nodeId = nodesToRun[nodeIndex];
        // ── Stop check between nodes ────────────────────────────────────────
        token.throwIfCancelled();

        final node = graph.byId[nodeId];
        if (node == null) {
          _log.warning('runFromNode: node $nodeId not found, skipping');
          MiniAppLog.nodeSkipped(
            index: nodeIndex,
            total: nodesToRun.length,
            nodeId: nodeId,
          );
          continue;
        }

        MiniAppLog.nodeStart(
          index: nodeIndex,
          total: nodesToRun.length,
          type: node.type,
          nodeId: nodeId,
        );
        final nodeStartedAt = DateTime.now();

        ref
            .read(simpleExecutionStateNotifierProvider.notifier)
            .setCurrentNode(nodeId);

        final isTarget = nodeId == startNodeId;

        try {
          final resolvedNode = await _resolveWiredInputs(
            node,
            graph,
            _executionResults,
            _globalContext,
          );

          final resolvedWithTemplates = _applyTemplates(
            _rescueApiTextSlots(resolvedNode, graph, _globalContext),
            graph,
            _executionResults,
            _globalContext,
          );

          _applyContextVarsSend(
            resolvedWithTemplates,
            graph,
            _executionResults,
            _globalContext,
          );

          _validateNodeExecution(resolvedWithTemplates, _globalContext);

          MiniAppLog.nodeInputs(
            index: nodeIndex,
            total: nodesToRun.length,
            type: resolvedWithTemplates.type,
            nodeId: nodeId,
            slots: _describeNodeInputs(resolvedWithTemplates, _globalContext),
          );

          final result = await _routeExecution(
            resolvedWithTemplates,
            _globalContext,
            programId,
            userId,
            token,
          );

          _throwIfNodeResultError(resolvedWithTemplates, result);
          token.throwIfCancelled();

          _executionResults[nodeId] = result;

          // Always update provider so editor stays in sync.
          ref
              .read(simpleExecutionResultsProvider.notifier)
              .updateResult(nodeId, _resultForUi(result));

          _publishNodeResultToContext(node, result, _globalContext);

          MiniAppLog.nodeResult(
            index: nodeIndex,
            total: nodesToRun.length,
            type: node.type,
            nodeId: nodeId,
            result: result,
            ms: DateTime.now().difference(nodeStartedAt).inMilliseconds,
          );
        } catch (e) {
          if (e is _ExecutionCancelledException) {
            rethrow;
          }
          MiniAppLog.nodeFail(
            index: nodeIndex,
            total: nodesToRun.length,
            type: node.type,
            nodeId: nodeId,
            error: e,
          );
          _log.severe('runFromNode: node $nodeId failed: $e');
          // Only surface errors for the target node — upstream failures
          // are logged but don't block the UI with a notification.
          if (isTarget) {
            final message = e is NodeExecutionFailedException
                ? e.message
                : e.toString();
            LocalNotification.showError(
              'Node "${node.label}" failed: $message',
            );
            if (e is! NodeExecutionFailedException) {
              throw NodeExecutionFailedException(
                nodeId: nodeId,
                message: message,
              );
            }
            rethrow;
          } else {
            _log.warning(
              'runFromNode: upstream node ${node.label} failed ($e), '
              'continuing to target',
            );
          }
        }
      }
      // A failure swallowed after Stop must not end the run as completed.
      token.throwIfCancelled();
    } on _ExecutionCancelledException {
      summaryReason = 'cancelled';
      end = SimpleRunEnd.cancelled;
      _log.fine('[Cancel] runFromNode() exited cleanly after stop request.');
    } finally {
      MiniAppLog.runSummary(
        programId,
        ms: DateTime.now().difference(runStartedAt).inMilliseconds,
        reason: summaryReason,
      );
      if (identical(_cancelToken, token)) {
        _cancelToken = null;
        // Reset the shared cancel flag so the next execution starts clean.
        ref.read(executionCancelledProvider.notifier).reset();
        unawaited(_endProgramExecutionSession());
      } else {
        _log.fine('[Cancel] Superseded run finished — left newer run alone.');
      }
    }
    return end;
  }

  Future<Map<String, dynamic>> _waitForWebhookTrigger(
    SimpleNode node,
    String programId,
    _CancelToken? cancelToken,
  ) async {
    _log.info('Waiting for inbound webhook on node ${node.id}');
    final coordinator = ref.read(miniappWebhookCoordinatorProvider);
    final wait = coordinator
        .waitFor(programId: programId, nodeId: node.id)
        .timeout(
          webhookIdleTimeout,
          onTimeout: () {
            coordinator.cancelWait(programId: programId, nodeId: node.id);
            throw _WebhookIdleException();
          },
        );

    MiniappWebhookReceived? event;
    if (cancelToken == null) {
      event = await wait;
    } else {
      final winner = await Future.any([
        wait.then(
          (value) => _RaceResult<MiniappWebhookReceived?>(value: value),
        ),
        cancelToken.asFuture.then(
          (_) => _RaceResult<MiniappWebhookReceived?>(cancelled: true),
        ),
      ]);
      if (winner.cancelled) {
        coordinator.cancelWait(programId: programId, nodeId: node.id);
        throw _ExecutionCancelledException();
      }
      event = winner.value;
    }

    if (event == null) {
      throw _ExecutionCancelledException();
    }
    if (cancelToken != null) {
      cancelToken.webhookCalls++;
      if (cancelToken.webhookCalls > maxWebhookCallsPerRun) {
        throw Exception(
          'This app got more than $maxWebhookCallsPerRun webhook calls in one '
          'run, so the run stopped. Start it again to keep listening.',
        );
      }
      final last = cancelToken.lastWebhookCallAt;
      final wait = last == null
          ? Duration.zero
          : minWebhookCallGap - DateTime.now().difference(last);
      if (wait > Duration.zero) {
        final cancelled = await Future.any([
          Future<bool>.delayed(wait, () => false),
          cancelToken.asFuture.then((_) => true),
        ]);
        if (cancelled) {
          throw _ExecutionCancelledException();
        }
      }
      cancelToken.lastWebhookCallAt = DateTime.now();
    }
    // One run per call; the delivery id keys it, so a re-sent call upserts
    // the same row.
    if (cancelToken != null && cancelToken.reportsWebhookCalls) {
      cancelToken.webhookCallId = ref
          .read(programRunReporterProvider)
          .start(
            programId,
            trigger: ProgramRunTrigger.webhook,
            executionId: event.deliveryId,
          );
    }
    return event.toNodeResult();
  }

  /// Execute node on cloud using NodeExecService
  Future<Map<String, dynamic>> _executeOnCloud(
    SimpleNode node,
    Map<String, dynamic> context,
    String programId,
    String userId, [
    _CancelToken? cancelToken,
  ]) async {
    var programNode = _toProgramNode(node);

    String place = '';
    Position? fix;
    try {
      fix = await Location.lastKnownPosition();
      if (fix != null) {
        place = await Location.getAddress(fix.latitude, fix.longitude);
      }
    } catch (e) {
      _log.warning('Could not get user address: $e');
    }

    // Add user context explicitly for Noa AI (legacy config keys).
    if (node.type == NodeTypeIds.noaAi) {
      final mutableConfig = Map<String, dynamic>.from(programNode.config);
      final uTime = DateTime.now().toLocal().toString();
      mutableConfig['userTime'] = uTime;
      mutableConfig['userLocation'] = place;
      _log.info(
        'Noa AI context injected -> userTime: "$uTime", userLocation: "$place"',
      );
      programNode = programNode.copyWith(config: mutableConfig);
    }

    // A `{{…}}` still unresolved here (e.g. a photo step's text slot) would
    // reach the AI as literal text: drop it from the prompts.
    final unresolved = _unresolvedTemplates[node.id] ?? const <String>{};
    final cleanedPrompts = Map<String, dynamic>.from(programNode.config);
    var promptsChanged = false;
    for (final key in const [
      NodeFieldKeys.prompt,
      NodeFieldKeys.systemPrompt,
      NodeFieldKeys.userPrompt,
    ]) {
      final value = cleanedPrompts[key];
      if (value is! String) {
        continue;
      }
      final cleaned = stripUnresolvedTemplates(value, unresolved);
      if (cleaned != value) {
        MiniAppLog.warn(
          '${node.type} id=${node.id} $key had unresolved template(s) — '
          'removed before the cloud call',
        );
        cleanedPrompts[key] = cleaned;
        promptsChanged = true;
      }
    }
    if (promptsChanged) {
      programNode = programNode.copyWith(config: cleanedPrompts);
    }

    // Add execution feedback for cloud operations
    _logExecutionFeedback(node, 'Starting cloud execution...');

    // Resolve attachments for cloud AI nodes that accept optional image/audio.
    Map<String, dynamic>? attachments;
    // Photo attachment key, for naming the media in a too-large message.
    String? imageAttachKey;
    if (node.type == NodeTypeIds.noaAi ||
        node.type == NodeTypeIds.aiImageEdit) {
      attachments = {};
      final imageSlot = node.config[NodeFieldKeys.imageInputPath];
      final audioSlot = node.config[NodeFieldKeys.audioInputPath];
      imageAttachKey = NodeResultMedia.attachmentKeyForSlot(imageSlot, 'image');
      final audioAttachKey = NodeResultMedia.attachmentKeyForSlot(
        audioSlot,
        'audio',
      );

      var imageData = NodeResultMedia.resolveConfigSlot(
        imageSlot,
        context,
        lookupPath: _resolvePath,
      );
      var audioData = NodeResultMedia.resolveConfigSlot(
        audioSlot,
        context,
        lookupPath: _resolvePath,
      );

      MiniAppLog.resolve(
        nodeId: node.id,
        type: node.type,
        image: imageData != null,
        audio: audioData != null,
      );

      if (imageData == null && node.config.containsKey('inputPath')) {
        final fallback = NodeResultMedia.resolveConfigSlot(
          node.config[NodeFieldKeys.inputPath],
          context,
          lookupPath: _resolvePath,
        );
        imageData = NodeResultMedia.extractImageBytes(fallback);
        if (imageData != null) {
          _log.info('Using inputPath fallback for image');
        }
      }
      if (audioData == null && node.config.containsKey('inputPath')) {
        final fallback = NodeResultMedia.resolveConfigSlot(
          node.config[NodeFieldKeys.inputPath],
          context,
          lookupPath: _resolvePath,
        );
        audioData = NodeResultMedia.extractAudioBytes(fallback);
        if (audioData != null) {
          _log.info('Using inputPath fallback for audio');
        }
      }

      // Extract bytes when slots resolved to nested maps (not raw Uint8List).
      if (imageData is Map) {
        imageData = _extractImageBytes(imageData);
      }
      if (audioData is Map) {
        audioData = _extractAudioBytes(audioData);
      }

      // Encode image (needs data URI for OpenAI vision)
      if (imageData is Uint8List) {
        attachments[imageAttachKey] =
            'data:image/jpeg;base64,${base64Encode(imageData)}';
        _log.info(
          'Encoded image attachment: $imageAttachKey (${imageData.length} bytes)',
        );
      } else if (imageData is String && imageData.isNotEmpty) {
        attachments[imageAttachKey] = imageData;
        _log.info('Using existing image string for $imageAttachKey');
      }

      // Speech to Text already turned this recording into text, and Noa AI
      // gets that text in the context: don't upload the recording again,
      // unless the user picked it as this step's Audio Source.
      var skippedTranscribedAudio = false;
      // [node] already carries run-time wiring; the saved step says what the
      // user picked.
      final savedConfig =
          ref.read(simpleGraphProvider(programId)).byId[node.id]?.config ??
          node.config;
      final audioPickedByUser =
          !SlotOwnership.runtimeMayFill(
            savedConfig,
            NodeFieldKeys.audioInputPath,
          ) &&
          !SlotOwnership.userCleared(savedConfig, NodeFieldKeys.audioInputPath);
      if (node.type == NodeTypeIds.noaAi &&
          !audioPickedByUser &&
          audioData is Uint8List &&
          _transcribedAudio.contains(audioData)) {
        _log.info(
          'Skipped audio attachment $audioAttachKey — already transcribed '
          '(${audioData.length} bytes)',
        );
        audioData = null;
        skippedTranscribedAudio = true;
      }

      // Encode audio (raw base64 for Groq/Whisper)
      if (audioData is Uint8List) {
        attachments[audioAttachKey] = base64Encode(audioData);
        _log.info(
          'Encoded audio attachment: $audioAttachKey (${audioData.length} bytes)',
        );
      } else if (audioData is String && audioData.isNotEmpty) {
        attachments[audioAttachKey] = audioData;
        _log.info('Using existing audio string for $audioAttachKey');
      }

      if (attachments.isEmpty) {
        attachments = null;
        final imageSlotEmpty =
            imageSlot == null || imageSlot.toString().trim().isEmpty;
        if (node.type == NodeTypeIds.noaAi && !skippedTranscribedAudio) {
          MiniAppLog.warn(
            '${node.type} id=${node.id} attachments empty — '
            'no upstream image/audio wired',
          );
        } else if (node.type == NodeTypeIds.aiImageEdit && !imageSlotEmpty) {
          MiniAppLog.warn(
            '${node.type} id=${node.id} attachments empty — '
            'imageInputPath set but no bytes resolved',
          );
        }
      } else {
        _log.info('Prepared attachments: ${attachments.keys}');
      }

      final label = node.label.trim().isNotEmpty
          ? node.label.trim()
          : node.type;
      final tooLarge = CloudUploadLimits.tooLargeMessage(
        label,
        attachments,
        imageKey: imageAttachKey,
      );
      if (tooLarge != null) {
        MiniAppLog.warn('${node.type} id=${node.id} not sent: $tooLarge');
        throw NodeExecutionFailedException(
          nodeId: node.id,
          message: tooLarge,
          kind: ProgramRunFailureKind.tooLarge,
        );
      }

      if (node.type == NodeTypeIds.noaAi) {
        final mutableConfig = Map<String, dynamic>.from(programNode.config);
        _stripNoaAiTextOnlyWireKeys(
          mutableConfig,
          hasAttachments: attachments != null && attachments.isNotEmpty,
        );
        programNode = programNode.copyWith(config: mutableConfig);
      }
    }

    try {
      final sanitizedContext = CloudExecuteContext.withUserTz(
        _sanitizeContextForCloud(node, context),
        tzOffsetMin: DateTime.now().timeZoneOffset.inMinutes,
        lat: fix?.latitude,
        lon: fix?.longitude,
        place: place,
      );
      MiniAppLog.note(
        'CLOUD send id=${node.id} type=${node.type} '
        'ctx=${sanitizedContext.keys.toList()}'
        '${attachments != null ? ' attach=${attachments.keys.toList()}' : ''}',
      );

      // Race the API call against the cancel token.
      // If the user taps Stop, the cancel future wins and we throw immediately.
      final apiCall = _exec.execNode(
        node: programNode,
        catalogType: NodeExecuteType.catalog(node.type, node.config),
        context: sanitizedContext,
        programId: programId,
        userId: userId,
        attachments: attachments,
      );

      final Map<String, dynamic> result;
      if (cancelToken != null) {
        final winner = await Future.any([
          apiCall.then((r) => _RaceResult<Map<String, dynamic>>(value: r)),
          cancelToken.asFuture.then(
            (_) => _RaceResult<Map<String, dynamic>>(cancelled: true),
          ),
        ]);
        if (winner.cancelled) {
          _log.info('[Cancel] Cloud API call abandoned (token fired).');
          throw _ExecutionCancelledException();
        }
        result = winner.value!;
      } else {
        result = await apiCall;
      }

      MiniAppLog.note(
        'CLOUD recv id=${node.id} ${MiniAppLog.summarizeResult(result)}',
      );
      MiniAppLog.dump('CLOUD recv id=${node.id} type=${node.type}', result);
      if (NodeExecuteType.isPrimaryCloudAi(node.type, node.config) &&
          NodeResultMedia.isFailedNodeResult(result)) {
        throw _cloudAiRefusal(node, result);
      }
      _logExecutionFeedback(node, 'Cloud execution completed successfully');

      if (node.type == NodeTypeIds.noaAi) {
        return _normalizeNoaAiCloudResult(result);
      }

      return NodeResultMedia.unwrapCloudResult(result);
    } catch (e) {
      _logExecutionFeedback(node, 'Cloud execution failed: $e');
      if (isQuotaExceededApiError(e)) {
        throw _quotaRefusal(node);
      }
      if (CloudUploadLimits.isTooLargeError(e)) {
        final label = node.label.trim().isNotEmpty
            ? node.label.trim()
            : node.type;
        throw NodeExecutionFailedException(
          nodeId: node.id,
          message: CloudUploadLimits.rejectedMessage(
            label,
            attachments,
            imageKey: imageAttachKey,
          ),
          kind: ProgramRunFailureKind.tooLarge,
        );
      }
      rethrow;
    }
  }

  /// The backend answers a refused LLM / image-gen node with `ok: false`.
  NodeExecutionFailedException _cloudAiRefusal(
    SimpleNode node,
    Map<String, dynamic> result,
  ) {
    final code = NodeResultMedia.failureCode(result);
    if (code == quotaExceededErrorCode) {
      return _quotaRefusal(node);
    }
    return NodeExecutionFailedException(
      nodeId: node.id,
      message: cloudAiRefusalMessage(node, result),
    );
  }

  /// Backend code when a "Use My Avatar" step runs for a user with no avatar.
  static const String avatarUnavailableErrorCode = 'avatar_unavailable';

  /// User-facing text for a refused cloud AI node (quota handled separately).
  @visibleForTesting
  static String cloudAiRefusalMessage(
    SimpleNode node,
    Map<String, dynamic> result,
  ) {
    final label = node.label.trim().isNotEmpty ? node.label.trim() : node.type;
    if (NodeResultMedia.failureCode(result) == avatarUnavailableErrorCode) {
      return '$label — Create your avatar first.';
    }
    final detail = (result['error'] ?? result['message'] ?? '')
        .toString()
        .trim();
    if (detail.isEmpty) {
      return '$label failed. Open the step and try again.';
    }
    // Server internals (validation dumps, tracebacks) go to the log only.
    if (_looksLikeServerInternals(detail)) {
      _log.warning('$label cloud error (not shown): $detail');
      return "$label couldn't run this time. Try again in a moment.";
    }
    return '$label — $detail';
  }

  /// [text] without the [unresolved] placeholders (each with one space or
  /// tab before it). `{{…}}` that arrived inside a resolved value, such as an
  /// earlier step's reply, and all other spacing are kept.
  @visibleForTesting
  static String stripUnresolvedTemplates(String text, Set<String> unresolved) {
    var out = text;
    for (final placeholder in unresolved) {
      out = out.replaceAll(RegExp('[ \\t]?${RegExp.escape(placeholder)}'), '');
    }
    return out == text ? text : out.trim();
  }

  /// Get execution statistics and capabilities
  Map<String, dynamic> getExecutionInfo() {
    return {
      'localExecutors': {
        'device': {
          'available': _isDeviceAvailable(),
          'supportedTypes': [
            NodeTypeIds.deviceControl,
            LegacyNodeTypeIds.camera,
            LegacyNodeTypeIds.microphone,
            LegacyNodeTypeIds.imu,
          ],
        },
        'dataProcessing': {
          'available': true,
          'supportedTypes': [NodeTypeIds.saveFile, NodeTypeIds.pickFile],
        },
        'network': {
          'available': true,
          'supportedTypes': ['httpApi'],
        },
      },
      'cloudExecutor': {
        'available': true,
        'supportedTypes': NodeTypeIds.primaryCloudAi,
      },
      'hybridCapabilities': {
        'fallbackToCloud': true,
        'realTimeFeedback': true,
        'contextPropagation': true,
        'errorHandling': true,
      },
    };
  }

  /// Get supported node types with their execution location
  Map<String, String> getSupportedNodeTypes() {
    return {
      // Local device control
      'deviceControl': 'local-device',
      'camera': 'local-device',
      'microphone': 'local-device',
      'imu': 'local-device',

      'saveFile': 'local-data',
      'pickFile': 'local-data',
      'teleprompter': 'local-device',
      'liveCaptions': 'local-device',
      'liveTranslator': 'local-device',

      // Local network / integrations
      'httpApi': 'local-network',
      'n8n': 'local-network',
      'openclaw': 'local-network',

      // Local speech / media
      'tts': 'local-device',
      'stt': 'local-device',
      'caption': 'local-device',
      'playMedia': 'local-device',
      'webhookTrigger': 'local-wait',
      'noaAi': 'cloud',
      'aiImageEdit': 'cloud',
    };
  }

  @visibleForTesting
  static Map<String, dynamic> slimContextForNoaAiForTest(
    Map<String, dynamic> sanitized,
  ) => _slimContextForNoaAi(sanitized);

  /// [value] with every `<binary:N>` stand-in removed (maps and lists too);
  /// null when nothing else is left.
  @visibleForTesting
  static dynamic withoutBinaryPlaceholdersForTest(dynamic value) =>
      _withoutBinaryPlaceholders(value);

  // ── Graph-level validation ──────────────────────────────────────────────────
  // Used both pre-run (throws immediately) and pre-publish (returns errors list).

  /// Structured validation issues for [graph]. Empty when valid.
  static List<GraphValidationIssue> validateGraphIssues(SimpleGraph graph) {
    final issues = <GraphValidationIssue>[];
    final order = graph.topologicalOrder;

    for (var stepIndex = 0; stepIndex < order.length; stepIndex++) {
      final nodeId = order[stepIndex];
      final node = graph.byId[nodeId];
      if (node == null) {
        continue;
      }

      final normalized = ProgramConstants.normalizeNodePayload(
        node.type,
        node.config,
      );
      final canonical = normalized.type;
      if (!ProgramConstants.isCanonicalType(canonical)) {
        issues.add(
          GraphValidationIssue(
            nodeId: node.id,
            stepIndex: stepIndex,
            field: 'type',
            message:
                '"${node.label.isNotEmpty ? node.label : node.type}" uses unsupported node type "$canonical".',
            suggestion:
                'Replace this step with a supported node from the editor.',
          ),
        );
        continue;
      }

      final nodeSchema = NodeConfigRegistry.getConfig(canonical);
      if (nodeSchema == null) {
        continue;
      }

      final upstreamIds = NodeCapabilityCatalog.upstreamNodeIds(node.id, graph);
      final flatKeys = <String>{};
      for (final uid in upstreamIds) {
        final upstream = graph.byId[uid];
        if (upstream != null) {
          flatKeys.addAll(
            NodeCapabilityCatalog.availableTemplateKeysFor(upstream),
          );
        }
      }

      final displayName = node.label.isNotEmpty ? node.label : node.type;
      final nodeConfig = normalized.config;

      for (final field in nodeSchema.requiredFields) {
        final value = nodeConfig[field];
        if (value == null ||
            (value is String && value.trim().isEmpty) ||
            value == '<empty>') {
          issues.add(
            GraphValidationIssue(
              nodeId: node.id,
              stepIndex: stepIndex,
              field: field,
              message: '$displayName is missing required input "$field".',
              suggestion:
                  'Add a step above that produces ${NodeCapabilityCatalog.slotDataTypeForField(field) ?? field} data, or fill this field.',
            ),
          );
          continue;
        }

        if (value is String) {
          final templateMatch = RegExp(r'^\{\{([^}]+)\}\}$')
              .firstMatch(value.trim());
          if (templateMatch != null) {
            final expr = templateMatch.group(1)!.trim();
            if (!flatKeys.contains(expr) &&
                !NodeCapabilityCatalog.templateExpressionSatisfied(
                  expr,
                  graph,
                  upstreamIds,
                )) {
              issues.add(
                GraphValidationIssue(
                  nodeId: node.id,
                  stepIndex: stepIndex,
                  field: field,
                  message:
                      '$displayName expects $field → "{{$expr}}" but no upstream step provides it.',
                  suggestion: 'Move a compatible step above this one (e.g. Microphone before Speech to Text for audio).',
                ),
              );
            }
          }
        }
      }

      if (canonical == NodeTypeIds.tts) {
        if (!ProgramConstants.ttsHasSpeakableInput(nodeConfig)) {
          issues.add(
            GraphValidationIssue(
              nodeId: node.id,
              stepIndex: stepIndex,
              field: NodeFieldKeys.text,
              message:
                  '$displayName needs typed text or a Text Source from a step above.',
              suggestion: 'Type the words to speak, or pick a Text Source from a previous step.',
            ),
          );
        }
      }

      if (canonical == 'playMedia') {
        final hasImage = _isSlotFilled(nodeConfig['imageInputPath']);
        final hasAudio = _isSlotFilled(nodeConfig['audioInputPath']);
        final hasInput = _isSlotFilled(nodeConfig['inputPath']);
        final hasText =
            _isSlotFilled(nodeConfig['textInputPath']) ||
            _isSlotFilled(nodeConfig['text']);
        if (!hasImage && !hasAudio && !hasInput && !hasText) {
          issues.add(
            GraphValidationIssue(
              nodeId: node.id,
              stepIndex: stepIndex,
              field: 'media',
              message: '$displayName has no media wired in.',
              suggestion:
                  'Connect an image, audio, or text source from a step above.',
            ),
          );
        }
      }

      // The run always needs a prompt ([_getRequiredConfig]); an image alone
      // only failed mid-run with a raw "Missing required configuration".
      if (canonical == 'aiImageEdit') {
        final hasImage = _isSlotFilled(nodeConfig['imageInputPath']);
        final hasPrompt = _isSlotFilled(nodeConfig['prompt']);
        if (!hasPrompt) {
          issues.add(
            GraphValidationIssue(
              nodeId: node.id,
              stepIndex: stepIndex,
              field: 'prompt',
              message: hasImage
                  ? '$displayName needs a prompt to know what to make from the photo.'
                  : '$displayName needs a prompt.',
              suggestion: 'Open this step and describe the image you want.',
            ),
          );
        }
      }

      // A display step with nothing typed and no step above it has nothing
      // the run can wire in, so it only failed mid-run with "Display requires
      // text or image input". With a step above, the run may still wire one.
      if (canonical == NodeTypeIds.deviceControl &&
          nodeConfig[NodeFieldKeys.category] == 'display' &&
          upstreamIds.isEmpty) {
        final hasContent =
            _isSlotFilled(nodeConfig[NodeFieldKeys.text]) ||
            _isSlotFilled(nodeConfig[NodeFieldKeys.textInputPath]) ||
            _isSlotFilled(nodeConfig[NodeFieldKeys.inputPath]) ||
            _isSlotFilled(nodeConfig[NodeFieldKeys.imageInputPath]);
        if (!hasContent) {
          issues.add(
            GraphValidationIssue(
              nodeId: node.id,
              stepIndex: stepIndex,
              field: NodeFieldKeys.text,
              message: '$displayName has nothing to show.',
              suggestion: 'Type the text to show, or add a step above that makes text or a photo.',
            ),
          );
        }
      }
    }

    return issues;
  }

  /// Returns human-readable error strings (backward compatible).
  static List<String> validateGraph(SimpleGraph graph) {
    return validateGraphIssues(graph).map((i) => i.fullMessage).toList();
  }
}

// ── Memory management helpers ─────────────────────────────────────────────

/// Keys whose values are large binary buffers that must be stripped before
/// storing in the Riverpod provider. UI widgets need status/text/metadata
/// only — never raw image or audio bytes.
const _binaryKeys = NodeOutputKeys.binaryOutputKeys;

/// The UI gets its own shallow copy of a step's result, so pruning the
/// executor's working map below doesn't blank a photo the popup or editor
/// is showing. Bytes are shared, not copied; the UI copy is dropped when the
/// next run clears the results.
dynamic _resultForUi(dynamic result) {
  if (result is Map<String, dynamic>) {
    return Map<String, dynamic>.of(result);
  }
  return result;
}

/// Default context key when a node omits `saveAs` (legacy graphs).
String? _defaultSaveAsForType(String nodeType) {
  return switch (nodeType) {
    NodeTypeIds.httpApi || NodeTypeIds.n8n => NodeSaveAsDefaults.apiResponse,
    NodeTypeIds.openclaw => NodeSaveAsDefaults.openclawResult,
    NodeTypeIds.noaAi => NodeSaveAsDefaults.noaResult,
    NodeTypeIds.webhookTrigger => NodeSaveAsDefaults.webhookPayload,
    _ => null,
  };
}

/// True when [root] is the Save As name of an API / webhook step.
bool _isApiSaveAs(SimpleGraph graph, String root) {
  for (final n in graph.nodes) {
    if (!GraphAutoWireLiveResult.complexJsonNodeTypes.contains(n.type)) {
      continue;
    }
    final configured = n.config[NodeFieldKeys.saveAs]?.toString().trim();
    final saveAs = (configured != null && configured.isNotEmpty)
        ? configured
        : _defaultSaveAsForType(n.type);
    if (saveAs == root) {
      return true;
    }
  }
  return false;
}

/// Last 8 chars of an id for compact, filterable `MiniApp` log lines.
String _shortId(String id) {
  final trimmed = id.trim();
  return trimmed.length <= 8 ? trimmed : trimmed.substring(trimmed.length - 8);
}

final _templateRegex = RegExp(r'\{\{([^}]+)\}\}');

/// Traverse [data] along [pathSegments] returning the nested value, or null
/// if any segment is missing. Integer segments index into Lists.
dynamic _deepGet(dynamic data, List<String> pathSegments) {
  dynamic current = data;
  for (final seg in pathSegments) {
    if (current is Map) {
      if (!current.containsKey(seg)) return null;
      current = current[seg];
    } else if (current is List) {
      final idx = int.tryParse(seg);
      if (idx == null || idx < 0 || idx >= current.length) return null;
      current = current[idx];
    } else {
      return null; // scalar, can't go deeper
    }
  }
  return current;
}

/// Returns true for node types that actively capture audio from the
/// Halo/device microphone. Used by [_executeLocally] to show the listening
/// hint on the glasses.
///
/// STT / Whisper only consume already-captured [audioBytes] — they must
/// NOT send "Listening…" (that floods BLE and causes
/// GATT_WRITE_REQUEST_BUSY, aborting transcription).
bool _nodeRequiresMicrophone(String nodeType) {
  if (nodeType == NodeTypeIds.stt ||
      nodeType == NodeTypeIds.transcribe ||
      nodeType == 'transcribe') {
    return false;
  }
  return nodeType == 'microphone' ||
      nodeType == 'audio_recording' ||
      nodeType == 'microphone_input' ||
      nodeType.contains('mic');
}

const String _quotaReachedMessage =
    'Daily limit reached. This step needs cloud AI.';

/// Longest server detail shown to the user as is.
const int _maxShownErrorDetail = 160;

bool _looksLikeServerInternals(String detail) {
  final lower = detail.toLowerCase();
  return detail.length > _maxShownErrorDetail ||
      lower.contains('validation error') ||
      lower.contains('pydantic') ||
      lower.contains('traceback') ||
      lower.contains('exception:');
}

bool _isPlayMediaSlotFilled(dynamic value) {
  if (value == null) {
    return false;
  }
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isNotEmpty && trimmed != '<empty>';
  }
  return true;
}

/// Context names the backend reads as Noa AI's image or audio when no
/// attachment holds it (`_resolve_media` candidates).
const Set<String> _noaAiMediaContextKeys = {
  'image',
  'imageBytes',
  'imageData',
  'audio',
  'audioBytes',
  'audioData',
};

Map<String, dynamic> _slimContextForNoaAi(Map<String, dynamic> sanitized) {
  final slimmed = <String, dynamic>{};
  sanitized.forEach((key, rawValue) {
    // Media reaches Noa AI only as attachments. Under these names, what is
    // left once the bytes are gone (e.g. the Mic step's `audioBytes` result
    // without its recording) is read by the backend as broken media.
    if (_noaAiMediaContextKeys.contains(key)) {
      return;
    }
    // Bytes reach Noa AI as attachments; a `<binary:N>` stand-in in the
    // context only showed up as a fake "audio" value.
    final value = _withoutBinaryPlaceholders(rawValue);
    if (value == null) {
      return;
    }
    final slim = NodeResultMedia.slimTextResultForCloud(value);
    if (slim != null) {
      slimmed[key] = slim;
    } else if (!NodeResultMedia.isFailedNodeResult(value)) {
      slimmed[key] = value;
    }
  });
  return slimmed;
}

bool _isBinaryPlaceholder(Object? value) =>
    value is String && value.startsWith('<binary:') && value.endsWith('>');

dynamic _withoutBinaryPlaceholders(dynamic value) {
  if (_isBinaryPlaceholder(value)) {
    return null;
  }
  if (value is Map<String, dynamic>) {
    final out = <String, dynamic>{};
    value.forEach((k, v) {
      final kept = _withoutBinaryPlaceholders(v);
      if (kept != null) {
        out[k] = kept;
      }
    });
    return out.isEmpty ? null : out;
  }
  if (value is List) {
    final out = value
        .map(_withoutBinaryPlaceholders)
        .where((e) => e != null)
        .toList();
    return out.isEmpty ? null : out;
  }
  return value;
}

/// Returns true if a slot config value is non-empty (filled by the user or
/// auto-wired by the editor). Handles null, empty string, and 'empty'
/// sentinel which the guided editor uses for unfilled optional slots.
bool _isSlotFilled(dynamic value) {
  if (value == null) {
    return false;
  }
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isNotEmpty && trimmed != '<empty>';
  }
  return true; // Uint8List, Map, etc. are considered filled
}

/// Returns true if a slot value is NOT yet resolved to runtime data.
///
/// A value of `"{{audioBytes}}"` looks non-null at config-load time (AutoFill
/// wrote it) but is still a template expression — NOT actual bytes. Implicit
/// wiring must still run for these slots so the real data is placed in context
/// under a stable key that [_executePlayMedia] can then resolve.
bool _isImageOnlySourceNode(SimpleNode node) {
  if (node.type == NodeTypeIds.aiImageEdit) {
    return true;
  }
  if (node.type == NodeTypeIds.deviceControl &&
      node.config[NodeFieldKeys.category] == NodeConfigValues.categoryCamera) {
    return true;
  }
  if (node.type == LegacyNodeTypeIds.addCameraPhoto ||
      node.type == LegacyNodeTypeIds.cameraInput) {
    return true;
  }
  return false;
}

bool _isUnresolvedSlot(dynamic value) {
  if (value == null) {
    return true;
  }
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == '<empty>') {
      return true;
    }
    // Still a template expression — not resolved to real runtime data yet.
    if (trimmed.startsWith('{{') && trimmed.endsWith('}}')) {
      return true;
    }
    return false;
  }
  // Uint8List, Map, etc. — already real data.
  return false;
}
