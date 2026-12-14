import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/constants/app_fonts.dart';

/// One button of the Home dock (a "candy tile" with a label):
/// a coloured tile with a darker bottom edge that presses in when touched,
/// its icon and a small pixel label inside it (never text on the map).
class HomeCandyTile extends StatefulWidget {
  const HomeCandyTile({
    super.key,
    required this.color,
    required this.label,
    required this.onTap,
    this.glyph,
    this.child,
    this.semanticLabel,
    this.dimmed = false,
    this.dot = false,
    this.haptic = true,
    this.showLabel = true,
  }) : assert(glyph != null || child != null);

  static const double width = 58;
  static const double faceHeight = 56;

  /// The darker strip under the face; the face sinks into it when pressed.
  static const double edge = 5;

  /// Face + edge: the dock row's height.
  static const double height = faceHeight + edge;

  final Color color;

  /// Inside the tile under the icon ("Talk"); also what VoiceOver says
  /// unless [semanticLabel] is given.
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  /// The emoji; [child] instead for a spinner or an icon.
  final String? glyph;
  final Widget? child;

  /// Not ready: the icon fades (the tile keeps its colour); still tappable
  /// so the tap can explain why.
  final bool dimmed;

  /// A red dot in the corner: something new behind it.
  final bool dot;

  /// Off when [onTap] gives its own (the talk tile).
  final bool haptic;

  /// Off for an icon-only tile (the Lab's 🏠 and →): [label] is then only
  /// what VoiceOver says.
  final bool showLabel;

  @override
  State<HomeCandyTile> createState() => _HomeCandyTileState();
}

class _HomeCandyTileState extends State<HomeCandyTile> {
  bool _down = false;

  void _setDown(bool down) {
    if (_down != down) {
      setState(() => _down = down);
    }
  }

  @override
  Widget build(BuildContext context) {
    final face = widget.color;
    // A darker shade of the same colour, as in the mockup.
    final edgeColor = Color.lerp(face, Colors.black, 0.28)!;
    final sink = _down ? HomeCandyTile.edge - 1 : 0.0;
    // Dark on the soft candy colours; white on the black (talking) and red
    // (mic failed) Talk tile.
    final ink = face.computeLuminance() < 0.3
        ? Colors.white
        : AppColors.textOnLightIsland;
    final label = widget.semanticLabel ?? widget.label;
    return Semantics(
      button: true,
      label: widget.dot ? '$label, something new' : label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setDown(true),
        onTapUp: (_) => _setDown(false),
        onTapCancel: () => _setDown(false),
        onTap: () {
          if (widget.haptic) {
            HapticFeedback.selectionClick();
          }
          widget.onTap();
        },
        child: SizedBox(
          width: HomeCandyTile.width,
          height: HomeCandyTile.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The pressed-in edge.
              Positioned(
                left: 0,
                right: 0,
                top: HomeCandyTile.edge,
                height: HomeCandyTile.faceHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: edgeColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.overlayBubbleBorder,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                curve: Curves.easeOut,
                left: 0,
                right: 0,
                top: sink,
                height: HomeCandyTile.faceHeight,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    color: face,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.overlayBubbleBorder,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: widget.dimmed ? 0.45 : 1,
                        child: SizedBox(
                          height: 26,
                          child: Center(
                            child:
                                widget.child ??
                                Text(
                                  widget.glyph!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    height: 1,
                                  ),
                                ),
                          ),
                        ),
                      ),
                      if (widget.showLabel) const SizedBox(height: 4),
                      if (widget.showLabel)
                        MediaQuery.withNoTextScaling(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                            // The app's smooth face, not the pixel one: crisp
                            // at this size.
                            style: TextStyle(
                              fontFamily: AppFonts.smooth,
                              fontSize: 7.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              color: ink,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.dot)
                Positioned(
                  top: sink - 4,
                  right: -4,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.surfaceCardLight,
                        width: 1.5,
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
