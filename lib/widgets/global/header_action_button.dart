import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// The round action button that sits in the header slot, top-right.
///
/// One geometry for every page that has one: Home's "+" (create an NPC) and
/// Mini Apps' "+" (create a program) land in the same place and read as the
/// same control, so only the colours change between them.
///
/// A page that draws its own copy positions it with [top], which puts it in
/// the same place as the shell header's: shell pages are full-bleed, so both
/// measure from the same origin.
class HeaderActionButton extends StatelessWidget {
  const HeaderActionButton({
    super.key,
    required this.onTap,
    required this.child,
    required this.fill,
    required this.border,
    this.tooltip,
  });

  /// The shell header's own padding above its Stack — the button's `top: 0`
  /// inside that header resolves to this much below the status bar.
  static const double topInset = 2;

  /// Absolute y for a page that positions its own copy.
  static double top(BuildContext context) =>
      MediaQuery.viewPaddingOf(context).top + topInset;

  /// Tap target; the painted circle is [circleSize] centred inside it.
  static const double hitSize = 48;
  static const double circleSize = 34;
  static const double borderWidth = 1.5;

  /// Right inset from the screen edge, for both the shell and a page's Stack.
  static const double rightInset = 16;

  final VoidCallback onTap;

  /// The glyph, already coloured by the caller.
  final Widget child;
  final Color fill;
  final Color border;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: SizedBox(
        width: hitSize,
        height: hitSize,
        child: Center(
          child: Container(
            width: circleSize,
            height: circleSize,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(color: border, width: borderWidth),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
    final label = tooltip;
    if (label == null) {
      return button;
    }
    return Tooltip(message: label, child: button);
  }
}
