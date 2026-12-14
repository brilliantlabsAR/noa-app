import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/audio/loudness/halo_volume_loudness_map.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Dev Tools: Halo TTS Boost zone (100–150%) and makeup-gain override.
///
/// Both write the same makeup pref; firmware volume stays on Settings.
class HaloTtsBoostPanel extends ConsumerStatefulWidget {
  const HaloTtsBoostPanel({super.key});

  @override
  ConsumerState<HaloTtsBoostPanel> createState() => _HaloTtsBoostPanelState();
}

class _HaloTtsBoostPanelState extends ConsumerState<HaloTtsBoostPanel> {
  late double _makeupDb;

  @override
  void initState() {
    super.initState();
    _makeupDb = UserPrefs().haloTtsMakeupGainDb;
  }

  Future<void> _applyMakeupDb(double value) async {
    final clamped = value.clamp(0.0, HaloVolumeLoudnessMap.makeupAtBoostMaxDb);
    await UserPrefs().saveHaloTtsMakeupGainDb(clamped);
    if (!mounted) {
      return;
    }
    setState(() {
      _makeupDb = clamped;
    });
    try {
      ref
          .read(deviceControllerProvider.notifier)
          .invalidateHaloTtsPcmConditioner();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final boostUi = HaloVolumeLoudnessMap.boostUiFromMakeupDb(_makeupDb);
    final boostPct = (boostUi * 100).round();
    final isDefault =
        (_makeupDb - HaloVolumeLoudnessMap.makeupAtUnityDb).abs() < 0.01;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.primaryColor, width: 2),
        borderRadius: BorderRadius.circular(8),
        color: const Color(0xFFF5F5F5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Halo TTS Boost / makeup',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.primaryColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Engineering only. Boost 100–150% raises app PCM makeup '
            '+15 → +24 dB. The makeup slider overrides it directly (0–24 dB). '
            'Firmware volume stays on Settings (max 60%). Applies from the '
            'next TTS chunk.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Text(
            HaloVolumeLoudnessMap.isBoost(_makeupDb)
                ? 'Boost · $boostPct%'
                : 'Boost · 100% (off)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Slider(
            value: boostUi,
            min: 1.0,
            max: HaloVolumeLoudnessMap.boostUiMax,
            divisions: 10,
            label: '$boostPct%',
            onChanged: (v) {
              setState(() {
                _makeupDb = HaloVolumeLoudnessMap.boostMakeupGainDb(v);
              });
            },
            onChangeEnd: (v) =>
                _applyMakeupDb(HaloVolumeLoudnessMap.boostMakeupGainDb(v)),
          ),
          const SizedBox(height: 4),
          Text(
            'Makeup gain  ${_makeupDb.toStringAsFixed(1)} dB'
            '${isDefault ? ' (default)' : ''}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Slider(
            value: _makeupDb.clamp(
              0.0,
              HaloVolumeLoudnessMap.makeupAtBoostMaxDb,
            ),
            min: 0,
            max: HaloVolumeLoudnessMap.makeupAtBoostMaxDb,
            divisions: 48,
            label: '${_makeupDb.toStringAsFixed(1)} dB',
            onChanged: (v) {
              setState(() {
                _makeupDb = v;
              });
            },
            onChangeEnd: _applyMakeupDb,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: isDefault
                  ? null
                  : () => _applyMakeupDb(HaloVolumeLoudnessMap.makeupAtUnityDb),
              child: const Text('Reset to +15 dB'),
            ),
          ),
        ],
      ),
    );
  }
}
