import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';

/// Soft status under a live user STT bubble.
///
/// Shown while [ChatConstants.userTranscriptStreamingKey] is set; removed when
/// the turn commits so the existing thinking / agent reply UX can take over.
class UserTranscribingHint extends StatefulWidget {
  const UserTranscribingHint({super.key});

  @override
  State<UserTranscribingHint> createState() => _UserTranscribingHintState();
}

class _UserTranscribingHintState extends State<UserTranscribingHint> {
  double _opacity = 0.45;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _opacity = _opacity > 0.7 ? 0.45 : 1.0;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.islandTextSecondary(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 2),
      child: AnimatedOpacity(
        opacity: _opacity,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        child: Text(
          ChatConstants.userTranscribingHintLabel,
          style: ChatTheme.thinkingLabel(context).copyWith(color: color),
        ),
      ),
    );
  }
}
