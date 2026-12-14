import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/widgets/components/base_button.dart' as base;

/// Full-width retry control for on-device model load failures.
class AiModelReloadButton extends StatelessWidget {
  const AiModelReloadButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: base.BaseButton(
        text: busy ? 'Reloading AI Models…' : 'Reload AI Models',
        icon: Icons.refresh_rounded,
        onPressed: busy ? null : onPressed,
        enabled: !busy,
        primaryColor: AppColors.primary,
        width: double.infinity,
        height: 40,
      ),
    );
  }
}
