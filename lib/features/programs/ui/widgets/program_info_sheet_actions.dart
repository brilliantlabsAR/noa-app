import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_chat_provider.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';
import 'package:noa/features/programs/services/programs_publish_service.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/program_author_artwork.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';
import 'package:noa/features/programs/ui/widgets/program_halo_result_tile.dart';
import 'package:noa/features/programs/ui/widgets/program_library_store_footer.dart';
import 'package:noa/features/programs/ui/widgets/program_publish_modal.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';
import 'package:noa/widgets/components/base_button.dart' as base;
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('ProgramInfoSheetActions');

/// Builds action buttons for the unified mini-app info sheet.
class ProgramInfoSheetActions extends ConsumerWidget {
  const ProgramInfoSheetActions({
    super.key,
    required this.program,
    required this.mode,
    this.onDelete,
    this.storeCallbacks,
    this.onDismissSheet,
  });

  final Program program;
  final ProgramGridCardMode mode;
  final VoidCallback? onDelete;
  final ProgramSheetStoreCallbacks? storeCallbacks;
  final VoidCallback? onDismissSheet;

  bool get _isForked => program.forkedFromId != null;
  bool get _isLibrary => mode == ProgramGridCardMode.library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveProgram = _isLibrary
        ? (ref.watch(programByIdProvider(program.id)) ?? program)
        : program;

    final buttons = <Widget>[];

    if (_isLibrary) {
      if (program.parentUnpublished) {
        buttons.add(
          _actionButton(
            context,
            label: 'Remove',
            fullWidth: true,
            onPressed: () => _dismissAnd(onDelete),
          ),
        );
      } else {
        // Edit / Share / Like / Update live in the sheet header icons.
        buttons.addAll([
          _actionButton(
            context,
            label: 'Duplicate',
            onPressed: () => _duplicateProgram(context, ref, liveProgram),
          ),
          _actionButton(
            context,
            label: 'Remix',
            onPressed: () => _remixProgram(context, ref, liveProgram),
          ),
          _actionButton(
            context,
            label: 'Rename',
            onPressed: () => _renameProgram(context, ref, liveProgram),
          ),
        ]);

        if (!_isForked) {
          buttons.addAll(_libraryPublishActions(context, ref, liveProgram));
        } else {
          buttons.add(_autoUpdateTile(context, ref, liveProgram));
        }
        buttons.add(
          SizedBox(
            width: double.infinity,
            child: ProgramHaloResultTile(programId: liveProgram.id),
          ),
        );

        buttons.add(
          _actionButton(
            context,
            label: _isForked ? 'Remove' : 'Delete',
            onPressed: () => _dismissAnd(onDelete),
          ),
        );
      }
    } else {
      // Store: Install / Share / Like / Remix are header icons or LIKES tile.
      return const SizedBox.shrink();
    }

    if (buttons.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(children: _actionButtonRows(buttons));
  }

