import 'package:material_ui/material_ui.dart';

import 'package:noa/features/avatar/widgets/stat_card_shell.dart';

/// Fixed-height card shell (overlay bubble surface) for the stats page.

class GrowthHudPageShell extends StatelessWidget {
  const GrowthHudPageShell({
    super.key,

    required this.cardHeight,

    required this.child,
  });

  final double cardHeight;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: cardHeight,
      width: double.infinity,
      child: StatCardShell(child: child),
    );
  }
}
