import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/providers/run_popup_open_provider.dart';
import 'package:noa/features/programs/services/program_run_preparer.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/mini_app_run_popup_route.dart';

final _log = Logger('MiniAppRunLauncher');

/// Opens the run popup and runs mini-apps from the Library.
///
/// Uses the app's [ProviderContainer], not a card's `ref`: the card can scroll
/// away (and dispose) while its run and popup are still going.
abstract final class MiniAppRunLauncher {
  /// Shows the popup for [programId] unless it is already on screen.
  static void open(BuildContext context, String programId) {
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(runPopupOpenProvider) == programId) {
      return;
    }
    _log.info('[RUN_POPUP] open $programId');
    container.read(runPopupOpenProvider.notifier).opened(programId);
    unawaited(
      showMiniAppRunPopup(
        context,
        programId: programId,
        onStop: () {
          _log.info('[RUN_POPUP] stop tapped $programId');
          container
              .read(simpleExecutionStateNotifierProvider.notifier)
              .stopExecution();
        },
        onRunAgain: () => unawaited(run(container, programId)),
      ).whenComplete(() {
        _log.info('[RUN_POPUP] closed $programId');
        container.read(runPopupOpenProvider.notifier).closed(programId);
      }),
    );
  }

  /// Full run; errors show in the popup, so no toast here.
  static Future<ProgramRunResult> run(
    ProviderContainer container,
    String programId,
  ) {
    return container
        .read(programRunPreparerProvider)
        .runFull(
          programId,
          syncFromRemote: true,
          showValidationNotification: false,
        );
  }
}
