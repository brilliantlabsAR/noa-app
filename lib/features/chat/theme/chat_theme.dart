import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/game/theme/encounter_theme.dart';

export 'package:noa/features/game/theme/encounter_theme.dart';

/// Chat overlay and message styling (feature-level; bubbles use core [ChatBubbleTheme]).
abstract final class ChatTheme {
  static TextStyle messageBody(BuildContext context, {double? fontSize}) =>
      AppTypography.body(context, fontSize: fontSize ?? 12);

  static TextStyle cinematicBody(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle nodeCardTitle(BuildContext context) =>
      AppTypography.sectionTitle(context, fontSize: 11);

  static TextStyle nodeCardBody(BuildContext context) =>
      AppTypography.bodySmall(context);

  static TextStyle suggestionChip(BuildContext context) =>
      AppTypography.caption(context, fontSize: 10);

  static TextStyle senderLabel(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 10);

  static TextStyle timestamp(BuildContext context) =>
      AppTypography.caption(context, fontSize: 8);

  static TextStyle thinkingLabel(BuildContext context) =>
      EncounterTheme.processingLabel(context);

  static TextStyle senderLabelMuted(
    BuildContext context, {
    required Color color,
    double fontSize = 8,
  }) => senderLabel(context).copyWith(
    fontSize: fontSize,
    color: color,
    fontWeight: FontWeight.bold,
    letterSpacing: 1.0,
  );

  static TextStyle nodeCardMeta(
    BuildContext context, {
    Color? color,
    double fontSize = 7,
    FontWeight? fontWeight,
    double? letterSpacing,
  }) => AppTypography.caption(context, fontSize: fontSize).copyWith(
    color: color,
    fontWeight: fontWeight,
    letterSpacing: letterSpacing,
  );

  static TextStyle nodeCardCategory(
    BuildContext context, {
    required Color color,
  }) => nodeCardMeta(context, color: color, fontWeight: FontWeight.bold);

  static TextStyle nodeActionChip(
    BuildContext context, {
    Color? color,
    double fontSize = 7,
    double letterSpacing = 0.5,
  }) => nodeCardMeta(
    context,
    color: color,
    fontSize: fontSize,
    fontWeight: FontWeight.bold,
    letterSpacing: letterSpacing,
  );

  static TextStyle batchActionsHeader(BuildContext context, {Color? color}) =>
      nodeCardMeta(
        context,
        color: color,
        fontSize: 6,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.0,
      );

  static TextStyle errorMessage(BuildContext context) =>
      AppTypography.caption(context, fontSize: 9).copyWith(color: Colors.red);

  static TextStyle floatingMessage(
    BuildContext context, {
    double? fontSize,
    Color? color,
    FontWeight fontWeight = FontWeight.w500,
  }) => AppTypography.body(
    context,
    fontSize: fontSize ?? 14,
    fontWeight: fontWeight,
    color: color,
  );

  static TextStyle floatingBadge(
    BuildContext context, {
    required double fontSize,
  }) => AppTypography.body(
    context,
    fontSize: fontSize,
    fontWeight: FontWeight.bold,
    color: Colors.white,
  );

  static TextStyle floatingTagTitle(BuildContext context) =>
      AppTypography.caption(context, fontSize: 11).copyWith(
        fontWeight: FontWeight.w600,
        color: Colors.white,
        letterSpacing: 0.5,
      );
}
