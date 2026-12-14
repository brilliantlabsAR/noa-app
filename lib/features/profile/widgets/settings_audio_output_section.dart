import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/audio_route_device_mode.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/audio/loudness/halo_volume_loudness_map.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/features/profile/providers/halo_volume_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_tts_speed_slider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/audio_management_service.dart';
import 'package:noa/services/mic_muting_service.dart';
import 'package:noa/widgets/collapsible_container.dart';

/// Collapsible audio output route picker (Halo: Mute/Halo/Headphones/Phone ·
/// Phone: Mute/Phone).
class SettingsAudioOutputSection extends ConsumerStatefulWidget {
  const SettingsAudioOutputSection({super.key});

  @override
  ConsumerState<SettingsAudioOutputSection> createState() =>
      _SettingsAudioOutputSectionState();
}

class _AudioOutputOption {
  const _AudioOutputOption({
    required this.value,
    required this.icon,
    required this.label,
    this.svgAsset,
  });

  final String value;
  final IconData icon;
  final String label;
  final String? svgAsset;
}

class _SettingsAudioOutputSectionState
    extends ConsumerState<SettingsAudioOutputSection> {
  bool _a2dpAvailable = false;

  @override
  void initState() {
    super.initState();
    AudioManagementService.instance
        .getBluetoothAudioState()
        .then((state) {
          if (!mounted) {
            return;
          }
          setState(() {
            _a2dpAvailable = state?.isA2dpConnected ?? false;
          });
        })
        .catchError((_) {});
  }

  static const List<_AudioOutputOption> _allOptions = [
    _AudioOutputOption(
      value: AudioConstants.none,
      icon: Icons.volume_off_rounded,
      label: 'Mute',
    ),
    _AudioOutputOption(
      value: AudioConstants.bluetooth,
      icon: Icons.devices_other_rounded,
      label: 'Halo',
      svgAsset: 'assets/icons/menu/Glasses_White.svg',
    ),
    _AudioOutputOption(
      value: AudioConstants.headphones,
      icon: Icons.headphones_rounded,
      label: 'Headphones',
    ),
    _AudioOutputOption(
      value: AudioConstants.speaker,
      icon: Icons.volume_up_rounded,
      label: 'Phone',
    ),
  ];

  List<_AudioOutputOption> _visibleOptions({
    required TargetPlatform platform,
    required bool phoneMode,
  }) {
    var options = _allOptions.where(
      (o) => AudioRouteDeviceMode.isRouteVisibleForMode(
        routeValue: o.value,
        phoneMode: phoneMode,
      ),
    );

    if (platform == TargetPlatform.iOS) {
      options = options.where((o) => o.value != AudioConstants.headphones);
    }

    return options.toList();
  }

  @override
  Widget build(BuildContext context) {
    final phoneMode = ref.watch(glasslessModeNotifierProvider);
    final selectedValue = ref.watch(audioOutputProvider);
    final isSwitching = ref.watch(audioSwitchingStatusProvider);
    final isSpeaking = ref.watch(agentSpeakingProvider);
    final isDisabled = isSwitching || isSpeaking;
    final platform = Theme.of(context).platform;
    final isIos = platform == TargetPlatform.iOS;
    final options = _visibleOptions(platform: platform, phoneMode: phoneMode);
    final showHaloVolume = AudioRouteDeviceMode.showsHaloVolumeSlider(
      route: selectedValue,
      phoneMode: phoneMode,
    );

    return CollapsibleContainer(
      title: 'AUDIO OUTPUT',
      initiallyExpanded: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isDisabled)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Row(
                children: [
                  if (isSwitching) ...[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Switching...',
                      style: SettingsTheme.statusLine(context),
                    ),
                  ],
                  if (isSpeaking && !isSwitching) ...[
                    const Icon(
                      Icons.record_voice_over,
                      size: 16,
                      color: AppColors.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Consumer(
                      builder: (context, ref, _) {
                        final micMuting = ref.watch(
                          micMutingServiceProvider.notifier,
                        );
                        final canInterrupt =
                            micMuting.realtimeInterruptionEnabled &&
                            VasCapability.isSupported();
                        return Text(
                          canInterrupt
                              ? 'Speaking...\n(interruptible)'
                              : 'Speaking...\n(non-interruptible)',
                          style: SettingsTheme.statusLine(
                            context,
                            color: AppColors.primaryColor,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          Row(
            children: [
              for (final option in options)
                _AudioOptionTile(
                  option: option,
                  currentSelection: selectedValue,
                  enabled: !isDisabled,
                  a2dpAvailable: _a2dpAvailable,
                  onSelect: (route) =>
                      ref.read(audioOutputProvider.notifier).setRoute(route),
                ),
            ],
          ),
          if (showHaloVolume) ...[
            const SizedBox(height: 16),
            Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.volume_down_rounded,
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
                          overlayColor: AppColors.primaryColor.withValues(
                            alpha: 0.1,
                          ),
                        ),
                        child: Consumer(
                          builder: (context, ref, _) {
                            final volume = ref.watch(haloVolumeProvider);
                            return Slider(
                              value: volume.clamp(
                                0.0,
                                HaloVolumeLoudnessMap.uiMax,
                              ),
                              min: 0.0,
                              max: HaloVolumeLoudnessMap.uiMax,
                              onChanged: (val) {
                                ref
                                    .read(haloVolumeProvider.notifier)
                                    .setVolume(val);
                              },
                            );
                          },
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.volume_up_rounded,
                      size: 20,
                      color: AppColors.textColorGrey,
                    ),
                  ],
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final volume = ref.watch(haloVolumeProvider);
                    return Text(
                      HaloVolumeLoudnessMap.volumeLabel(volume),
                      style: SettingsTheme.apiKeyMeta(
                        context,
                        color: AppColors.textColorGrey,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
          if (VasCapability.isOnDeviceSpeechSupported()) ...[
            const SizedBox(height: 16),
            const SettingsTtsSpeedSlider(),
          ],
          if (!isIos) ...[
            const SizedBox(height: 8),
            Text(
              '"No audio" mutes TTS globally.',
              style: SettingsTheme.captionSmall(context)
                  .copyWith(color: AppColors.textColorGrey),
            ),
          ],
        ],
      ),
    );
  }
}

class _AudioOptionTile extends StatelessWidget {
  const _AudioOptionTile({
    required this.option,
    required this.currentSelection,
    required this.enabled,
    required this.a2dpAvailable,
    required this.onSelect,
  });

  final _AudioOutputOption option;
  final String currentSelection;
  final bool enabled;
  final bool a2dpAvailable;
  final Future<void> Function(String route) onSelect;

  @override
  Widget build(BuildContext context) {
    final value = option.value;
    final isHeadphones = value == AudioConstants.headphones;
    final isAvailable = (!isHeadphones || a2dpAvailable) && enabled;
    final isSelected = currentSelection == value && isAvailable;
    const Color activeBg = AppColors.primaryColorDark;
    final Color inactiveBg = AppColors.islandSurface(context);
    const Color activeFg = Colors.white;
    const Color inactiveFg = AppColors.textColorBlack;

    Widget iconWidget;
    if (option.svgAsset != null) {
      iconWidget = SvgPicture.asset(
        option.svgAsset!,
        width: 20,
        height: 20,
        colorFilter: ColorFilter.mode(
          isSelected ? activeFg : inactiveFg,
          BlendMode.srcIn,
        ),
      );
    } else {
      iconWidget = Icon(
        option.icon,
        size: 20,
        color: isSelected ? activeFg : inactiveFg,
      );
    }

    Widget inner = Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: isSelected ? activeBg : inactiveBg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(height: 4),
          Text(
            option.label,
            style: SettingsTheme.audioOptionLabel(
              context,
              color: isSelected ? activeFg : inactiveFg,
            ),
          ),
        ],
      ),
    );

    if (!isAvailable) {
      inner = Opacity(opacity: 0.4, child: inner);
    }

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        overlayColor: WidgetStateProperty.all<Color>(Colors.transparent),
        onTap: isAvailable ? () => onSelect(value) : null,
        child: inner,
      ),
    );
  }
}
