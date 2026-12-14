import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/mini_app_run_launcher.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/mini_app_run_popup_route.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/library_run_error_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';
import 'package:noa/widgets/components/program_detail_sheet.dart';

/// Library-tab grid card: tap runs, long-press opens info sheet.
final _log = Logger('ProgramLibraryGridCard');

class ProgramLibraryGridCard extends ConsumerStatefulWidget {
  const ProgramLibraryGridCard({
    super.key,
    required this.program,
    this.onDelete,
    this.latestStoreVersion,
    this.isUpdating = false,
    this.colorIndex = 0,
  });

  final Program program;

  /// Position in the list: picks the row colour.
  final int colorIndex;
  final VoidCallback? onDelete;
  final String? latestStoreVersion;
  final bool isUpdating;

  @override
  ConsumerState<ProgramLibraryGridCard> createState() =>
      _ProgramLibraryGridCardState();
}

class _ProgramLibraryGridCardState
    extends ConsumerState<ProgramLibraryGridCard> {
  bool _loading = false;

  Future<void> _onPlayTap() async {
    if (_loading) {
      return;
    }

    HapticFeedback.mediumImpact();
    ref
        .read(libraryRunErrorProvider.notifier)
        .clearOnInteraction(widget.program.id);

    // Another mini-app is preparing or running: show that one instead of a
    // refusal.
    final status = ref.read(programRunStatusProvider);
    final executor = ref.read(simpleProgramExecutorProvider);
    final runningId = status != null && status.isActive
        ? status.programId
        : executor.isRunActive
        ? ref.read(simpleExecutionStateNotifierProvider).programId
        : null;
    if (runningId != null) {
      _log.info(
        '[RUN_POPUP] tap ${widget.program.id} — $runningId is active, '
        'opening its popup',
      );
      MiniAppRunLauncher.open(context, runningId);
      return;
    }
    _log.info('[RUN_POPUP] tap ${widget.program.id} — run');

    final container = ProviderScope.containerOf(context, listen: false);
    MiniAppRunLauncher.open(context, widget.program.id);
    setState(() => _loading = true);

    try {
      final result = await MiniAppRunLauncher.run(container, widget.program.id);
      if (!mounted) {
        return;
      }
      if (result.isFailure) {
        // The popup shows the reason; the card keeps an error mark.
        ref
            .read(libraryRunErrorProvider.notifier)
            .setError(
              programId: widget.program.id,
              message: result.displayMessage(programName: widget.program.name),
            );
      } else if (result.ok) {
        ref.read(libraryRunErrorProvider.notifier).clear();
      }
    } catch (e) {
      if (mounted) {
        ref
            .read(libraryRunErrorProvider.notifier)
            .setError(
              programId: widget.program.id,
              message: '${widget.program.name}: Execution failed: $e',
            );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// Running card: reopen its popup (Stop lives there).
  void _onRunningTap() {
    HapticFeedback.selectionClick();
    MiniAppRunLauncher.open(context, widget.program.id);
  }

  void _openInfoSheet(BuildContext context, Program program) {
    HapticFeedback.mediumImpact();
    ref.read(libraryRunErrorProvider.notifier).clearOnInteraction(program.id);
    ProgramDetailSheet.show(
      context,
      program: program,
      mode: ProgramGridCardMode.library,
      onDelete: widget.onDelete,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(simpleExecutionStateNotifierProvider, (previous, next) {
      if (!mounted) {
        return;
      }
      final wasRunningThisProgram =
          previous?.isRunning == true &&
          previous?.programId == widget.program.id;
      if (wasRunningThisProgram && !next.isRunning && _loading) {
        setState(() => _loading = false);
      }
    });

    final program =
        ref.watch(programByIdProvider(widget.program.id)) ?? widget.program;
    final execState = ref.watch(simpleExecutionStateNotifierProvider);
    final isRunning = execState.isRunning && execState.programId == program.id;
    final runError = ref.watch(libraryRunErrorProvider);
    final isError = runError?.programId == program.id;

    final latest = widget.latestStoreVersion;
    final installedVersion = program.forkedFromVersion ?? program.version;
    final hasUpdate =
        program.forkedFromId != null &&
        latest != null &&
        latest.isNotEmpty &&
        installedVersion.isNotEmpty &&
        latest != installedVersion &&
        !program.autoUpdate;

    final showTag = hasUpdate || program.parentUnpublished;
    return ProgramGridCard(
      program: program,
      mode: ProgramGridCardMode.library,
      colorIndex: widget.colorIndex,
      isRunning: isRunning,
      isLoading: _loading || widget.isUpdating,
      isError: isError,
      onTap: isRunning ? _onRunningTap : _onPlayTap,
      onLongPress: () => _openInfoSheet(context, program),
      artworkHeroTag: miniAppArtworkHeroTag(program.id),
      tag: showTag
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: program.parentUnpublished
                    ? Colors.black.withValues(alpha: 0.72)
                    : AppColors.primary.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                program.parentUnpublished
                    ? 'Unavailable'
                    : (widget.isUpdating ? 'Updating…' : 'Update'),
                style: ProgramTheme.chipLabel(context).copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            )
          : null,
    );
  }
}
