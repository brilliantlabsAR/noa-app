import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';

/// Genesis, PvE, PvP, and encounter overlay styling.
abstract final class OverlayTheme {
  static TextStyle bubbleBody(BuildContext context, {required bool isBlue}) {
    final theme = ChatBubbleTheme.forOverlay(context);
    return AppTypography.body(
      context,
      fontSize: 12,
      color: isBlue ? theme.userText : theme.aiText,
    );
  }

  static TextStyle bubbleBodyLarge(
    BuildContext context, {
    required bool isBlue,
  }) => bubbleBody(context, isBlue: isBlue);

  static TextStyle opponentName(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 14);

  static TextStyle combatTimer(BuildContext context) =>
      AppTypography.numberEmphasis(context, fontSize: 18);

  static TextStyle combatLabel(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 10);

  static TextStyle choicePill(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle choicePillSelected(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, fontWeight: FontWeight.w700);

  static TextStyle hintMuted(BuildContext context) =>
      AppTypography.caption(context).copyWith(color: const Color(0xFF888888));

  static TextStyle errorLabel(BuildContext context) =>
      AppTypography.statLabel(context, color: const Color(0xFFCC2222));

  static TextStyle answerVerdict(
    BuildContext context, {
    required bool isCorrect,
  }) => AppTypography.statLabel(
    context,
    color: isCorrect ? AppColors.success : AppColors.accent,
  );

  static Color choiceBorder(BuildContext context) => AppColors.primary;

  static Color choiceBorderMuted(BuildContext context) =>
      AppColors.primary.withValues(alpha: 0.85);

  static TextStyle choiceLink(BuildContext context) =>
      AppTypography.body(context, fontSize: 12, color: AppColors.primary);

  static TextStyle wizardPrompt(BuildContext context) =>
      AppTypography.body(context, fontSize: 12);

  static TextStyle wizardPromptBold(BuildContext context) =>
      wizardPrompt(context).copyWith(fontWeight: FontWeight.bold);

  /// Genesis / encounter bubble body at 12px.
  static TextStyle genesisBubble(BuildContext context, {required bool isBlue}) {
    final theme = ChatBubbleTheme.forOverlay(context);
    return AppTypography.body(
      context,
      fontSize: 12,
      color: isBlue ? theme.userText : theme.aiText,
    );
  }

  /// Small white label above opponent intro bubbles.
  static TextStyle opponentTag(BuildContext context) => AppTypography.statLabel(
    context,
    fontSize: 11,
    color: AppColors.textOnPrimary,
  ).copyWith(letterSpacing: 1);

  /// Large centered name reveal (player / opponent).
  static TextStyle revealName(BuildContext context) =>
      AppTypography.numberEmphasis(
        context,
        fontSize: 22,
        color: AppColors.textPrimary(context),
      ).copyWith(letterSpacing: 2, fontWeight: FontWeight.w900);

  static TextStyle wizardSuggestionLabel(BuildContext context) =>
      hintMuted(context).copyWith(fontSize: 9, letterSpacing: 1);

  static TextStyle wizardActionPrimary(BuildContext context) =>
      AppTypography.statLabel(
        context,
        fontSize: 10,
        color: AppColors.textOnPrimary,
      );

  static TextStyle wizardActionSecondary(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 10, color: AppColors.primary);

  static Color wizardActionFill(BuildContext context) => AppColors.primary;

  static Color wizardActionBorder(BuildContext context) => AppColors.primary;

  static TextStyle outcomeTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle outcomeBody(BuildContext context) =>
      AppTypography.body(context);
}
