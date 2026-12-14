import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Library / Store tab styling.
abstract final class LibraryTheme {
  static Color tabSelected(BuildContext context) => AppColors.primary;

  static Color tabUnselected(BuildContext context) =>
      AppColors.textSecondary(context);

  static Color dialogBackground(BuildContext context) {
    return Colors.white.withValues(alpha: 0.98);
  }

  static Color dialogScrim(BuildContext context) =>
      Colors.black.withValues(alpha: 0.3);

  static Color emptyStateOverlay(BuildContext context) {
    return Colors.white.withValues(alpha: 0.8);
  }

  static Color cardBorderAccent(BuildContext context) =>
      AppColors.primary.withValues(alpha: 0.3);

  static TextStyle tabLabel(BuildContext context, {required bool selected}) =>
      AppTypography.body(
        context,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? AppColors.textOnPrimary : tabUnselected(context),
      );

  static TextStyle dialogTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle dialogBody(BuildContext context) =>
      AppTypography.body(context);

  static TextStyle sectionHeader(BuildContext context) =>
      AppTypography.sectionTitle(context);

  static TextStyle emptyTitle(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w700);

  static TextStyle emptySubtitle(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle gridCardTitle(BuildContext context) =>
      AppTypography.body(context, fontSize: 10, fontWeight: FontWeight.w700);

  static TextStyle gridCardMeta(BuildContext context) =>
      AppTypography.caption(context);

  static Color actionGreen(BuildContext context) => ProgramTheme.success;

  static Color actionOrange(BuildContext context) => ProgramTheme.warning;

  static Color actionPink(BuildContext context) => ProgramTheme.forkAccent;

  static Color destructive(BuildContext context) => Colors.red[400]!;
}
