import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/services/device_mode_switch_service.dart';
import 'package:noa/services/device_mode_switch_state.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

/// Segmented Halo / Phone mode selector used in settings and connection UI.
class DeviceModeSegmentedControl extends ConsumerStatefulWidget {
  const DeviceModeSegmentedControl({
    super.key,
    this.compact = false,
    this.outlined = false,
  });

  final bool compact;

  /// Kept for callers; the control always draws the borderless pill, with
  /// the selected segment filling its half edge to edge.
  final bool outlined;

  @override
  ConsumerState<DeviceModeSegmentedControl> createState() =>
      _DeviceModeSegmentedControlState();
}

class _DeviceModeSegmentedControlState
    extends ConsumerState<DeviceModeSegmentedControl> {
  bool _switching = false;

  Future<void> _onModeSelected(bool phoneMode) async {
    // Allow user tap anytime except mid-switch — scanning/reconnect are cancelled.
    if (_switching || isDeviceModeSwitchInProgress()) {
      return;
    }

    final currentlyPhone = ref.read(glasslessModeNotifierProvider);
    if (currentlyPhone == phoneMode) {
      return;
    }

    if (needsDeviceModeSwitchConfirmation(ref)) {
      final confirmed = await confirmDeviceModeSwitch(
        context,
        ref,
        phoneMode: phoneMode,
      );
      if (!confirmed || !mounted) {
        return;
      }
    }

    // Capture container before awaits — Settings overlay can unmount mid-switch.
    // Do not gray-out for BLE reconnect: switch service no longer awaits it.
    final container = ProviderScope.containerOf(context);
    setState(() {
      _switching = true;
    });

    try {
      await applyDeviceMode(container, phoneMode: phoneMode);
    } finally {
      if (mounted) {
        setState(() {
          _switching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final phoneMode = ref.watch(glasslessModeNotifierProvider);
    ref.watch(bluetoothStatusProvider.select((s) => s.displayState));
    ref.watch(deviceModeSwitchInProgressProvider);

    final disabled = _switching || isDeviceModeSwitchInProgress();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.compact) ...[
          Text(
            'DEVICE MODE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.textColorGrey,
            ),
          ),
          const SizedBox(height: 8),
        ],
        SlidingPillSegmentedControl<bool>(
          selected: phoneMode,
          disabled: disabled,
          onSelected: _onModeSelected,
          segments: [
            PillSegment<bool>(
              value: false,
              label: 'Halo',
              iconBuilder: (color) => SvgPicture.asset(
                'assets/icons/menu/Glasses_White.svg',
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
            ),
            PillSegment<bool>(
              value: true,
              label: 'Phone',
              iconBuilder: (color) =>
                  Icon(Icons.smartphone_outlined, size: 18, color: color),
            ),
          ],
        ),
        if (_switching) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 2),
        ],
        if (!widget.compact) ...[
          const SizedBox(height: 6),
          Text(
            phoneMode
                ? 'Using your phone microphone — Halo Bluetooth is paused.'
                : 'Using your Halo glasses for audio and display.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textColorGrey),
          ),
        ],
      ],
    );
  }
}
