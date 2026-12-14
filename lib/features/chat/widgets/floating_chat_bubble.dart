import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';

class FloatingChatBubble extends StatelessWidget {
  final String message;
  final int messageCount;
  final double? width;
  final double? height;
  final double minHeight;
  final double? maxHeight;
  final VoidCallback onTap;
  final bool isOpen;
  final int? maxLines;
  final double? fontSize;
  final bool showBadge;
  final bool showTail;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? textColor;
  final double?
  tailAlignment; // -1.0 (left) to 1.0 (right), null = legacy left offset
  final double tailBottomOffset;
  final String? tagTitle; // Title text for the tag
  final IconData? tagIcon; // Icon for the tag
  final Color? tagColor; // Background color for the tag

  /// Optional builder to replace the default [Text] widget with a custom
  /// widget (e.g. [EncounterCinematicText] for typewriter effect).
  /// Receives the resolved [TextStyle] so the custom widget can match.
  final Widget Function(TextStyle style)? customMessageBuilder;

  /// Inner padding for the bubble body. Defaults to 24×20.
  final EdgeInsets? contentPadding;

  /// When true, the whole bubble box participates in hit testing (tutorial
  /// choice pills must not pass taps through to the avatar below).
  final bool absorbPointerHits;

  /// When false, skips [IntrinsicHeight] so streaming text can grow in place
  /// (IntrinsicHeight can freeze layout after the first chunk).
  final bool wrapIntrinsicHeight;

  const FloatingChatBubble({
    super.key,
    required this.message,
    this.messageCount = 0,
    this.width,
    this.height,
    this.minHeight = 80.0,
    this.maxHeight,
    required this.onTap,
    this.isOpen = false,
    this.maxLines,
    this.fontSize,
    this.showBadge = true,
    this.showTail = true,
    this.backgroundColor,
    this.borderColor,
    this.textColor,
    this.tailAlignment,
    this.tailBottomOffset = -15,
    this.tagTitle,
    this.tagIcon,
    this.tagColor,
    this.customMessageBuilder,
    this.contentPadding,
    this.absorbPointerHits = false,
    this.wrapIntrinsicHeight = true,
  });

