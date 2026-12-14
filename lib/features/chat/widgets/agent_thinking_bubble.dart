import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';
import 'package:noa/widgets/thinking_dots.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';

/// Animated thinking indicator for chat — matches Genesis / Encounter style.
///
/// When [agentToolActivityProvider] has a coalesced label (e.g. Searching…),
/// shows that soft latency mask under the dots — no extra bubbles/chimes.
class AgentThinkingBubble extends ConsumerWidget {
  const AgentThinkingBubble({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toolLabel = ref.watch(agentToolActivityProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ThinkingDots(
          variant: ThinkingDotsVariant.light,
          contentAlignment: Alignment.centerLeft,
        ),
        if (toolLabel != null && toolLabel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              toolLabel,
              style: ChatTheme.thinkingLabel(context)
                  .copyWith(color: AppColors.islandTextSecondary(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}
