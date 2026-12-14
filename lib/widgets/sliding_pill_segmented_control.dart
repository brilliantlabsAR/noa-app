import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// One choice in a [SlidingPillSegmentedControl].
class PillSegment<T> {
  const PillSegment({
    required this.value,
    required this.label,
    this.iconBuilder,
  });

  final T value;
  final String label;

  /// Optional leading icon, drawn in the segment's current text color.
  final Widget Function(Color color)? iconBuilder;
}

/// Light track with a blue stadium pill sliding under the selected segment,
/// so the selection is a whole rounded button on both ends — no border, no
/// straight inner cut. Same control in Settings (Halo / Phone), the map "+"
/// sheet and the MiniApps page, so every switch in the app reads the same.
class SlidingPillSegmentedControl<T> extends StatelessWidget {
  const SlidingPillSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
    this.disabled = false,
  }) : assert(segments.length >= 2, 'A pill needs at least two segments');

  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool disabled;

  static const double height = 44;
  static const double _inset = 3;
  static const Duration slide = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final count = segments.length;
    var index = segments.indexWhere((s) => s.value == selected);
    if (index < 0) {
      index = 0;
    }
    // -1 (left) … +1 (right) for the pill's slot.
    final x = count == 1 ? 0.0 : -1 + 2 * index / (count - 1);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.islandSurface(context),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.all(_inset),
          child: Stack(
            children: [
              AnimatedAlign(
                alignment: Alignment(x, 0),
                duration: slide,
                curve: Curves.easeOutCubic,
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.primaryColorDark,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Row(
                  children: [
                    for (final segment in segments)
                      Expanded(
                        child: _Segment(
                          label: segment.label,
                          selected: segment.value == selected,
                          disabled: disabled,
                          onTap: () => onSelected(segment.value),
                          iconBuilder: segment.iconBuilder,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.disabled,
    required this.onTap,
    required this.iconBuilder,
  });

  final String label;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;
  final Widget Function(Color color)? iconBuilder;

  @override
  Widget build(BuildContext context) {
    final base = selected ? Colors.white : AppColors.textColorBlack;
    final color = disabled ? base.withValues(alpha: 0.38) : base;
    final style = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: color, fontWeight: FontWeight.w700);
    final icon = iconBuilder;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !disabled,
      label: label,
      child: InkWell(
        onTap: disabled || selected ? null : onTap,
        borderRadius: BorderRadius.circular(999),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[icon(color), const SizedBox(width: 8)],
              // Flexible so a long label ellipsizes on a narrow phone
              // instead of overflowing the segment.
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: SlidingPillSegmentedControl.slide,
                  style: style ?? TextStyle(color: color),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
