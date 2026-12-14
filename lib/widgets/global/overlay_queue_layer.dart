import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/widgets/avatar_callout_bubble.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/services/overlay_coordinator.dart';
import 'package:noa/services/overlay_gate.dart';
import 'package:noa/widgets/global/header_system.dart';

/// Under the header, top right: the chip for overlays waiting their turn and
/// the "Leave?" confirm when the user taps it while something is mid-action.
/// Paints nothing (and takes no taps) when the queue is empty. Must sit in
/// the shell Stack above UniversalInteractionOverlay and below the chat input.
class OverlayQueueLayer extends ConsumerWidget {
  const OverlayQueueLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueLength = ref.watch(
      overlayCoordinatorProvider.select((s) => s.queue.length),
    );
    final headLabel = ref.watch(
      overlayCoordinatorProvider.select(
        (s) => s.queue.isEmpty ? null : s.queue.first.label,
      ),
    );
    final leaveLabel = ref.watch(
      overlayCoordinatorProvider.select((s) => s.awaitingLeave?.label),
    );
    final headerBottom =
        ref.watch(pageBoundsProvider.select((b) => b.headerRect?.bottom)) ??
        HeaderSystem.calculateTotalHeaderHeight(context);

    final showChip = headLabel != null;
    final showLeave = leaveLabel != null;

    return Positioned(
      top: headerBottom + 8,
      left: 16,
      right: 16,
      child: IgnorePointer(
        ignoring: !showChip && !showLeave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: showChip
                  ? _QueueChip(
                      key: const ValueKey('overlay_queue_chip'),
                      label: InteractionConstants.overlayQueueChip(
                        headLabel,
                        queueLength - 1,
                      ),
                      onTap: () {
                        final queue = ref
                            .read(overlayCoordinatorProvider)
                            .queue;
                        if (queue.isEmpty) {
                          // Drained between the frame and the tap.
                          return;
                        }
                        ref
                            .read(overlayCoordinatorProvider.notifier)
                            .requestOpen(
                              queue.first,
                              source: OverlayOpenSource.userTap,
                            );
                      },
                    )
                  : const SizedBox.shrink(),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: showLeave
                  ? Padding(
                      key: const ValueKey('overlay_leave_confirm'),
                      padding: const EdgeInsets.only(top: 8),
                      child: _LeaveConfirm(nextLabel: leaveLabel),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueChip extends StatelessWidget {
  const _QueueChip({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.6,
          ),
          child: AvatarCalloutBubble(
            isBlue: true,
            showTail: false,
            borderRadius: 14,
            borderWidth: 1,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: AvatarCalloutBubble.text(context, isBlue: true),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(
                      context,
                      fontSize: AppConstants.getResponsiveFontSize(13, context),
                      fontWeight: FontWeight.w600,
                      color: AvatarCalloutBubble.text(context, isBlue: true),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LeaveConfirm extends ConsumerWidget {
  const _LeaveConfirm({required this.nextLabel});

  final String nextLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textColor = AvatarCalloutBubble.text(context, isBlue: false);
    final actionStyle = AppTypography.body(
      context,
      fontSize: AppConstants.getResponsiveFontSize(14, context),
      fontWeight: FontWeight.w700,
      color: AppColors.primary,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.8,
      ),
      child: AvatarCalloutBubble(
        isBlue: false,
        showTail: false,
        borderRadius: 14,
        borderWidth: 1,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              InteractionConstants.overlayLeaveQuestion(nextLabel),
              style: AppTypography.body(
                context,
                fontSize: AppConstants.getResponsiveFontSize(14, context),
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ConfirmAction(
                  label: InteractionConstants.overlayLeaveCancel,
                  style: actionStyle.copyWith(color: textColor),
                  onTap: () => ref
                      .read(overlayCoordinatorProvider.notifier)
                      .cancelLeave(),
                ),
                const SizedBox(width: 20),
                _ConfirmAction(
                  label: InteractionConstants.overlayLeaveConfirm,
                  style: actionStyle,
                  onTap: () => ref
                      .read(overlayCoordinatorProvider.notifier)
                      .confirmLeave(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmAction extends StatelessWidget {
  const _ConfirmAction({
    required this.label,
    required this.style,
    required this.onTap,
  });

  final String label;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text(label, style: style),
        ),
      ),
    );
  }
}
