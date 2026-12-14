import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';

/// Colour configuration for a [PixelBubble].
class PixelBubbleTheme {
  const PixelBubbleTheme({
    required this.backgroundColor,
    required this.textColor,
    required this.borderColor,
  });

  final Color backgroundColor;
  final Color textColor;
  final Color borderColor;

  /// White NPC / system bubble (left-aligned, light background).
  PixelBubbleTheme.white(BuildContext context)
    : backgroundColor = AppColors.overlayBubbleSurface(context),
      textColor = AppColors.islandTextPrimary(context),
      borderColor = AppColors.overlayBubbleBorder;

  /// Blue narrator / player bubble (right-aligned, primary coloured).
  PixelBubbleTheme.blue(BuildContext context)
    : backgroundColor = AppColors.userBubbleBg,
      textColor = AppColors.userBubbleText,
      borderColor = AppColors.primary;

  factory PixelBubbleTheme.forVariant({
    required BuildContext context,
    required bool isBlue,
  }) {
    return PixelBubbleTheme.fromChatTheme(
      ChatBubbleTheme.forOverlay(context),
      isBlue: isBlue,
    );
  }

  factory PixelBubbleTheme.fromChatTheme(
    ChatBubbleTheme theme, {
    required bool isBlue,
  }) {
    return PixelBubbleTheme(
      backgroundColor: isBlue ? theme.userBackground : theme.aiBackground,
      textColor: isBlue ? theme.userText : theme.aiText,
      borderColor: theme.border,
    );
  }
}
