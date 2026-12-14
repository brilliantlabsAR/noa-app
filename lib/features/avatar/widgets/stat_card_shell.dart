import 'package:material_ui/material_ui.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';

/// Translucent outer shell for the stat card.
class StatCardShell extends StatelessWidget {
  const StatCardShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: GrowthHudTheme.shellBackground(context),
        // Flush to device bottom — round top corners only.
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
