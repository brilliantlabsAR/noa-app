import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';

/// What the run popup shows as a whole.
enum RunPopupPhase { preparing, running, succeeded, failed, stopped }

/// One step row's state.
enum RunStepState { waiting, running, done, failed, notReached }

class RunStepView {
  const RunStepView({
    required this.nodeId,
    required this.label,
    required this.icon,
    required this.state,
    this.activity,
  });

  final String nodeId;
  final String label;
  final IconData icon;
  final RunStepState state;

  /// Short live hint while this step runs ("Listening…").
  final String? activity;
}

/// The run's final output, newest of each kind.
class RunPopupOutput {
  const RunPopupOutput({this.text, this.image, this.audio});

  final String? text;
  final Uint8List? image;
  final Uint8List? audio;

  bool get isEmpty => text == null && image == null && audio == null;
}

class RunPopupView {
  const RunPopupView({
    required this.phase,
    required this.steps,
    this.message,
    this.output = const RunPopupOutput(),
    this.showsOnGlasses = false,
    this.canRetry = true,
  });

  final RunPopupPhase phase;
  final List<RunStepView> steps;

  /// Error / stop reason in plain words.
  final String? message;
  final RunPopupOutput output;

  /// True when a step drew on Halo — the success copy points there when the
  /// phone has no output to show.
  final bool showsOnGlasses;

  /// False when running again unchanged would fail the same way (a photo or
  /// recording over the upload limit), so the footer offers only Close.
  final bool canRetry;
}

/// Pure mapping from run state to what the popup draws. No providers here so
/// every state is unit-testable.
RunPopupView buildRunPopupView({
  required ProgramRunStatus? status,
  required SimpleGraph graph,
  required String? currentNodeId,
  required Map<String, dynamic> results,
}) {
  final phase = _phaseFor(status);
  final result = status?.result;
  final failedNodeId = phase == RunPopupPhase.failed ? result?.nodeId : null;
  // Results left over from the previous run are cleared only when steps start.
  final liveResults = phase == RunPopupPhase.preparing
      ? const <String, dynamic>{}
      : results;

  // Both getters rebuild on every call — read once.
  final order = graph.topologicalOrder;
  final byId = graph.byId;
  final steps = <RunStepView>[];
  var showsOnGlasses = false;
  for (final id in order) {
    final node = byId[id];
    if (node == null) {
      continue;
    }
    final info = GuidedNodeCard.resolveDisplayInfo(node);
    final label =
        info?.displayName ?? (node.label.isNotEmpty ? node.label : node.type);
    final state = _stepState(
      phase: phase,
      nodeId: id,
      currentNodeId: currentNodeId,
      failedNodeId: failedNodeId,
      hasResult: liveResults.containsKey(id),
    );
    if (_drawsOnGlasses(node) &&
        state == RunStepState.done &&
        !_shownOnPhone(liveResults[id])) {
      showsOnGlasses = true;
    }
    steps.add(
      RunStepView(
        nodeId: id,
        label: label,
        icon: info?.icon ?? Icons.extension_rounded,
        state: state,
        activity: state == RunStepState.running ? _activityFor(node) : null,
      ),
    );
  }

  return RunPopupView(
    phase: phase,
    steps: steps,
    message: switch (phase) {
      RunPopupPhase.failed || RunPopupPhase.stopped => _messageFor(result),
      _ => null,
    },
    output: phase == RunPopupPhase.succeeded
        ? _outputFrom(order, liveResults)
        : const RunPopupOutput(),
    showsOnGlasses: showsOnGlasses,
    canRetry: result?.kind != ProgramRunFailureKind.tooLarge,
  );
}

