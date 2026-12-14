import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

void main() {
  group('ProgramRunResult', () {
    test('Stop and busy are not failures', () {
      expect(const ProgramRunResult.cancelled().isFailure, isFalse);
      expect(const ProgramRunResult.busy().isFailure, isFalse);
      expect(const ProgramRunResult.success().isFailure, isFalse);
    });

    test('execution, validation and bluetooth are failures', () {
      for (final kind in [
        ProgramRunFailureKind.execution,
        ProgramRunFailureKind.validation,
        ProgramRunFailureKind.bluetooth,
        ProgramRunFailureKind.tooLarge,
      ]) {
        expect(ProgramRunResult(ok: false, kind: kind).isFailure, isTrue);
      }
    });
  });

  group('ProgramRunStatusNotifier', () {
    late ProviderContainer container;
    late ProgramRunStatusNotifier notifier;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
      notifier = container.read(programRunStatusProvider.notifier);
    });

    ProgramRunStatus? status() => container.read(programRunStatusProvider);

    test(
      'preparing → running keeps the start time, finished stores result',
      () {
        final run = notifier.preparing('a');
        final startedAt = status()!.startedAt;
        notifier.running(run);
        expect(status()!.phase, ProgramRunPhase.running);
        expect(status()!.startedAt, startedAt);
        expect(notifier.hasActiveRun, isTrue);

        notifier.finished(run, const ProgramRunResult.success());
        expect(status()!.phase, ProgramRunPhase.finished);
        expect(status()!.isActive, isFalse);
        expect(status()!.result!.ok, isTrue);
        expect(status()!.startedAt, startedAt);
        expect(notifier.hasActiveRun, isFalse);
      },
    );

    test('preparing counts as an active run', () {
      notifier.preparing('a');
      expect(notifier.hasActiveRun, isTrue);
    });

    test('a stopped run cannot overwrite the next run of the same app', () {
      final first = notifier.preparing('a');
      notifier.running(first);
      notifier.stopRequested();
      expect(status()!.result!.kind, ProgramRunFailureKind.cancelled);

      final second = notifier.preparing('a');
      notifier.running(second);
      // The first run finally unwinds.
      notifier.finished(
        first,
        const ProgramRunResult.cancelled(reason: 'Stopped.'),
      );
      expect(status()!.runId, second);
      expect(status()!.phase, ProgramRunPhase.running);
    });

    test('Stop during preparing ends the run; running is then ignored', () {
      final run = notifier.preparing('a');
      notifier.stopRequested();
      expect(notifier.isCurrent(run), isFalse);
      notifier.running(run);
      expect(status()!.phase, ProgramRunPhase.finished);
    });

    test('Stop with no active run does nothing', () {
      final run = notifier.preparing('a');
      notifier.finished(run, const ProgramRunResult.success());
      notifier.stopRequested();
      expect(status()!.result!.ok, isTrue);
    });
  });
}
