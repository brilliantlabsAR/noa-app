import 'package:material_ui/material_ui.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble.dart';
import 'package:noa/widgets/line_reveal_text.dart';

/// Standalone genesis cinematic copy (forge / XP pending) — left [PixelBubble],
/// same placement as questionnaire bubbles in [UniversalInteractionOverlay].
///
/// Lines fade in with the shared [LineRevealText] as [revealedChars] reaches
/// them. Once [typingDone], text changes (the waiting dots) show at once.
class CinematicTextView extends StatelessWidget {
  final double headerHeight;
  final double opacity;
  final String text;
  final int revealedChars;
  final bool typingDone;

  const CinematicTextView({
    super.key,
    required this.headerHeight,
    required this.opacity,
    required this.text,
    required this.revealedChars,
    required this.typingDone,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final bubbleTheme = ChatBubbleTheme.forOverlay(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: headerHeight + 16,
          left: 16,
          right: 16,
          child: Align(
            alignment: Alignment.topLeft,
            child: AnimatedOpacity(
              opacity: opacity,
              duration: const Duration(milliseconds: 600),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: screenWidth * 0.85,
                  minWidth: 100,
                ),
                child: PixelBubble(
                  isBlue: false,
                  child: LineRevealText(
                    text: text,
                    revealedChars: revealedChars,
                    fadeNewLines: !typingDone,
                    style: ChatTheme.cinematicBody(context)
                        .copyWith(color: bubbleTheme.aiText),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
