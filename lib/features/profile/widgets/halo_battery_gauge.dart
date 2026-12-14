import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/halo_battery_constants.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Compact Halo battery gauge for settings and connection panels.
class HaloBatteryGauge extends StatelessWidget {
  const HaloBatteryGauge({
    super.key,
    required this.percent,
    this.isCharging = false,
    this.compact = false,
    this.outlined = true,
  });

  /// Battery level 0–100, or `null` while waiting for the first BLE report.
  final int? percent;

  /// True when Halo reported it is on the charger.
  final bool isCharging;

  /// Smaller layout for tight rows (e.g. beside connection status).
  final bool compact;

  /// False in Settings: no neutral outline, a thin shadow instead. The
  /// low-battery outline still shows.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final level = percent;
    final isLow =
        level != null &&
        level <= HaloBatteryConstants.lowBatteryThresholdPercent;
    final fillColor = _fillColor(level);
    final trackColor = scheme.onSurface.withValues(alpha: 0.12);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : double.infinity;

        return Container(
          width: maxWidth,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: outlined
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.35)
                : AppColors.islandSurface(context),
            borderRadius: BorderRadius.circular(10),
            border: !outlined && !isLow
                ? null
                : Border.all(
                    color: isLow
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
              Icon(
                _batteryIcon(level),
                size: compact ? 18 : 20,
                color: fillColor,
              ),
              SizedBox(width: compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          isCharging ? 'Charging' : 'Battery',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          level != null ? '$level%' : 'Checking…',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: fillColor,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 5 : 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: level != null ? level / 100.0 : null,
                        minHeight: compact ? 5 : 6,
                        backgroundColor: trackColor,
                        color: fillColor,
                      ),
                    ),
                    if (!compact && isCharging && level != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Plugged in',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          color: scheme.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ] else if (!compact && level == null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Reading the level from Halo…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          color: scheme.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _fillColor(int? level) {
    if (level == null) {
      return Colors.grey;
    }
    if (level <= HaloBatteryConstants.lowBatteryThresholdPercent) {
      return Colors.red.shade600;
    }
    if (level <= 50) {
      return Colors.orange.shade700;
    }
    return Colors.green.shade600;
  }

  IconData _batteryIcon(int? level) {
    if (isCharging) {
      return Icons.battery_charging_full_rounded;
    }
    if (level == null) {
      return Icons.battery_unknown_rounded;
    }
    if (level <= 10) {
      return Icons.battery_0_bar_rounded;
    }
    if (level <= 30) {
      return Icons.battery_2_bar_rounded;
    }
    if (level <= 60) {
      return Icons.battery_4_bar_rounded;
    }
    if (level <= 85) {
      return Icons.battery_5_bar_rounded;
    }
    return Icons.battery_full_rounded;
  }
}
