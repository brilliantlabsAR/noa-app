import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/profile/models/usage_today.dart';
import 'package:noa/features/profile/providers/usage_breakdown_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/widgets/quota_usage_gauge.dart';

/// Percent of the daily limit for one area: rounded, "<1%" for a sliver
/// above zero, null when the share cannot be shown.
String? usageAreaPercentLabel(double? share) {
  if (share == null) {
    return null;
  }
  if (share > 0 && share < 0.005) {
    return '<1%';
  }
  final pct = (share * 100).round().clamp(0, 999);
  return '$pct%';
}

/// The Settings daily usage bar. Where the server has the breakdown, a tap
/// expands today's areas right under it; elsewhere it is the plain gauge.
class SettingsUsageGauge extends ConsumerStatefulWidget {
  const SettingsUsageGauge({super.key});

  @override
  ConsumerState<SettingsUsageGauge> createState() => _SettingsUsageGaugeState();
}

class _SettingsUsageGaugeState extends ConsumerState<SettingsUsageGauge> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(usageTodayAvailableProvider.notifier).probeIfUnknown());
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(usageTodayAvailableProvider) == true;
    if (!available) {
      return const QuotaUsageGauge(compact: true, outlined: false);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        QuotaUsageGauge(
          compact: true,
          outlined: false,
          expanded: _expanded,
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        AnimatedSize(
          duration: MediaQuery.maybeDisableAnimationsOf(context) ?? false
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _expanded
              ? const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: SettingsUsageBreakdown(),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Today's usage by area (Noa, Mini-apps, Memory, Game), with the share of
/// the daily limit and the server's count line. Percentages and counts
/// only; no amounts of money.
class SettingsUsageBreakdown extends ConsumerWidget {
  const SettingsUsageBreakdown({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakdown = ref.watch(usageBreakdownProvider);
    final overLimit = ref.watch(
      quotaNotifierProvider.select((q) => q.isOverDailyLimit),
    );
    final data = breakdown.data;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final captionStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11,
      color: muted,
      height: 1.3,
    );

    final children = <Widget>[];
    if (data == null) {
      if (breakdown.loading) {
        children.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        );
      }
    } else {
      if (data.unlimited) {
        children.add(
          Text(
            'No daily limit',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        );
      }
      for (final area in data.areas) {
        if (children.isNotEmpty) {
          children.add(const SizedBox(height: 10));
        }
        children.add(_UsageAreaRow(area: area, showPercent: !data.unlimited));
      }
    }
    // Kept through a retry so the line does not flicker; areas missing
    // from a reply count as unreadable too.
    final unreadable = breakdown.stale || (data != null && data.areas.isEmpty);
    if (unreadable && (data != null || !breakdown.loading)) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: 8));
      }
      children.add(Text("Can't update right now", style: captionStyle));
    }
    // From the bar's total, which this reply was applied to: it also
    // follows a refusal and an upgrade that lifts the block.
    if (overLimit) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: 10));
      }
      children.add(_LimitReachedFooter(isMaxPlan: data?.isMaxPlan ?? false));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.islandSurface(context),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _UsageAreaRow extends StatelessWidget {
  const _UsageAreaRow({required this.area, required this.showPercent});

  final UsageArea area;
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final share = showPercent ? area.share : null;
    final percent = usageAreaPercentLabel(share);
    final detail = area.detail;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                area.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            if (percent != null) ...[
              const SizedBox(width: 8),
              Text(
                percent,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ],
          ],
        ),
        if (share != null) ...[
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: share.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: scheme.onSurface.withValues(alpha: 0.12),
              color: SettingsTheme.accent(context),
            ),
          ),
        ],
        if (detail != null) ...[
          const SizedBox(height: 3),
          Text(
            detail,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: scheme.onSurface.withValues(alpha: 0.55),
              height: 1.3,
            ),
          ),
        ],
      ],
    );
  }
}

/// Same message as the limit dialog. "See plans" only where the server
/// sells plans in the app (never on Android, never a web link) and the
/// user is not already on the top plan.
class _LimitReachedFooter extends ConsumerWidget {
  const _LimitReachedFooter({required this.isMaxPlan});

  final bool isMaxPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canSeePlans = ref.watch(noaPlanSummaryProvider) != null && !isMaxPlan;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          quotaResetCaption(limitReached: true),
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11,
            color: scheme.error,
            height: 1.3,
          ),
        ),
        if (canSeePlans)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.push(RouteConstants.plans),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text(
                'See plans',
                style: SettingsTheme.linkTitle(context)
                    .copyWith(color: AppColors.primary),
              ),
            ),
          ),
      ],
    );
  }
}
