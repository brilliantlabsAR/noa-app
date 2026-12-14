import 'package:material_ui/material_ui.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble_theme.dart';

/// Who is speaking, over their bubble: white text on a small blue plate with
/// the bubbles' pixel edge. Plain white text vanished on a light map.
class OverlayNameTag extends StatelessWidget {
  const OverlayNameTag(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    final bubble = PixelBubbleTheme.forVariant(context: context, isBlue: true);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: OverlayTheme.wizardActionFill(context),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          bottom: BorderSide(color: bubble.borderColor, width: 2),
          right: BorderSide(color: bubble.borderColor, width: 2),
        ),
      ),
      child: Text(
        name.toUpperCase(),
        style: OverlayTheme.opponentTag(context),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
