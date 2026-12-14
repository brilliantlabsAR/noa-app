import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_chat_provider.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';
import 'package:noa/features/programs/ui/widgets/program_publish_modal.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';
import 'package:noa/features/programs/utils/program_report.dart';
import 'package:noa/features/programs/utils/program_share.dart';
import 'package:noa/features/programs/utils/program_store_install_status.dart';
import 'package:noa/widgets/components/base_context_menu.dart';

/// Compact header icons for [ProgramDetailSheet] (Install/Share or Edit/Share/Update).
class ProgramDetailSheetHeaderActions extends ConsumerWidget {
  const ProgramDetailSheetHeaderActions({
    super.key,
    required this.program,
    required this.mode,
    this.storeCallbacks,
    this.onDismissSheet,
  });

  final Program program;
  final ProgramGridCardMode mode;
  final ProgramSheetStoreCallbacks? storeCallbacks;
  final VoidCallback? onDismissSheet;

  bool get _isStore => mode == ProgramGridCardMode.store;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final iconColor = ProgramTheme.textPrimary(context);
    final children = <Widget>[];

    if (_isStore) {
      final installStatus = storeCallbacks?.installStatus?.status;
      final alreadyInstalled =
          installStatus == ProgramStoreInstallStatus.downloaded ||
          installStatus == ProgramStoreInstallStatus.owned;
      final installing = installStatus == ProgramStoreInstallStatus.installing;
      children.add(
        _HeaderIconButton(
          tooltip: _installTooltip,
          icon: _installIcon,
          color: alreadyInstalled || installing
              ? iconColor.withValues(alpha: 0.45)
              : iconColor,
          onPressed: (alreadyInstalled || installing)
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onDismissSheet?.call();
                  final action = storeCallbacks?.onInstall;
                  if (action != null) {
                    action();
                  }
                },
        ),
      );
      children.add(
        _HeaderIconButton(
          tooltip: 'Share',
          icon: Icons.ios_share,
          color: iconColor,
          onPressed: () => _onShare(context, forceStoreId: true),
        ),
      );
      // Someone else's listing only: ⋯ → Report (same menu as Library).
      if (installStatus != ProgramStoreInstallStatus.owned) {
        children.add(
          Builder(
            builder: (buttonContext) => _HeaderIconButton(
              tooltip: 'More',
              icon: Icons.more_horiz,
              color: iconColor,
              onPressed: () => _showStoreMenu(context, buttonContext, ref),
            ),
          ),
        );
      }
    } else {
      children.add(
        _HeaderIconButton(
          tooltip: 'Edit',
          icon: Icons.edit_outlined,
          color: iconColor,
          onPressed: () {
            HapticFeedback.lightImpact();
            onDismissSheet?.call();
            ref
                .read(programChatContextProvider.notifier)
                .setSelected(program.id);
            context.push(RouteConstants.getProgramEditorRoute(program.id));
          },
        ),
      );
      if (programIsShareable(program)) {
        children.add(
          _HeaderIconButton(
            tooltip: 'Share',
            icon: Icons.ios_share,
            color: iconColor,
            onPressed: () => _onShare(context),
          ),
        );
      }
      final phase = reviewPhaseForProgram(program);
      if (phase == ProgramStoreReviewPhase.published) {
        children.add(
          _HeaderIconButton(
            tooltip: 'Update',
            icon: Icons.system_update_alt_rounded,
            color: AppColors.primary,
            onPressed: () => _onUpdate(context, ref),
          ),
        );
      }
    }

    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          children[i],
        ],
      ],
    );
  }

  String get _installTooltip {
    final status = storeCallbacks?.installStatus?.status;
    return switch (status) {
      ProgramStoreInstallStatus.updateAvailable => 'Update',
      ProgramStoreInstallStatus.downloaded ||
      ProgramStoreInstallStatus.owned => 'Installed',
      ProgramStoreInstallStatus.installing => 'Installing…',
      _ => 'Install',
    };
  }

  IconData get _installIcon {
    final status = storeCallbacks?.installStatus?.status;
    return switch (status) {
      ProgramStoreInstallStatus.updateAvailable =>
        Icons.system_update_alt_rounded,
      ProgramStoreInstallStatus.downloaded ||
      ProgramStoreInstallStatus.owned => Icons.check_circle_outline,
      ProgramStoreInstallStatus.installing => Icons.downloading,
      _ => Icons.download_rounded,
    };
  }

  /// ⋯ on a Store listing, anchored under the button.
  void _showStoreMenu(
    BuildContext context,
    BuildContext buttonContext,
    WidgetRef ref,
  ) {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(buttonContext).context.findRenderObject() as RenderBox?;
    var position = const Offset(40, 120);
    if (box != null && overlay != null) {
      final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
      position = Offset(topLeft.dx, topLeft.dy + box.size.height);
    }
    BaseContextMenu.show(
      context: buttonContext,
      position: position,
      items: [
        BaseContextMenuItem(
          label: 'Report',
          icon: Icons.outlined_flag,
          onTap: () => unawaited(_onReport(context, ref)),
        ),
      ],
    );
  }

  Future<void> _onReport(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    final sent = await reportStoreProgram(
      context,
      ref,
      storeProgramId: program.id,
      name: program.name,
      description: program.description,
      installedCopy: storeCallbacks?.installStatus?.installedCopy,
    );
    if (sent) {
      onDismissSheet?.call();
    }
  }

  Future<void> _onShare(
    BuildContext context, {
    bool forceStoreId = false,
  }) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final ok = await shareProgram(
      program,
      sharePositionOrigin: origin,
      forceProgramId: forceStoreId ? program.id : null,
    );
    if (!ok && context.mounted) {
      showToast(
        'This mini-app cannot be shared yet',
        context,
        kind: AppToastKind.warning,
      );
    }
  }

  Future<void> _onUpdate(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    onDismissSheet?.call();
    final allowed = await ref.ensureGenesisCompletedForFeature();
    if (!allowed) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    await ProgramPublishModal.show(context, program, isPublished: false);
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.onPressed,
    required this.color,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 22, color: color),
          ),
        ),
      ),
    );
  }
}
