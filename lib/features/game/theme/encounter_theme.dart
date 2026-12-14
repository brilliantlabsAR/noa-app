import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/core/theme/input_theme.dart';

/// Encounter / combat overlay styling.
abstract final class EncounterTheme {
  static TextStyle mentorBody(BuildContext context) =>
      AppTypography.body(context);

  static TextStyle postQuestionPrompt(BuildContext context) =>
      AppTypography.body(context, fontSize: 14);

  static TextStyle postQuestionHint(BuildContext context) =>
      AppTypography.caption(context);

  static TextStyle processingLabel(BuildContext context) =>
      AppTypography.statLabel(context, fontSize: 10, color: AppColors.primary);

  static TextStyle outcomeTitle(BuildContext context) =>
      AppTypography.pageTitle(context);

  static TextStyle opponentLabel(BuildContext context) =>
      AppTypography.statLabel(
        context,
        fontSize: 10,
        color: AppColors.textSecondary(context),
      ).copyWith(letterSpacing: 1);

  static TextStyle questionBubble(BuildContext context) {
    final bubble = ChatBubbleTheme.forOverlay(context);
    return AppTypography.body(
      context,
      fontSize: 12,
      color: bubble.aiText,
    ).copyWith(height: 1.5);
  }

  static TextStyle answerField(BuildContext context) =>
      InputTheme.text(context);

  static TextStyle answerHint(BuildContext context) => InputTheme.hint(context);

  static TextStyle skipAction(BuildContext context) => AppTypography.caption(
    context,
    fontSize: 11,
  ).copyWith(color: AppColors.textSecondary(context));

  static TextStyle mentorMessage(BuildContext context) =>
      AppTypography.body(context, fontSize: 13, color: Colors.white).copyWith(
        height: 1.6,
        letterSpacing: 0.3,
        shadows: const [
          Shadow(
            offset: Offset(0, 2),
            blurRadius: 8,
            color: AppColors.textSecondaryLight,
          ),
        ],
      );
}
