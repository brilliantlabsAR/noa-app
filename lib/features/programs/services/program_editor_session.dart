import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';

final _log = Logger('ProgramEditorSession');

/// Clears ephemeral node-run outputs for guided edit/create sessions.
///
/// Results are only needed while the user is in the program editor (pickers,
/// output panel, auto-wire). They must not accumulate across apps or visits.
abstract final class ProgramEditorSession {
  ProgramEditorSession._();

  /// Clears run outputs while the editor widget is still mounted.
  static void clearExecutionCache(WidgetRef ref) {
    clearExecutionCacheForContainer(
      ProviderScope.containerOf(ref.context, listen: false),
    );
  }

  static void clearExecutionCacheForContainer(ProviderContainer container) {
    container.read(simpleExecutionResultsProvider.notifier).clearAll();
    container.read(simpleProgramExecutorProvider).clearSession();
    _log.fine('Cleared guided editor execution cache');
  }
}
