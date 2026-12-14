import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

AppBar topTitleBar(BuildContext context, String title) {
  const titleColor = AppColors.textPrimaryLight;

  return AppBar(
    toolbarHeight: 84,
    automaticallyImplyLeading: false,
    backgroundColor: AppColors.surfaceCardLight,
    scrolledUnderElevation: 0,
    title: Text(
      AppTypography.structuralLabel(title),
      style: AppTypography.pageTitle(
        context,
        fontSize: 18,
      ).copyWith(color: titleColor),
    ),
    centerTitle: false,
    titleSpacing: 42,
    actions: [
      Container(
        width: 28,
        height: 28,
        margin: const EdgeInsets.only(right: 42),
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Icon(Icons.cancel, color: titleColor),
        ),
      ),
    ],
  );
}