  List<Widget> _actionButtonRows(List<Widget> buttons) {
    final rows = <Widget>[];
    var index = 0;
    while (index < buttons.length) {
      final current = buttons[index];
      final isFullWidth =
          current is SizedBox && current.width == double.infinity;
      if (isFullWidth) {
        rows.add(
          Padding(padding: const EdgeInsets.only(bottom: 8), child: current),
        );
        index++;
        continue;
      }

      final next = index + 1 < buttons.length ? buttons[index + 1] : null;
      final nextFull = next is SizedBox && next.width == double.infinity;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(child: current),
              if (next != null && !nextFull) ...[
                const SizedBox(width: 8),
                Expanded(child: next),
              ] else if (next == null) ...[
                const SizedBox(width: 8),
                const Expanded(child: SizedBox()),
              ],
            ],
          ),
        ),
      );
      index += next != null && !nextFull ? 2 : 1;
    }
    return rows;
  }

  static const Color _actionBlue = AppColors.primary;

  List<Widget> _libraryPublishActions(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram,
  ) {
    final phase = reviewPhaseForProgram(liveProgram);
    final isLiveOnStore = phase == ProgramStoreReviewPhase.published;

    if (isLiveOnStore) {
      // Update is a header icon; keep Unpublish here.
      return [
        _actionButton(
          context,
          label: 'Unpublish',
          onPressed: () =>
              _submitToStore(context, ref, liveProgram, isPublished: true),
        ),
      ];
    }

    return switch (phase) {
      ProgramStoreReviewPhase.approved => [
        _actionButton(
          context,
          label: 'Publish',
          onPressed: () => _submitToStore(context, ref, liveProgram),
        ),
      ],
      ProgramStoreReviewPhase.pending => [
        _actionButton(
          context,
          label: 'In review',
          color: AppColors.iconGrey,
          onPressed: () {
            showToast(
              'This mini-app is under review. You can publish after approval.',
              context,
              kind: AppToastKind.warning,
            );
          },
        ),
      ],
      ProgramStoreReviewPhase.rejected => [
        _actionButton(
          context,
          label: 'Resubmit',
          onPressed: () => _submitToStore(context, ref, liveProgram),
        ),
        if (liveProgram.publishRemark?.trim().isNotEmpty ?? false)
          _actionButton(
            context,
            label: 'Reason',
            onPressed: () => showPublishRejectionDialog(context, liveProgram),
          ),
      ],
      ProgramStoreReviewPhase.draft || ProgramStoreReviewPhase.unknown => [
        _actionButton(
          context,
          label: 'Review',
          onPressed: () => _submitToStore(context, ref, liveProgram),
        ),
      ],
      ProgramStoreReviewPhase.published => <Widget>[],
    };
  }

  Widget _autoUpdateTile(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram,
  ) {
    // Own Material: the sheet's coloured Container would otherwise hide the
    // tile's ink (debug assertion on every rebuild).
    return SizedBox(
      width: double.infinity,
      child: Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Auto-update',
            style: AppTypography.body(context, fontSize: 12),
          ),
          value: liveProgram.autoUpdate,
          onChanged: (_) async {
            final updated = liveProgram.copyWith(
              autoUpdate: !liveProgram.autoUpdate,
            );
            ref.read(programsNotifierProvider.notifier).updateProgram(updated);
            try {
              final cloud = ref.read(programsCloudServiceProvider);
              await cloud.patchProgram(liveProgram.id, {
                'autoUpdate': updated.autoUpdate,
              });
            } catch (e) {
              ref
                  .read(programsNotifierProvider.notifier)
                  .updateProgram(liveProgram);
              _log.warning('Failed to toggle autoUpdate: $e');
              if (context.mounted) {
                showToast(
                  'Failed to update auto-update setting',
                  context,
                  kind: AppToastKind.error,
                );
              }
            }
          },
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required String label,
    required VoidCallback? onPressed,
    Color color = _actionBlue,
    bool fullWidth = false,
  }) {
    return SizedBox(
      height: 40,
      width: fullWidth ? double.infinity : null,
      child: base.BaseButton(
        text: label,
        primaryColor: color,
        textColor: Colors.white,
        onPressed: onPressed,
        height: 40,
        width: double.infinity,
      ),
    );
  }

  void _dismissAnd(dynamic action) {
    onDismissSheet?.call();
    if (action is Future<void> Function()) {
      action();
    } else if (action is VoidCallback) {
      action();
    }
  }

  Future<void> _submitToStore(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram, {
    bool isPublished = false,
  }) async {
    if (!isPublished) {
      final allowed = await ref.ensureGenesisCompletedForFeature();
      if (!allowed) {
        return;
      }
    }
    if (!context.mounted) {
      return;
    }
    HapticFeedback.lightImpact();
    // Keep sheet open until modal is shown — needs a mounted context.
    await ProgramPublishModal.show(
      context,
      liveProgram,
      isPublished: isPublished,
    );
  }

  /// Genesis + capture [ProviderContainer], then dismiss sheet, then async work.
  ///
  /// Dismiss-before-async with [WidgetRef] throws after the sheet unmounts.
  Future<ProviderContainer?> _prepareDismissedAction(
    BuildContext context,
    WidgetRef ref, {
    required bool requireGenesis,
  }) async {
    if (requireGenesis) {
      final allowed = await ref.ensureGenesisCompletedForFeature();
      if (!allowed) {
        return null;
      }
    }
    if (!context.mounted) {
      return null;
    }
    final container = ProviderScope.containerOf(context);
    HapticFeedback.lightImpact();
    onDismissSheet?.call();
    return container;
  }

  Future<void> _remixProgram(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram,
  ) async {
    final container = await _prepareDismissedAction(
      context,
      ref,
      requireGenesis: true,
    );
    if (container == null) {
      return;
    }
    try {
      final publishService = container.read(programsPublishServiceProvider);
      final newProgramId = await publishService.duplicateProgram(
        programId: liveProgram.id,
      );

      final data = await container
          .read(programsRepositoryProvider)
          .getProgram(newProgramId);
      final duplicate = parseProgramFromMap(data, newProgramId);

      container.read(programsNotifierProvider.notifier).addProgram(duplicate);
      await container
          .read(programNodesNotifierProvider.notifier)
          .syncFromRemote(newProgramId);

      container.invalidate(programsCatalogLoaderProvider);

      container
          .read(programChatContextProvider.notifier)
          .setSelected(newProgramId);
      container
          .read(goRouterProvider)
          .push(RouteConstants.getProgramEditorRoute(newProgramId));
    } catch (e) {
      _log.warning('[Remix] Failed: $e');
      LocalNotification.showError(
        'Failed to remix: $e',
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _duplicateProgram(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram,
  ) async {
    final container = await _prepareDismissedAction(
      context,
      ref,
      requireGenesis: true,
    );
    if (container == null) {
      return;
    }
    try {
      final publishService = container.read(programsPublishServiceProvider);
      final newProgramId = await publishService.duplicateProgram(
        programId: liveProgram.id,
      );

      final data = await container
          .read(programsRepositoryProvider)
          .getProgram(newProgramId);
      final duplicate = parseProgramFromMap(data, newProgramId);

      container.read(programsNotifierProvider.notifier).addProgram(duplicate);
      await container
          .read(programNodesNotifierProvider.notifier)
          .syncFromRemote(newProgramId);

      container.invalidate(programsCatalogLoaderProvider);

      LocalNotification.showSuccess(
        'Duplicated as "${duplicate.name}"',
        duration: const Duration(seconds: 3),
      );
    } catch (e) {
      _log.warning('[Duplicate] Failed: $e');
      LocalNotification.showError(
        'Failed to duplicate: $e',
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _renameProgram(
    BuildContext context,
    WidgetRef ref,
    Program liveProgram,
  ) async {
    HapticFeedback.lightImpact();
    final accent = ProgramTheme.accentFallback(liveProgram.color);
    final controller = TextEditingController(text: liveProgram.name);
    String? errorText;

    final newName = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setState) {
          void submit() {
            final trimmed = controller.text.trim();
            if (trimmed.isEmpty) {
              setState(() => errorText = 'Name cannot be empty');
              return;
            }
            if (trimmed == liveProgram.name) {
              Navigator.of(ctx).pop(null);
              return;
            }
            final duplicate = ref
                .read(programsNotifierProvider.notifier)
                .isNameDuplicate(trimmed, excludeId: liveProgram.id);
            if (duplicate) {
              setState(() => errorText = 'Name already in use');
              return;
            }
            Navigator.of(ctx).pop(trimmed);
          }

          return AlertDialog(
            backgroundColor: ProgramTheme.modalBackground(ctx),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: accent, width: 2),
            ),
            title: Row(
              children: [
                ProgramAuthorArtwork(program: liveProgram, size: 32),
                const SizedBox(width: 10),
                Text(
                  'Rename',
                  style: AppTypography.statLabel(ctx, fontSize: 13),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: TextField(
                controller: controller,
                autofocus: true,
                style: AppTypography.statLabel(ctx, fontSize: 12),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 18,
                  ),
                  labelText: 'New name',
                  labelStyle: AppTypography.body(ctx).copyWith(
                    fontFamily: 'Courier',
                    color: ProgramTheme.textSecondary(ctx),
                  ),
                  errorText: errorText,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: accent.withValues(alpha: 0.5),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent, width: 2),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.red, width: 1.5),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.red, width: 2),
                  ),
                ),
                onChanged: (_) {
                  if (errorText != null) {
                    setState(() => errorText = null);
                  }
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: Text(
                  'Cancel',
                  style: AppTypography.body(ctx).copyWith(
                    fontFamily: 'Courier',
                    color: ProgramTheme.textSecondary(ctx),
                  ),
                ),
              ),
              TextButton(
                onPressed: submit,
                child: Text(
                  'Rename',
                  style: AppTypography.body(ctx).copyWith(
                    fontFamily: 'Courier',
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (newName == null || newName.isEmpty || newName == liveProgram.name) {
      return;
    }

    final updated = liveProgram.copyWith(
      name: newName,
      updatedAt: DateTime.now(),
    );
    ref.read(programsNotifierProvider.notifier).updateProgram(updated);

    try {
      final cloud = ref.read(programsCloudServiceProvider);
      await cloud.patchProgram(liveProgram.id, {'name': newName});
    } catch (e) {
      ref.read(programsNotifierProvider.notifier).updateProgram(liveProgram);
      if (context.mounted) {
        showToast('Failed to rename: $e', context, kind: AppToastKind.error);
      }
    }
  }
}
