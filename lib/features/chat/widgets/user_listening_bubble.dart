import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';
import 'package:noa/widgets/thinking_dots.dart';

/// Right-aligned listening indicator for fullOnDevice (no live Soniox words).
///
/// Mirrors [AgentThinkingBubble] on the left: same light thinking-dots pill,
/// with a soft "Listening…" label underneath.
class UserListeningBubble extends StatelessWidget {
  const UserListeningBubble({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const ThinkingDots(
          variant: ThinkingDotsVariant.light,
          contentAlignment: Alignment.centerRight,
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Text(
            ChatConstants.userTranscribingHintLabel,
            style: ChatTheme.thinkingLabel(context)
                .copyWith(color: AppColors.islandTextSecondary(context)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
