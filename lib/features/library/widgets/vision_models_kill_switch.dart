import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/widgets/vlm_pipeline_relaunch_dialog.dart';

/// Dev Tools: enable/disable on-device vision (caption + CLIP + Gemma).
class VisionModelsKillSwitch extends StatefulWidget {
  const VisionModelsKillSwitch({
    super.key,
    required this.isConnected,
    this.onChanged,
  });

  final bool isConnected;
  final VoidCallback? onChanged;

  @override
  State<VisionModelsKillSwitch> createState() => _VisionModelsKillSwitchState();
}

class _VisionModelsKillSwitchState extends State<VisionModelsKillSwitch> {
  late bool _visionOn;

  @override
  void initState() {
    super.initState();
    _visionOn = UserPrefs().vlmPipelineTier != VlmPipelineTier.rawOnly;
  }

  bool get _locked => widget.isConnected;

  Future<void> _apply(bool enabled) async {
    if (_locked || enabled == _visionOn) {
      return;
    }
    final tier = enabled
        ? VlmPipelineTier.captionClipGemma
        : VlmPipelineTier.rawOnly;
    await UserPrefs().saveVlmPipelineTier(tier);
    setState(() {
      _visionOn = enabled;
    });
    widget.onChanged?.call();
    if (!mounted) {
      return;
    }
    await showVlmPipelineRelaunchDialog(context);
  }

  @override
  Widget build(BuildContext context) {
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
                    'Vision models',
                    style: TextStyle(
                      fontFamily: AppFonts.pixel,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textColorBlack,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _locked
                        ? (widget.isConnected
                              ? '⚠ Disconnect Halo to change'
                              : 'Requires On-Device Models enabled.')
                        : (_visionOn
                              ? 'ON — caption + CLIP + Gemma (default). '
                                    'Raw JPEG still uploads during conversing.'
                              : 'OFF — raw JPEG to LiveKit only; no VLM/CLIP/Gemma.'),
                    style: TextStyle(
                      fontSize: 11,
                      color: widget.isConnected
                          ? Colors.orange
                          : AppColors.textColorGrey,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: _visionOn,
              onChanged: _locked ? null : _apply,
              activeThumbColor: const Color(0xFF00E676),
              activeTrackColor: const Color(0xFF00E676).withValues(alpha: 0.3),
              inactiveThumbColor: Colors.grey,
              inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
            ),
          ],
        ),
      ],
    );
  }
}
