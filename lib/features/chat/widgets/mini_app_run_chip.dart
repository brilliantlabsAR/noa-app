import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/providers/run_popup_request_provider.dart';
import 'package:noa/features/programs/services/program_run_result.dart';

/// Small status line in the open chat while a mini app runs ("Running Sign
/// Reader…"), so a run Noa started is visible without leaving the chat.
/// "View" opens the run on the Mini Apps page. After the run ends it reads
/// finished / stopped for a few seconds, then goes away.
class MiniAppRunChip extends ConsumerStatefulWidget {
  const MiniAppRunChip({super.key});

  static const Duration lingerAfterEnd = Duration(seconds: 4);

  @override
  ConsumerState<MiniAppRunChip> createState() => _MiniAppRunChipState();
}

class _MiniAppRunChipState extends ConsumerState<MiniAppRunChip> {
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  bool _visible(ProgramRunStatus? status) {
    if (status == null) {
      return false;
    }
    if (status.isActive) {
      return true;
    }
    final finishedAt = status.finishedAt;
    if (finishedAt == null) {
      return false;
    }
    final left =
        MiniAppRunChip.lingerAfterEnd - DateTime.now().difference(finishedAt);
    if (left <= Duration.zero) {
      return false;
    }
    _hideTimer?.cancel();
    _hideTimer = Timer(left, () {
      if (mounted) {
        setState(() {});
      }
    });
    return true;
  }

  void _view(String programId) {
    HapticFeedback.lightImpact();
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
    context.go(RouteConstants.tools);
    ref.read(runPopupRequestProvider.notifier).request(programId);
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(programRunStatusProvider);
    final visible = _visible(status);
    final name = status == null
        ? ''
        : ref.watch(programByIdProvider(status.programId))?.name.trim() ?? '';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(sizeFactor: animation, child: child),
      ),
      child: !visible
          ? const SizedBox(key: ValueKey('none'), width: double.infinity)
          : _Chip(
              key: ValueKey('run-${status!.runId}'),
              label: _label(status, name.isEmpty ? 'Mini app' : name),
              leading: _leading(status),
              onView: status.isActive || (status.result?.isFailure ?? false)
                  ? () => _view(status.programId)
                  : null,
            ),
    );
  }

  static String _label(ProgramRunStatus status, String name) {
    switch (status.phase) {
      case ProgramRunPhase.preparing:
        return 'Starting $name…';
      case ProgramRunPhase.running:
        return 'Running $name…';
      case ProgramRunPhase.finished:
        final result = status.result;
        if (result == null || result.ok) {
          return '$name finished';
        }
        if (result.kind == ProgramRunFailureKind.cancelled) {
          return '$name stopped';
        }
        return "$name didn't finish";
    }
  }

  static Widget _leading(ProgramRunStatus status) {
    if (status.isActive) {
      return const SizedBox.square(
        dimension: 12,
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          color: AppColors.primary,
        ),
      );
    }
    final failed = status.result?.isFailure ?? false;
    return Icon(
      failed ? Icons.error_outline_rounded : Icons.check_rounded,
      size: 14,
      color: failed ? AppColors.micError : AppColors.primary,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.leading,
    required this.onView,
  });

  final String label;
  final Widget leading;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    final textStyle = ChatTheme.thinkingLabel(context)
        .copyWith(color: AppColors.islandTextPrimary(context));
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 6, bottom: 4),
        padding: EdgeInsets.fromLTRB(10, 4, onView == null ? 12 : 4, 4),
        decoration: BoxDecoration(
          color: AppColors.islandSurface(context),
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textStyle,
              ),
            ),
            if (onView != null) ...[
              const SizedBox(width: 4),
              TextButton(
                onPressed: onView,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  minimumSize: const Size(44, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'View',
                  style: textStyle.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
