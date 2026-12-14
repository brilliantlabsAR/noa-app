import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Simple program node editor styling (extends [ProgramTheme] for editor chrome).
abstract final class SimpleProgramTheme {
  static Color fieldBackground(BuildContext context) =>
      ProgramTheme.editorFieldBackground(context);

  static Color fieldBorder(BuildContext context) =>
      ProgramTheme.editorFieldBorder(context);

  static Color editorAccent(BuildContext context) =>
      ProgramTheme.editorAccent(context);

  static Color editorSurface(BuildContext context) => Colors.white;

  static Color slateFieldBackground(BuildContext context) =>
      ProgramTheme.slateFieldBgLight;

  static Color slateFieldBorder(BuildContext context) =>
      ProgramTheme.slateFieldBorderLight;

  static TextStyle nodeTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 15);

  static TextStyle nodeDescription(BuildContext context) => AppTypography.body(
    context,
    fontSize: 13,
    color: AppColors.textSecondary(context),
  );

  static TextStyle nodeCategory(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 11);

  static TextStyle fieldLabel(BuildContext context, {bool required = false}) =>
      AppTypography.body(
        context,
        fontSize: 12,
        fontWeight: required ? FontWeight.w700 : FontWeight.w500,
      );

  static TextStyle fieldValue(BuildContext context) =>
      AppTypography.input(context);

  static TextStyle validationError(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: AppColors.accent);

  static TextStyle contextMenuItem(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle suggestionOverlayTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 13);

  static TextStyle suggestionOverlayBody(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle fieldDisplayValue(
    BuildContext context, {
    bool isEmpty = false,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 11,
    color: isEmpty ? Colors.grey : ProgramTheme.textPrimary(context),
    fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
  );

  static TextStyle fieldLabelChip(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontFamily: AppFonts.pixel,
        fontSize: 10,
        fontWeight: FontWeight.bold,
        color: ProgramTheme.textPrimary(context),
      );

  static TextStyle fieldBooleanTitle(BuildContext context) =>
      fieldLabelChip(context);

  static TextStyle fieldSwitchLabel(BuildContext context) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 11);

  static TextStyle fieldHintSmall(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontFamily: AppFonts.pixel,
        fontSize: 10,
        color: Colors.grey.shade600,
      );

  static TextStyle fieldDefaultBadge(BuildContext context) =>
      AppTypography.caption(context).copyWith(fontSize: 8, color: Colors.grey);

  static TextStyle fieldRequiredMarker(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        color: Colors.red.shade700,
        fontWeight: FontWeight.bold,
        fontSize: 10,
      );

  static TextStyle compactDropdownItem(BuildContext context) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 10);

  static TextStyle validationBadgeCount(
    BuildContext context, {
    required Color color,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontSize: 10, fontWeight: FontWeight.w600, color: color);

  static TextStyle validationMessage(
    BuildContext context, {
    required Color color,
  }) => AppTypography.bodySmall(context).copyWith(color: color);

  static TextStyle validationFieldLabel(
    BuildContext context, {
    required Color color,
  }) =>
      AppTypography.bodySmall(context)
          .copyWith(color: color, fontWeight: FontWeight.w500);

  static TextStyle validationGraphValid(BuildContext context) =>
      AppTypography.bodySmall(context)
          .copyWith(color: ProgramTheme.success, fontWeight: FontWeight.w600);

  static TextStyle validationGraphDetail(
    BuildContext context, {
    required Color color,
  }) => AppTypography.bodySmall(context).copyWith(color: color);

  static TextStyle validationGraphSectionHeader(
    BuildContext context, {
    required Color color,
  }) =>
      AppTypography.caption(context)
          .copyWith(color: color, fontWeight: FontWeight.w600);

  static TextStyle contextMenuTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 14);

  static TextStyle contextMenuBody(BuildContext context, {Color? color}) =>
      AppTypography.body(context, fontSize: 14, color: color);

  static TextStyle contextMenuSubtitle(BuildContext context, {Color? color}) =>
      AppTypography.bodySmall(context, color: color);

  static TextStyle contextMenuDialogTitle(BuildContext context) =>
      AppTypography.pageTitle(context, fontSize: 20);

  static TextStyle contextMenuCode(BuildContext context) =>
      monospaceField(context).copyWith(fontSize: 13);

  static TextStyle runningBadgeLabel(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 10,
    fontWeight: FontWeight.bold,
    color: color,
  );

  static TextStyle nodeFieldLabel(
    BuildContext context, {
    bool compact = false,
  }) {
    if (compact) {
      return AppTypography.body(
        context,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      );
    }
    return AppTypography.body(
      context,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    );
  }

  static TextStyle nodeFieldInput(
    BuildContext context, {
    bool compact = false,
  }) {
    if (compact) {
      return AppTypography.input(
        context,
        fontSize: 13,
      ).copyWith(fontWeight: FontWeight.w400, height: 1.35);
    }
    return AppTypography.input(context);
  }

  static TextStyle nodeFieldHint(
    BuildContext context, {
    bool compact = false,
  }) => AppTypography.caption(context, fontSize: compact ? 12 : 13);

  static TextStyle nodeFieldOptional(BuildContext context) =>
      AppTypography.bodySmall(context)
          .copyWith(fontStyle: FontStyle.italic, color: Colors.grey);

  static TextStyle nodeFieldDefaultBadge(BuildContext context) =>
      AppTypography.caption(context).copyWith(fontSize: 10, color: Colors.grey);

  static TextStyle nodeFieldDisabled(
    BuildContext context, {
    required Color color,
  }) => AppTypography.body(context, fontSize: 13, color: color);

  static TextStyle nodeFieldMuted(BuildContext context) =>
      AppTypography.body(context, fontSize: 13, color: Colors.grey.shade500);

  static TextStyle nodeFieldSectionBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 13);

  static TextStyle panelSectionTitle(
    BuildContext context, {
    required Color color,
  }) => AppTypography.statLabel(
    context,
    fontSize: 10,
    color: color,
  ).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8);

  static TextStyle panelItemTitle(BuildContext context) =>
      AppTypography.body(context, fontSize: 13, fontWeight: FontWeight.w500);

  static TextStyle panelItemSubtitle(BuildContext context) =>
      AppTypography.bodySmall(context, fontSize: 11);

  static TextStyle errorHintChip(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontSize: 11,
        color: editorAccent(context),
        fontWeight: FontWeight.w500,
      );

  static TextStyle upstreamChipLabel(BuildContext context) =>
      AppTypography.caption(context, fontSize: 11);

  static TextStyle sectionHeader(BuildContext context, {Color? color}) =>
      AppTypography.body(
        context,
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: color,
      );

  static TextStyle sectionBody(BuildContext context, {Color? color}) =>
      AppTypography.bodySmall(context, color: color);

  static TextStyle sectionCaption(BuildContext context, {Color? color}) =>
      AppTypography.caption(context).copyWith(color: color);

  static TextStyle pickerSheetTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 14);

  static TextStyle pickerSheetBody(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle pickerValue(BuildContext context) =>
      AppTypography.body(context, fontSize: 13);

  static TextStyle pickerMuted(BuildContext context) =>
      AppTypography.bodySmall(context, color: AppColors.textSecondary(context));

  static TextStyle headersEditorLabel(
    BuildContext context, {
    required Color accent,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontSize: 10, fontWeight: FontWeight.w600, color: accent);

  static TextStyle headersEditorField(BuildContext context) =>
      AppTypography.input(context, fontSize: 13);

  static TextStyle headersEditorHint(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle mediaNodeCaption(BuildContext context) =>
      AppTypography.bodySmall(context, color: Colors.grey);

  static TextStyle mediaNodeSectionTitle(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.bold);

  static TextStyle suggestionBadgeCount(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.bold,
      );

  static TextStyle suggestionDialogTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 20);

  static TextStyle suggestionCardTitle(BuildContext context) =>
      suggestionOverlayTitle(context);

  static TextStyle suggestionCardBody(BuildContext context) =>
      suggestionOverlayBody(context);

  static TextStyle suggestionCardMeta(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle suggestionActionLabel(BuildContext context) =>
      AppTypography.body(context, fontWeight: FontWeight.w500);

  static TextStyle suggestionDetailBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 14);

  static TextStyle contextSendBadge(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 8,
    color: color,
    fontWeight: FontWeight.bold,
  );

  static TextStyle contextSendFootnote(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 8,
    color: color,
    fontStyle: FontStyle.italic,
    height: 1.5,
  );

  static TextStyle pickerCrumbLabel(
    BuildContext context, {
    required Color color,
    required bool isActive,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: isActive ? 10 : 9,
    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
    color: color,
  );

  static TextStyle slotPickerValue(
    BuildContext context, {
    required Color color,
    bool bold = false,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    color: color,
    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
  );

  static TextStyle slotPickerPlaceholder(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 8,
    color: color,
    fontStyle: FontStyle.italic,
  );

  static TextStyle contextPanelHeader(
    BuildContext context, {
    required Color color,
  }) => overlayHeaderTitle(
    context,
    color: color,
  ).copyWith(fontSize: 11, letterSpacing: 0.8);

  static TextStyle contextPanelEmpty(
    BuildContext context, {
    required Color color,
  }) => overlayEmptyState(context, color: color).copyWith(height: 1.6);

  static TextStyle inlineNodeTitle(BuildContext context) => AppTypography.body(
    context,
    fontSize: 13,
    fontWeight: FontWeight.w600,
  ).copyWith(fontFamily: AppFonts.pixel, color: AppColors.textPrimary(context));

  static TextStyle overlayHeaderTitle(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 10,
    fontWeight: FontWeight.bold,
    color: color,
  );

  static TextStyle overlayHeaderSubtitle(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 8,
    color: color,
    letterSpacing: 0.5,
  );

  static TextStyle overlayEmptyState(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    color: color,
    fontStyle: FontStyle.italic,
  );

  static TextStyle overlayVarKey(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    fontWeight: FontWeight.w600,
    color: color,
  );

  static TextStyle overlayVarValue(
    BuildContext context, {
    required Color color,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 8, color: color);

  static TextStyle nodeEditorHeaderTitle(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontFamily: AppFonts.pixel,
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: ProgramTheme.textPrimary(context),
      );

  static TextStyle nodeEditorRunLabel(
    BuildContext context, {
    required Color color,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    color: color,
    fontWeight: FontWeight.bold,
  );

  static TextStyle nodeEditorFieldText(BuildContext context) =>
      AppTypography.caption(context).copyWith(
        fontFamily: AppFonts.pixel,
        fontSize: 11,
        color: ProgramTheme.textPrimary(context),
      );

  static TextStyle nodeEditorFieldHint(
    BuildContext context, {
    required Color hintColor,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 9, color: hintColor);

  static TextStyle nodeEditorFieldLabel(
    BuildContext context, {
    required Color accent,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 10, color: accent);

  static TextStyle nodeEditorEnumLabel(
    BuildContext context, {
    required Color accent,
  }) =>
      AppTypography.caption(context)
          .copyWith(fontFamily: AppFonts.pixel, fontSize: 9, color: accent);

  static TextStyle nodeEditorEnumOption(
    BuildContext context, {
    required Color color,
    required bool isSelected,
  }) => AppTypography.caption(context).copyWith(
    fontFamily: AppFonts.pixel,
    fontSize: 9,
    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
    color: color,
  );

  static TextStyle varTokenBadge(
    BuildContext context, {
    required Color accentColor,
  }) => AppTypography.caption(context)
      .copyWith(fontSize: 9, fontWeight: FontWeight.w600, color: accentColor);

  /// Monospace for raw code/JSON fields only.
  static TextStyle monospaceField(BuildContext context) =>
      AppTypography.input(context).copyWith(fontFamily: 'Courier');
}
