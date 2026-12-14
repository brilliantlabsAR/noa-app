import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// Library dev/debug panel styling (wake word, mic pipeline).
abstract final class LibraryDevPanelTheme {
  static TextStyle panelTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 12);

  static TextStyle panelBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle panelLabel(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.w700);

  static TextStyle panelValue(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle success(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: AppColors.success);
}
