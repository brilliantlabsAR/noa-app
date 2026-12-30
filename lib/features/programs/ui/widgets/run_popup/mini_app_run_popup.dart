import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/teleprompter/teleprompter_live_card.dart';
import 'package:noa/features/programs/ui/widgets/captions/live_captions_live_card.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_chrome.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_output.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_steps.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';

/// Centre card for one mini-app run: artwork, live steps, then the output or
/// the error. Reads run state only; the route that shows it owns the actions.
class MiniAppRunPopup extends ConsumerWidget {
  const MiniAppRunPopup({
    super.key,
    required this.programId,
    required this.onClose,
    required this.onStop,
    required this.onRunAgain,
    this.heroTag,
  });

  final String programId;

  /// Shared with the Library card artwork (see `miniAppArtworkHeroTag`).
  final Object? heroTag;
  final VoidCallback onClose;
  final VoidCallback onStop;
  final VoidCallback onRunAgain;

  static const double maxWidth = 380;
  static const double sideGutter = 16;
  static const double maxHeightFraction = 0.8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programByIdProvider(programId));
    final status = ref.watch(
      programRunStatusProvider.select(
        (s) => s?.programId == programId ? s : null,
      ),
    );
    final currentNodeId = ref.watch(
      simpleExecutionStateNotifierProvider.select(
        (s) => s.programId == programId ? s.currentlyRunningNodeId : null,
      ),
    );
    final graph = ref.watch(simpleGraphProvider(programId));
    final results = ref.watch(simpleExecutionResultsProvider);

    final view = buildRunPopupView(
      status: status,
      graph: graph,
      currentNodeId: currentNodeId,
      results: results,
    );

    final size = MediaQuery.sizeOf(context);
    final width = (size.width - sideGutter * 2).clamp(0.0, maxWidth);

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Material(
      type: MaterialType.transparency,
      child:
          Container(
                width: width,
                constraints: BoxConstraints(
                  maxHeight: size.height * maxHeightFraction,
                ),
                decoration: BoxDecoration(
                  color: ProgramTheme.modalBackground(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RunPopupHeader(
                      program: program,
                      view: view,
                      startedAt: status?.startedAt,
                      onClose: onClose,
                      heroTag: heroTag,
                    ),
                    Divider(height: 1, color: ProgramTheme.divider(context)),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RunPopupSteps(steps: view.steps, results: results),
                            if (view.phase == RunPopupPhase.running)
                              const TeleprompterLiveCard(),
                            if (view.phase == RunPopupPhase.running)
                              const LiveCaptionsLiveCard(),
                            if (view.message != null) ...[
                              const SizedBox(height: 10),
                              RunPopupMessage(
                                text: view.message!,
                                isError: view.phase == RunPopupPhase.failed,
                              ),
                            ],
                            if (view.phase == RunPopupPhase.succeeded) ...[
                              const SizedBox(height: 12),
                              RunPopupOutputView(
                                output: view.output,
                                showsOnGlasses: view.showsOnGlasses,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    RunPopupFooter(
                      phase: view.phase,
                      onClose: onClose,
                      onStop: onStop,
                      onRunAgain: onRunAgain,
                      canRetry: view.canRetry,
                    ),
                  ],
                ),
              )
              .animate(
                target: view.phase == RunPopupPhase.failed && !reduceMotion
                    ? 1
                    : 0,
              )
              .shake(hz: 5, offset: const Offset(7, 0), duration: 420.ms),
    );
  }
}