RunPopupPhase _phaseFor(ProgramRunStatus? status) {
  if (status == null) {
    return RunPopupPhase.preparing;
  }
  switch (status.phase) {
    case ProgramRunPhase.preparing:
      return RunPopupPhase.preparing;
    case ProgramRunPhase.running:
      return RunPopupPhase.running;
    case ProgramRunPhase.finished:
      final result = status.result;
      if (result == null || result.ok) {
        return RunPopupPhase.succeeded;
      }
      return result.kind == ProgramRunFailureKind.cancelled
          ? RunPopupPhase.stopped
          : RunPopupPhase.failed;
  }
}

RunStepState _stepState({
  required RunPopupPhase phase,
  required String nodeId,
  required String? currentNodeId,
  required String? failedNodeId,
  required bool hasResult,
}) {
  if (nodeId == failedNodeId) {
    return RunStepState.failed;
  }
  if (hasResult && nodeId != currentNodeId) {
    return RunStepState.done;
  }
  switch (phase) {
    case RunPopupPhase.preparing:
      return RunStepState.waiting;
    case RunPopupPhase.running:
      return nodeId == currentNodeId
          ? RunStepState.running
          : RunStepState.waiting;
    case RunPopupPhase.succeeded:
      // No result on a finished run: skipped by an error policy / branch.
      return RunStepState.notReached;
    case RunPopupPhase.failed:
    case RunPopupPhase.stopped:
      return RunStepState.notReached;
  }
}

String? _activityFor(SimpleNode node) {
  if (node.type == NodeTypeIds.webhookTrigger) {
    return 'Waiting for webhook…';
  }
  if (node.type == NodeTypeIds.stt) {
    return 'Transcribing…';
  }
  if (node.type == NodeTypeIds.teleprompter) {
    return 'Teleprompter on…';
  }
  if (node.type == NodeTypeIds.liveCaptions) {
    return 'Captions on…';
  }
  if (node.type == NodeTypeIds.liveTranslator) {
    return 'Translating…';
  }
  if (node.type == NodeTypeIds.caption) {
    return 'Describing…';
  }
  if (node.type == NodeTypeIds.pickFile) {
    final prompt = node.config['prompt']?.toString().trim() ?? '';
    return prompt.isNotEmpty ? prompt : 'Choose a file…';
  }
  final category = node.config[NodeFieldKeys.category]?.toString();
  if (category == GuidedEditorKeys.categoryMicrophone) {
    return 'Listening…';
  }
  if (category == GuidedEditorKeys.categoryCamera) {
    return 'Taking photo…';
  }
  return null;
}

bool _drawsOnGlasses(SimpleNode node) {
  if (node.type != NodeTypeIds.deviceControl) {
    return false;
  }
  final category = node.config[NodeFieldKeys.category]?.toString() ?? '';
  return category.isEmpty || category == GuidedEditorKeys.categoryDisplay;
}

/// Show on Glasses ran with no Halo, so its output is on the phone instead.
bool _shownOnPhone(Object? result) =>
    result is Map &&
    result[NodeOutputKeys.shownOn] == NodeOutputKeys.shownOnPhone;

String _messageFor(ProgramRunResult? result) {
  final reason = result?.reason?.trim() ?? '';
  if (reason.isNotEmpty) {
    return reason;
  }
  return result?.kind == ProgramRunFailureKind.cancelled
      ? 'Stopped.'
      : 'Something went wrong while running.';
}

RunPopupOutput _outputFrom(List<String> order, Map<String, dynamic> results) {
  String? text;
  Uint8List? image;
  Uint8List? audio;
  for (final id in order.reversed) {
    final value = results[id];
    if (value == null) {
      continue;
    }
    image ??= NodeResultMedia.extractImageBytes(value);
    if (audio == null) {
      final bytes = NodeResultMedia.extractAudioBytes(value);
      if (NodeResultMedia.hasPlayableAudioBytes(bytes)) {
        audio = bytes;
      }
    }
    if (text == null) {
      final t = NodeResultMedia.extractDisplayText(value);
      if (t.isNotEmpty) {
        text = t;
      }
    }
    if (text != null && image != null && audio != null) {
      break;
    }
  }
  return RunPopupOutput(text: text, image: image, audio: audio);
}
