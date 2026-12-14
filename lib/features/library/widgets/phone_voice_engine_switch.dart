import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// Dev Tools (iOS): phone mic from the shared voice-processing engine (mic +
/// on-device TTS on one engine, Apple AEC sees the TTS) vs the `record` plugin.
///
/// A/B for phone mode: shared engine cancels more echo but squashes the
/// user's voice while TTS plays (harder barge-in); `record` is the opposite.
/// Default off. Applies on the next phone-mic start (toggle Phone mode or reconnect).
class PhoneVoiceEngineSwitch extends StatefulWidget {
  const PhoneVoiceEngineSwitch({super.key});

  @override
  State<PhoneVoiceEngineSwitch> createState() => _PhoneVoiceEngineSwitchState();
}

class _PhoneVoiceEngineSwitchState extends State<PhoneVoiceEngineSwitch> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    _enabled = UserPrefs().phoneVoiceEngineEnabled;
  }

  Future<void> _apply(bool enabled) async {
    if (enabled == _enabled) {
      return;
    }
    await UserPrefs().savePhoneVoiceEngineEnabled(enabled);
    setState(() {
      _enabled = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isIOS) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Phone mic: shared engine',
                    style: TextStyle(
                      fontFamily: AppFonts.pixel,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textColorBlack,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _enabled
                        ? 'ON — mic + TTS share one iOS voice engine. Less '
                              'echo, harder to interrupt. Next mic start.'
                        : 'OFF — record plugin mic (old path). Easier to '
                              'interrupt, more echo. Next mic start.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textColorGrey,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: _enabled,
              onChanged: _apply,
              activeThumbColor: const Color(0xFF00E5FF),
              activeTrackColor: const Color(0xFF00E5FF).withValues(alpha: 0.3),
              inactiveThumbColor: Colors.grey,
              inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
            ),
          ],
        ),
      ],
    );
  }
}
