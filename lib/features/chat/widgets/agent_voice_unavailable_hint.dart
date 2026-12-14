import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';

/// Soft status under an agent reply whose spoken audio failed (TTS error).
///
/// Text in the bubble is still valid; only voice playback is missing.
class AgentVoiceUnavailableHint extends StatelessWidget {
  const AgentVoiceUnavailableHint({super.key});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.islandTextSecondary(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 2),
      child: Text(
        ChatConstants.agentVoiceUnavailableHintLabel,
        style: ChatTheme.thinkingLabel(context).copyWith(color: color),
      ),
    );
  }
}
