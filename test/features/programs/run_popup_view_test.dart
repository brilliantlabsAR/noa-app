import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';

const _camera = SimpleNode(
  id: 'cam',
  type: 'deviceControl',
  label: 'Camera',
  config: {'category': 'camera'},
  position: Offset(0, 0),
);
const _ai = SimpleNode(
  id: 'ai',
  type: 'noaAi',
  label: 'Make it Ghibli',
  position: Offset(0, 100),
);
const _display = SimpleNode(
  id: 'show',
  type: 'deviceControl',
  label: 'Show',
  config: {'category': 'display'},
  position: Offset(0, 200),
);
const _graph = SimpleGraph(
  nodes: [_camera, _ai, _display],
  edges: [
    SimpleEdge(from: 'cam', to: 'ai'),
    SimpleEdge(from: 'ai', to: 'show'),
  ],
);

final _started = DateTime(2026, 9, 23, 12);

ProgramRunStatus _status(ProgramRunPhase phase, [ProgramRunResult? result]) {
  return ProgramRunStatus(
    runId: 1,
    programId: 'p',
    phase: phase,
    startedAt: _started,
    result: result,
  );
}

Map<RunStepState, List<String>> _byState(RunPopupView view) {
  final out = <RunStepState, List<String>>{};
  for (final s in view.steps) {
    out.putIfAbsent(s.state, () => []).add(s.nodeId);
  }
  return out;
}

void main() {
  group('buildRunPopupView', () {
    test('preparing ignores results left from the previous run', () {
      final view = buildRunPopupView(
        status: _status(ProgramRunPhase.preparing),
        graph: _graph,
        currentNodeId: null,
        results: {'cam': {}, 'ai': {}, 'show': {}},
      );
      expect(view.phase, RunPopupPhase.preparing);
      expect(_byState(view), {
        RunStepState.waiting: ['cam', 'ai', 'show'],
      });
    });

    test('running marks done, current and waiting steps', () {
      final view = buildRunPopupView(
        status: _status(ProgramRunPhase.running),
        graph: _graph,
        currentNodeId: 'ai',
        results: {
          'cam': {'imageBytes': 'x'},
        },
      );
      expect(view.phase, RunPopupPhase.running);
      expect(_byState(view), {
        RunStepState.done: ['cam'],
        RunStepState.running: ['ai'],
        RunStepState.waiting: ['show'],
      });
    });

    test('camera step says what it is doing while it runs', () {
      final view = buildRunPopupView(
        status: _status(ProgramRunPhase.running),
        graph: _graph,
        currentNodeId: 'cam',
        results: const {},
      );
      expect(view.steps.first.activity, 'Taking photo…');
      expect(view.steps[1].activity, isNull);
    });

    test('failure marks the failed step and carries the reason', () {
      final view = buildRunPopupView(
        status: _status(
          ProgramRunPhase.finished,
          const ProgramRunResult(
            ok: false,
            reason: "Couldn't reach the server",
            nodeId: 'ai',
            kind: ProgramRunFailureKind.execution,
          ),
        ),
        graph: _graph,
        currentNodeId: null,
        results: {'cam': {}},
      );
      expect(view.phase, RunPopupPhase.failed);
      expect(view.message, "Couldn't reach the server");
      expect(_byState(view), {
        RunStepState.done: ['cam'],
        RunStepState.failed: ['ai'],
        RunStepState.notReached: ['show'],
      });
    });

    test('a too-large failure offers no Retry, other failures do', () {
      RunPopupView viewFor(ProgramRunFailureKind kind) => buildRunPopupView(
        status: _status(
          ProgramRunPhase.finished,
          ProgramRunResult(
            ok: false,
            reason: 'Noa AI — This recording is too long to send.',
            nodeId: 'ai',
            kind: kind,
          ),
        ),
        graph: _graph,
        currentNodeId: null,
        results: {'cam': {}},
      );
      final tooLarge = viewFor(ProgramRunFailureKind.tooLarge);
      expect(tooLarge.phase, RunPopupPhase.failed);
      expect(tooLarge.canRetry, isFalse);
      expect(viewFor(ProgramRunFailureKind.execution).canRetry, isTrue);
    });

    test('Stop is its own phase, not a failure', () {
      final view = buildRunPopupView(
        status: _status(
          ProgramRunPhase.finished,
          const ProgramRunResult.cancelled(reason: 'Stopped.'),
        ),
        graph: _graph,
        currentNodeId: null,
        results: {'cam': {}},
      );
      expect(view.phase, RunPopupPhase.stopped);
      expect(view.message, 'Stopped.');
      expect(_byState(view)[RunStepState.failed], isNull);
    });

    test('success picks the newest text and image as output', () {
      final png = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0, //
      ]);
      final view = buildRunPopupView(
        status: _status(
          ProgramRunPhase.finished,
          const ProgramRunResult.success(),
        ),
        graph: _graph,
        currentNodeId: null,
        results: {
          'cam': {'imageBytes': png},
          'ai': {'text': 'A quiet Ghibli street.'},
          'show': {'success': true},
        },
      );
      expect(view.phase, RunPopupPhase.succeeded);
      expect(view.output.text, 'A quiet Ghibli street.');
      expect(view.output.image, png);
      expect(view.showsOnGlasses, isTrue);
    });

    test('no status yet reads as preparing', () {
      final view = buildRunPopupView(
        status: null,
        graph: _graph,
        currentNodeId: null,
        results: const {},
      );
      expect(view.phase, RunPopupPhase.preparing);
    });
  });
}
