import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/app_haptics.dart';

/// The "candy" look from the Home dock and the Lab bar:
/// a coloured face with a dark outline sitting on a darker strip of the same
/// colour, which it sinks into when pressed. Shared by text fields and
/// buttons so every input and button in the app reads the same.
abstract final class CandyStyle {
  CandyStyle._();

  /// The darker strip under the face.
  static const double edge = 5;
  static const double outline = 1.5;
  static const double buttonRadius = 14;
  static const double fieldRadius = 16;

  /// Square icon buttons (✕, send) and a one-line field's face.
  static const double faceHeight = 48;

  /// The cream of text fields and light buttons (the Lab search field).
  static final Color cream = Color.lerp(
    AppColors.candyYellow,
    AppColors.surfaceCardLight,
    0.85,
  )!;

  /// A darker shade of [face] for its edge, as in the mockup.
  static Color edgeOf(Color face) => Color.lerp(face, Colors.black, 0.28)!;

  /// Dark ink on light faces, white on dark ones.
  static Color inkOn(Color face) => face.computeLuminance() < 0.3
      ? Colors.white
      : AppColors.textOnLightIsland;

  static BoxDecoration face(Color color, double radius) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: AppColors.overlayBubbleBorder, width: outline),
  );
}

/// A text field's candy face: cream, outlined, on its darker edge. Grows
/// with its [child] (a multi-line field), so it has no fixed height.
class CandyFieldFace extends StatelessWidget {
  const CandyFieldFace({
    super.key,
    required this.child,
    this.color,
    this.radius = CandyStyle.fieldRadius,
  });

  final Widget child;

  /// Defaults to [CandyStyle.cream].
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final face = color ?? CandyStyle.cream;
    return DecoratedBox(
      decoration: CandyStyle.face(CandyStyle.edgeOf(face), radius),
      child: Padding(
        padding: const EdgeInsets.only(bottom: CandyStyle.edge),
        child: DecoratedBox(
          decoration: CandyStyle.face(face, radius),
          child: child,
        ),
      ),
    );
  }
}

/// A candy button: [color] face on its darker edge, pressing in when
/// touched. Square with [width] = [faceHeight] (✕, send); with no [width]
/// it fills a tight parent (Done, actions) or hugs its child.
class CandyButton extends StatefulWidget {
  const CandyButton({
    super.key,
    required this.color,
    required this.child,
    required this.semanticLabel,
    this.onTap,
    this.width,
    this.faceHeight = CandyStyle.faceHeight,
    this.radius = CandyStyle.buttonRadius,
    this.dimmed = false,
    this.haptic = true,
  });

  final Color color;
  final Widget child;
  final String semanticLabel;

  /// Null: shown but not tappable.
  final VoidCallback? onTap;

  /// Null: as wide as the parent allows.
  final double? width;
  final double faceHeight;
  final double radius;

  /// Not ready (an empty field's send): the icon fades, the colour stays.
  final bool dimmed;
  final bool haptic;

  /// Face + edge.
  double get height => faceHeight + CandyStyle.edge;

  @override
  State<CandyButton> createState() => _CandyButtonState();
}

class _CandyButtonState extends State<CandyButton> {
  bool _down = false;

  void _setDown(bool down) {
    if (_down != down) {
      setState(() => _down = down);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final sink = _down && enabled ? CandyStyle.edge - 1 : 0.0;
    final face = widget.color;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setDown(true) : null,
        onTapUp: enabled ? (_) => _setDown(false) : null,
        onTapCancel: enabled ? () => _setDown(false) : null,
        onTap: enabled
            ? () {
                if (widget.haptic) {
                  AppHaptics.tick();
                }
                widget.onTap!();
              }
            : null,
        child: SizedBox(
          width: widget.width,
          child: Stack(
            children: [
              // The edge, under where the face rests.
              Positioned.fill(
                top: CandyStyle.edge,
                child: DecoratedBox(
                  decoration: CandyStyle.face(
                    CandyStyle.edgeOf(face),
                    widget.radius,
                  ),
                ),
              ),
              // Not positioned: the face sizes the button (it hugs its
              // child unless the parent or [width] makes it wider).
              AnimatedPadding(
                duration: const Duration(milliseconds: 70),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(
                  top: sink,
                  bottom: CandyStyle.edge - sink,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  // At least the face height; a label at large text grows
                  // the button instead of being clipped.
                  constraints: BoxConstraints(minHeight: widget.faceHeight),
                  decoration: CandyStyle.face(face, widget.radius),
                  alignment: Alignment.center,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: widget.dimmed ? 0.45 : 1,
                    child: IconTheme.merge(
                      data: IconThemeData(color: CandyStyle.inkOn(face)),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
