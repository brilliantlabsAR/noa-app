import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Shared chrome for every sheet that comes up from the bottom — Settings,
/// NPC creation, notifications.
///
/// One panel and one edge, so a sheet never reads as a different product than
/// the screen it came from.
///
/// The fill is the palette's pale blue with the thin black edge the speech
/// bubbles use — not `colorScheme.surface`, whose flat `#F5F3F0` grey arrived
/// in `c2ac2f36` (an onboarding commit) and belongs to no other surface in the
/// app. White island rows sit on it with clear separation.
///
/// A sheet that uses this styles its content for a light panel: island
/// surfaces, dark text. Do not darken the panel to make white-on-dark content
/// work — make the content match.
class OverlaySheetChrome extends StatelessWidget {
  const OverlaySheetChrome({
    super.key,
    required this.child,
    this.shrinkWrap = false,
    this.handleKey,
    this.onHandleDragDown,
  });

  final Widget child;

  /// On the grab handle's strip, for a coach mark that points at it.
  final Key? handleKey;

  /// A downward drag or flick on the handle strip. A draggable sheet only
  /// moves through its scrollable, so without this the handle itself does
  /// nothing when pulled.
  final VoidCallback? onHandleDragDown;

  /// True when the sheet is sized by its content (a modal bottom sheet) rather
  /// than filling a draggable sheet's box.
  final bool shrinkWrap;

  static const BorderRadius _radius = BorderRadius.vertical(
    top: Radius.circular(20),
  );
  static const BorderSide _edge = BorderSide(
    color: AppColors.overlayBubbleBorder,
    width: 1.5,
  );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.retroGreenLight,
        borderRadius: _radius,
        border: Border(top: _edge, left: _edge, right: _edge),
      ),
      child: ClipRRect(
        borderRadius: _radius,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 8 + 4 + 8 px, as before: the handle centred in its strip.
            _HandleStrip(
              key: handleKey,
              onDragDown: onHandleDragDown,
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textSecondary(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            if (shrinkWrap) Flexible(child: child) else Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// The handle's 120 × 20 strip; with [onDragDown], a pull of a few px down
/// (or a downward flick) calls it once per drag.
class _HandleStrip extends StatefulWidget {
  const _HandleStrip({super.key, required this.child, this.onDragDown});

  final Widget child;
  final VoidCallback? onDragDown;

  @override
  State<_HandleStrip> createState() => _HandleStripState();
}

class _HandleStripState extends State<_HandleStrip> {
  static const double _pullPx = 12;
  static const double _flickVelocity = 300;

  double _dy = 0;
  bool _fired = false;

  void _fire() {
    if (_fired) {
      return;
    }
    _fired = true;
    widget.onDragDown?.call();
  }

  @override
  Widget build(BuildContext context) {
    final strip = SizedBox(width: 120, height: 20, child: widget.child);
    if (widget.onDragDown == null) {
      return strip;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        _dy = 0;
        _fired = false;
      },
      onVerticalDragUpdate: (d) {
        _dy += d.delta.dy;
        if (_dy >= _pullPx) {
          _fire();
        }
      },
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) >= _flickVelocity) {
          _fire();
        }
      },
      child: strip,
    );
  }
}
