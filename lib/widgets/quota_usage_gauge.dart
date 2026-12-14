import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/core/utils/subscription_access.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';

/// Daily assistant cost quota — same layout as [HaloBatteryGauge].
class QuotaUsageGauge extends ConsumerWidget {
  const QuotaUsageGauge({
    super.key,
    this.compact = false,
    this.outlined = true,
    this.onTap,
    this.expanded = false,
  });

  final bool compact;

  /// False in Settings: no neutral outline, a thin shadow instead. Warning
  /// (near limit / blocked) outlines still show.
  final bool outlined;

  /// When set, a tap calls this instead of the blocked-limit dialog, and a
  /// chevron shows [expanded]. Null keeps the default behaviour.
  final VoidCallback? onTap;

  /// Chevron state; only drawn when [onTap] is set.
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quota = ref.watch(quotaNotifierProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fillColor = _fillColor(quota: quota);
    final trackColor = scheme.onSurface.withValues(alpha: 0.12);
    final usageValue = quotaUsageProgressValue(quota.usage);
    final isBlocked = isClientQuotaBlocked(quota: quota);

    final caption = quotaUsageCaption(quota);

    final gauge = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: outlined
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.35)
            : AppColors.islandSurface(context),
        borderRadius: BorderRadius.circular(10),
        border: !outlined && !isBlocked && !quota.isNearLimit
            ? null
            : Border.all(
                color: isBlocked
                    ? scheme.error.withValues(alpha: 0.45)
                    : quota.isNearLimit
                    ? Colors.orange.withValues(alpha: 0.45)
                    : scheme.outline.withValues(alpha: 0.2),
              ),
        boxShadow: outlined
            ? null
            : const [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      child: Row(
        children: [
          Icon(Icons.schedule, size: compact ? 18 : 20, color: fillColor),
          SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      quotaUsageTitle(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      quotaUsagePercentLabel(quota.usage),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: fillColor,
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration:
                            MediaQuery.maybeDisableAnimationsOf(context) ??
                                false
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.expand_more,
                          size: compact ? 18 : 20,
                          color: scheme.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: compact ? 5 : 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: usageValue,
                    minHeight: compact ? 5 : 6,
                    backgroundColor: trackColor,
                    color: fillColor,
                  ),
                ),
                SizedBox(height: compact ? 4 : 5),
                Text(
                  caption,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: isBlocked
                        ? scheme.error
                        : scheme.onSurface.withValues(alpha: 0.55),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : double.infinity;

        final sized = SizedBox(width: maxWidth, child: gauge);

        final tap = onTap;
        if (tap != null) {
          return Semantics(
            button: true,
            expanded: expanded,
            hint: expanded ? 'Hide breakdown' : 'Show breakdown',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: tap,
              child: sized,
            ),
          );
        }

        if (!isBlocked) {
          return sized;
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            // ignore: discarded_futures
            SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true);
          },
          child: sized,
        );
      },
    );
  }

  Color _fillColor({required QuotaState quota}) {
    if (quota.shouldBlockClientInputs) {
      return Colors.red.shade600;
    }
    if (quota.isNearLimit) {
      return Colors.orange.shade700;
    }
    return Colors.green.shade600;
  }
}