  @override
  Widget build(BuildContext context) {
    final isUserBubble =
        backgroundColor == AppColors.userBubbleBg ||
        backgroundColor == AppColors.primary;
    final overlayTheme = ChatBubbleTheme.forOverlay(context);
    final contextTheme = ChatBubbleTheme.forContext(context);
    final resolvedBackground =
        backgroundColor ??
        (isUserBubble
            ? contextTheme.userBackground
            : overlayTheme.aiBackground);
    final resolvedText =
        textColor ??
        (isUserBubble ? contextTheme.userText : overlayTheme.aiText);
    final resolvedBorder =
        borderColor ??
        (isUserBubble ? contextTheme.border : overlayTheme.border);
    final useIslandStyle =
        !isUserBubble &&
        (backgroundColor == null ||
            backgroundColor == overlayTheme.aiBackground ||
            (backgroundColor?.a ?? 1.0) < 1.0);

    final bubbleStack = Stack(
      clipBehavior: Clip.none,
      children: [
        // Main bubble container
        Container(
          width: width,
          height: height,
          constraints: height == null
              ? BoxConstraints(
                  maxHeight: maxHeight ?? double.infinity,
                  minHeight: minHeight,
                )
              : null,
          padding:
              contentPadding ??
              const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(
            color: resolvedBackground,
            borderRadius: BorderRadius.circular(useIslandStyle ? 20 : 16),
            border: useIslandStyle
                ? Border(
                    bottom: BorderSide(color: resolvedBorder, width: 4),
                    right: BorderSide(color: resolvedBorder, width: 4),
                  )
                : null,
            boxShadow: useIslandStyle
                ? null
                : const [
                    BoxShadow(
                      color: Colors.black,
                      blurRadius: 0,
                      offset: Offset(4, 4),
                    ),
                  ],
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _buildMessageContent(
              context,
              resolvedText: resolvedText,
              resolvedBackground: resolvedBackground,
            ),
          ),
        ),

        // Speech bubble tail (bottom left)
        if (showTail)
          (tailAlignment == null
              ? Positioned(
                  bottom: tailBottomOffset,
                  left: 32,
                  child: CustomPaint(
                    size: const Size(20, 15),
                    painter: _BubbleTailPainter(
                      fillColor: resolvedBackground,
                      strokeColor: resolvedBorder,
                    ),
                  ),
                )
              : Positioned(
                  bottom: tailBottomOffset,
                  left: 0,
                  right: 0,
                  child: Align(
                    alignment: Alignment(tailAlignment!, 1.0),
                    child: CustomPaint(
                      size: const Size(20, 15),
                      painter: _BubbleTailPainter(
                        fillColor: resolvedBackground,
                        strokeColor: resolvedBorder,
                      ),
                    ),
                  ),
                )),

        // Notification badge (top right)
        if (showBadge && messageCount > 0)
          Positioned(
            top: -14,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                messageCount.toString(),
                style: ChatTheme.floatingBadge(
                  context,
                  fontSize: AppConstants.getSubtitleSize(context),
                ),
              ),
            ),
          ),

        // Title tag (drawn last = on top due to z-order)
        if (tagTitle != null)
          Positioned(
            top: -14, // Position above the bubble
            left: 24, // Align with text padding
            child: _TitleTag(
              title: tagTitle!,
              icon: tagIcon,
              color: tagColor ?? AppColors.primary,
            ),
          ),
      ],
    );

    return GestureDetector(
      behavior: absorbPointerHits
          ? HitTestBehavior.opaque
          : HitTestBehavior.deferToChild,
      onTap: onTap,
      child: wrapIntrinsicHeight
          ? IntrinsicHeight(child: bubbleStack)
          : bubbleStack,
    );
  }

  Widget _buildMessageContent(
    BuildContext context, {
    required Color resolvedText,
    required Color resolvedBackground,
  }) {
    final resolvedStyle =
        ChatTheme.floatingMessage(
          context,
          fontSize: fontSize ?? 14,
          color: resolvedText,
        ).copyWith(
          height: maxLines != null
              ? AppConstants.lineHeightTight
              : AppConstants.lineHeightNormal,
        );

    if (customMessageBuilder != null) {
      return customMessageBuilder!(resolvedStyle);
    }

    final effectiveMaxLines = maxLines ?? (isOpen ? null : 2);

    return Text(
      message,
      maxLines: effectiveMaxLines,
      overflow: isOpen ? TextOverflow.visible : TextOverflow.ellipsis,
      style: resolvedStyle,
      strutStyle: effectiveMaxLines != null
          ? StrutStyle(
              fontSize: resolvedStyle.fontSize,
              height: resolvedStyle.height,
              forceStrutHeight: true,
            )
          : null,
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  final Color fillColor;
  final Color strokeColor;

  _BubbleTailPainter({
    this.fillColor = Colors.white,
    this.strokeColor = Colors.black,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;

    // Pixel stair path (40x15) for left side, now 4 steps, straight for right side
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 4)
      ..lineTo(6, 4)
      ..lineTo(6, 8)
      ..lineTo(12, 8)
      ..lineTo(12, 12)
      ..lineTo(18, 12)
      ..lineTo(18, 15)
      ..lineTo(24, 14)
      ..lineTo(24, 0); // Straight line to top right

    canvas.drawPath(path, paint);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) =>
      fillColor != oldDelegate.fillColor ||
      strokeColor != oldDelegate.strokeColor;
}

class _TitleTag extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Color color;

  const _TitleTag({
    required this.title,
    this.icon,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 6),
          ],
          Text(title, style: ChatTheme.floatingTagTitle(context)),
        ],
      ),
    );
  }
}
