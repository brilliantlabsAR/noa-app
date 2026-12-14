import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Bluetooth pairing modal styling.
abstract final class BluetoothTheme {
  static TextStyle modalTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 18);

  static TextStyle modalSubtitle(BuildContext context) =>
      AppTypography.body(context, color: AppColors.textSecondary(context));

  static TextStyle stepTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 14);

  static TextStyle stepBody(BuildContext context) =>
      AppTypography.body(context);

  static TextStyle deviceName(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w700);

  static TextStyle deviceMeta(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle errorText(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: AppColors.accent);

  static TextStyle progressLabel(BuildContext context) =>
      AppTypography.bodySmall(context);

  static Color scanPulse(BuildContext context) => AppColors.primary;

  static TextStyle connectionSuccessTitle(
    BuildContext context, {
    required bool hasFaults,
  }) => AppTypography.pageTitle(
    context,
    fontSize: 18,
  ).copyWith(color: hasFaults ? Colors.orange : Colors.green);

  static TextStyle connectionSuccessSubtitle(BuildContext context) =>
      AppTypography.body(
        context,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
      );

  static TextStyle connectionDeviceName(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.bold, fontSize: 14);

  static TextStyle connectionStatusLabel(
    BuildContext context, {
    required Color statusColor,
  }) =>
      AppTypography.bodySmall(context)
          .copyWith(color: statusColor, fontWeight: FontWeight.bold);

  static TextStyle connectionFaultChip(BuildContext context) =>
      AppTypography.bodySmall(context)
          .copyWith(color: Colors.orange, fontWeight: FontWeight.w500);

  static TextStyle secondaryActionLabel(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.w500);

  static TextStyle glasslessTitle(BuildContext context) =>
      AppTypography.pageTitle(
        context,
        fontSize: 18,
      ).copyWith(color: Colors.green);

  static TextStyle glasslessSubtitle(BuildContext context) =>
      AppTypography.body(
        context,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
      );

  static TextStyle glasslessAgentName(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.bold, fontSize: 14);

  static TextStyle glasslessStatusLabel(
    BuildContext context, {
    required Color statusColor,
  }) => AppTypography.body(
    context,
    fontSize: 13,
    color: statusColor,
    fontWeight: FontWeight.w600,
  );

  static TextStyle glasslessStatusHint(
    BuildContext context, {
    required Color statusColor,
  }) => AppTypography.caption(
    context,
    fontSize: 11,
  ).copyWith(color: statusColor.withValues(alpha: 0.75));

  static TextStyle glasslessInlineTitle(BuildContext context) =>
      AppTypography.body(
        context,
        fontWeight: FontWeight.bold,
        fontSize: 14,
      ).copyWith(color: Colors.green);

  static TextStyle glasslessInlineStatus(
    BuildContext context, {
    required Color statusColor,
  }) => AppTypography.bodySmall(
    context,
    fontSize: 12,
  ).copyWith(color: statusColor, fontWeight: FontWeight.w600);

  static TextStyle glasslessDoneLabel(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w600);
}
