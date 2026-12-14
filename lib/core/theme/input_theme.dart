import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Global input field styling (used by [BaseInput] and shared form widgets).
abstract final class InputTheme {
  static const Color border = Color(0xFFE0E0E0);
  static const Color borderFocused = AppColors.inputBorder;
  static const Color borderError = Color(0xFFE53935);
  static const Color borderDisabled = Color(0xFFE0E0E0);

  static const Color backgroundDisabled = Color(0xFFF5F5F5);

  static TextStyle text(BuildContext context, {bool enabled = true}) {
    final base = AppTypography.input(
      context,
      color: AppColors.inputText(context),
    );
    if (enabled) {
      return base;
    }
    return base.copyWith(
      color: AppColors.inputText(context).withValues(alpha: 0.38),
    );
  }

  static TextStyle hint(BuildContext context) =>
      AppTypography.placeholder(context)
          .copyWith(color: AppColors.inputHint(context));

  static TextStyle label(BuildContext context) =>
      AppTypography.body(context, fontSize: 14, fontWeight: FontWeight.w600);

  static TextStyle helper(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle error(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: borderError);
}
