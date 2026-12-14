import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';

/// Speaker name above a "Capturing for memory" transcript row
/// (fullOnDevice). Same soft label style as [UserTranscribingHint].
class CaptureSpeakerLabel extends StatelessWidget {
  const CaptureSpeakerLabel({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.islandTextSecondary(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, left: 2, right: 2),
      child: Text(
        name,
        style: ChatTheme.thinkingLabel(context).copyWith(color: color),
      ),
    );
  }
}
