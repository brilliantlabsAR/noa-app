import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/chat/providers/mini_app_run_chip_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

void main() {
  test('shown while a run is active, then for the linger time', () {
    fakeAsync((async) {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final seen = <bool>[];
      container.listen(
        miniAppRunChipVisibleProvider,
        (_, next) => seen.add(next),
        fireImmediately: true,
      );
      expect(seen.last, isFalse);

      final runs = container.read(programRunStatusProvider.notifier);
      final runId = runs.preparing('app');
      async.flushMicrotasks();
      expect(container.read(miniAppRunChipVisibleProvider), isTrue);

      runs.finished(runId, const ProgramRunResult.success());
      async.flushMicrotasks();
      expect(container.read(miniAppRunChipVisibleProvider), isTrue);

      async.elapse(
        MiniAppRunChipVisibleNotifier.lingerAfterEnd +
            const Duration(milliseconds: 50),
      );
      expect(seen.last, isFalse);
    });
  });
}
