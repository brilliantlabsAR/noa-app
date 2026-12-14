import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Unified chat / encounter bubble color tokens.
class ChatBubbleTheme {
  const ChatBubbleTheme({
    required this.userBackground,
    required this.userText,
    required this.aiBackground,
    required this.aiText,
    required this.border,
    required this.shadow,
  });

  final Color userBackground;
  final Color userText;
  final Color aiBackground;
  final Color aiText;
  final Color border;
  final Color shadow;

  factory ChatBubbleTheme.forContext(BuildContext context) {
    return ChatBubbleTheme(
      userBackground: AppColors.userBubbleBg,
      userText: AppColors.userBubbleText,
      aiBackground: AppColors.overlayBubbleSurface(context),
      aiText: AppColors.islandTextPrimary(context),
      border: AppColors.aiBubbleBorder,
      shadow: AppColors.primary.withValues(alpha: 0.25),
    );
  }

  /// Overlay pixel bubbles — black pixel border, miniApp fill.
  factory ChatBubbleTheme.forOverlay(BuildContext context) {
    final base = ChatBubbleTheme.forContext(context);
    return ChatBubbleTheme(
      userBackground: base.userBackground,
      userText: base.userText,
      aiBackground: base.aiBackground,
      aiText: base.aiText,
      border: AppColors.overlayBubbleBorder,
      shadow: base.shadow,
    );
  }

  /// Frosted NPC bubble (legacy alias — prefer [forContext] / [forOverlay]).
  static ChatBubbleTheme frostedWhite(BuildContext context) =>
      ChatBubbleTheme.forOverlay(context);

  Color backgroundFor({required bool isUser}) =>
      isUser ? userBackground : aiBackground;

  Color textFor({required bool isUser}) => isUser ? userText : aiText;
}
