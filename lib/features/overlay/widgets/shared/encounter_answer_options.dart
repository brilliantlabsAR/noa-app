import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/overlay/theme/overlay_theme.dart';
import 'package:noa/features/overlay/widgets/shared/pixel_bubble_theme.dart';

/// Tappable answers under the question bubble (non-combat, PvP quiz).
///
/// Renders however many [options] arrive (2–4), in the same pixel-bubble
/// language as the question above them. A tap reports the option's index; the
/// text input is not shown while options are on screen.
class EncounterAnswerOptions extends StatelessWidget {
  const EncounterAnswerOptions({
    super.key,
    required this.options,
    required this.onSelected,
    this.selectedIndex,
    this.correctIndex,
    this.maxWidthFactor = 0.82,
  });

  final List<String> options;
  final ValueChanged<int> onSelected;

  /// The tapped option; taps are off while it is set.
  final int? selectedIndex;

  /// Once judged: the right option paints green, a wrong pick red.
  final int? correctIndex;

  /// Matches [PixelBubble.maxWidthFactor] so answers line up with the question.
  final double maxWidthFactor;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * maxWidthFactor,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _AnswerOptionButton(
                label: options[i],
                onTap: selectedIndex == null ? () => onSelected(i) : null,
                verdict: _verdictFor(i),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color? _verdictFor(int index) {
    final correct = correctIndex;
    if (correct == null) {
      return null;
    }
    if (index == correct) {
      return AppColors.success;
    }
    if (index == selectedIndex) {
      return AppColors.accent;
    }
    return null;
  }
}

class _AnswerOptionButton extends StatefulWidget {
  const _AnswerOptionButton({
    required this.label,
    required this.onTap,
    this.verdict,
  });

  final String label;
  final VoidCallback? onTap;

  /// Fill once the answer is judged; null keeps the bubble colours.
  final Color? verdict;

  @override
  State<_AnswerOptionButton> createState() => _AnswerOptionButtonState();
}

class _AnswerOptionButtonState extends State<_AnswerOptionButton> {
  static const double _raisedEdge = 4;
  static const double _pressedEdge = 1;

  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = PixelBubbleTheme.forVariant(context: context, isBlue: false);
    final edge = _pressed ? _pressedEdge : _raisedEdge;
    final sink = _raisedEdge - edge;

    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        onTap: widget.onTap,
        // Pixel-button press: the raised edge collapses and the face sinks.
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          margin: EdgeInsets.only(top: sink, left: sink),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: widget.verdict ?? theme.backgroundColor,
            borderRadius: BorderRadius.circular(18),
            border: Border(
              bottom: BorderSide(color: theme.borderColor, width: edge),
              right: BorderSide(color: theme.borderColor, width: edge),
            ),
          ),
          child: Text(
            widget.label,
            style: OverlayTheme.bubbleBody(context, isBlue: false).copyWith(
              color: widget.verdict == null
                  ? theme.textColor
                  : AppColors.textOnPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
