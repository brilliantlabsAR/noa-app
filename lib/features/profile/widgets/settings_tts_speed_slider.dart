import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/tts_speed_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/profile/providers/tts_speed_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// On-device speech speed, under the Halo volume slider. Same track style as
/// the volume slider. Applies from the next reply.
class SettingsTtsSpeedSlider extends ConsumerWidget {
  const SettingsTtsSpeedSlider({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(ttsSpeedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Speech speed',
          style: SettingsTheme.apiKeyMeta(
            context,
            color: AppColors.textColorGrey,
          ),
        ),
        Row(
          children: [
            const Icon(
              Icons.slow_motion_video_rounded,
              size: 20,
              color: AppColors.textColorGrey,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: AppColors.primaryColor,
                  inactiveTrackColor: AppColors.primaryColor.withValues(
                    alpha: 0.2,
                  ),
                  thumbColor: AppColors.primaryColor,
                  overlayColor: AppColors.primaryColor.withValues(alpha: 0.1),
                  // A discrete slider's value bubble is a follower layer
                  // painted before this page's leader (debug assertion).
                  // The label sits below the slider instead.
                  showValueIndicator: ShowValueIndicator.never,
                ),
                child: Slider(
                  value: TtsSpeedConstants.clamp(speed),
                  min: TtsSpeedConstants.min,
                  max: TtsSpeedConstants.max,
                  divisions: TtsSpeedConstants.divisions,
                  onChanged: (val) {
                    ref.read(ttsSpeedProvider.notifier).setSpeed(val);
                  },
                ),
              ),
            ),
            const Icon(
              Icons.fast_forward_rounded,
              size: 20,
              color: AppColors.textColorGrey,
            ),
          ],
        ),
        Center(
          child: Text(
            TtsSpeedConstants.label(speed),
            style: SettingsTheme.apiKeyMeta(
              context,
              color: AppColors.textColorGrey,
            ),
          ),
        ),
      ],
    );
  }
}
