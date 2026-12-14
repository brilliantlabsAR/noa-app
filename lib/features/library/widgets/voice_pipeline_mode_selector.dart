import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/providers/vas_mode_override_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Developer Tools selector forcing the voice pipeline mode for testing.
/// Renders nothing when [VasCapability.devPipelineOverrideEnabled] is false
/// (release builds):
/// Auto (hardware) / Hybrid / Full On-Device.
///
/// The override is applied through [VasCapability.setModeOverride], so every
/// capability gate — `VoiceSessionMode.resolve()`, session model loading, AEC,
/// and the `VoiceSessionBehavior` overlay routing — follows it consistently.
///
/// Options above the hardware ceiling are disabled (a hybrid-only Snapdragon
/// cannot force Full On-Device). Changing the override requires no connected
/// device — the next session join picks up the new mode.
class VoicePipelineModeSelector extends ConsumerWidget {
  const VoicePipelineModeSelector({super.key, required this.isConnected});

  /// When true (device connected), the selector is locked — same rule as the
  /// On-Device Models toggle, so running models never need mid-session
  /// teardown.
  final bool isConnected;

  static const Color _accent = Color(0xFF4eaef9);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!VasCapability.devPipelineOverrideEnabled) {
      return const SizedBox.shrink();
    }
    final override = ref.watch(vasModeOverrideNotifierProvider);
    final effectiveMode = VoiceSessionMode.resolve();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Voice Pipeline (Test)",
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.textColorBlack,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isConnected
              ? "⚠ Disconnect device to change pipeline"
              : "Force a pipeline for testing. Applies on next session.",
          style: TextStyle(
            fontSize: 11,
            color: isConnected ? Colors.orange : AppColors.textColorGrey,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in VasModeOverride.values)
              _buildOptionChip(ref, option, selected: override == option),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          "Effective next session: ${_modeLabel(effectiveMode)}",
          style: const TextStyle(
            fontSize: 10,
            fontFamily: 'Courier',
            fontWeight: FontWeight.bold,
            color: _accent,
          ),
        ),
      ],
    );
  }

  Widget _buildOptionChip(
    WidgetRef ref,
    VasModeOverride option, {
    required bool selected,
  }) {
    final available = _isOptionAvailable(option);
    final enabled = !isConnected && available;

    return ChoiceChip(
      label: Text(
        _optionLabel(option),
        style: TextStyle(
          fontFamily: AppFonts.pixel,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: selected
              ? Colors.white
              : enabled
              ? AppColors.textColorBlack
              : Colors.grey,
        ),
      ),
      selected: selected,
      onSelected: enabled
          ? (_) {
              ref
                  .read(vasModeOverrideNotifierProvider.notifier)
                  .setOverride(option);
            }
          : null,
      selectedColor: _accent,
      backgroundColor: Colors.white,
      side: BorderSide(color: enabled ? _accent : Colors.grey, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
    );
  }

  /// Overrides can only restrict below the hardware ceiling.
  bool _isOptionAvailable(VasModeOverride option) {
    switch (option) {
      case VasModeOverride.auto:
        return true;
      case VasModeOverride.hybridListening:
        return VasCapability.isOnDeviceListeningSupported();
      case VasModeOverride.fullOnDevice:
        return VasCapability.isSpeechHardwareCapable();
    }
  }

  String _optionLabel(VasModeOverride option) {
    switch (option) {
      case VasModeOverride.auto:
        return 'AUTO';
      case VasModeOverride.hybridListening:
        return 'HYBRID';
      case VasModeOverride.fullOnDevice:
        return 'FULL ON-DEVICE';
    }
  }

  String _modeLabel(VoiceSessionMode mode) {
    switch (mode) {
      case VoiceSessionMode.hybridListening:
        return 'hybridListening (local VAD+WW, cloud speech)';
      case VoiceSessionMode.fullOnDevice:
        return 'fullOnDevice (Whisper + TTS local)';
    }
  }
}
