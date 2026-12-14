import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Simple, reusable collapsible container that matches TuneSection aesthetics
/// (blue border, subtle shadow) and avoids risky pop-in opacity animations.
///
/// Features:
/// - Full-width, highly-tappable header (56–60px height)
/// - Rotating chevron to indicate expanded/collapsed
/// - AnimatedSize for height-only transition (no opacity fades)
/// - Optional subtitle rendered on the right when collapsed
class CollapsibleContainer extends StatefulWidget {
  final String title;
  final Widget body;
  final Widget? subtitleWhenCollapsed;
  final IconData? leadingIcon;
  final Color? leadingIconColor;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  const CollapsibleContainer({
    super.key,
    required this.title,
    required this.body,
    this.subtitleWhenCollapsed,
    this.leadingIcon,
    this.leadingIconColor,
    this.initiallyExpanded = false,
    this.margin = const EdgeInsets.only(bottom: 16),
    this.padding = const EdgeInsets.all(12),
  });

  @override
  State<CollapsibleContainer> createState() => _CollapsibleContainerState();
}

class _CollapsibleContainerState extends State<CollapsibleContainer>
    with TickerProviderStateMixin {
  late bool _expanded;
  late final AnimationController _chevronCtrl;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _chevronCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: _expanded ? 0.5 : 0.0, // 0.5 turns = 180 degrees
    );
  }

  @override
  void dispose() {
    _chevronCtrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _chevronCtrl.forward();
    } else {
      _chevronCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color titleColor = AppColors.islandTextPrimary(context);
    final Color subtitleColor = AppColors.islandTextSecondary(context);

    return Container(
      margin: widget.margin,
      // No outline — the sheet already has the black border. A thin shadow on
      // the sheet colour is the only separator between sections.
      decoration: BoxDecoration(
        color: AppColors.retroGreenLight,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: _toggle,
            child: Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Builder(
                          builder: (context) => Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SharedWidgetTheme.collapsibleTitle(context),
                          ),
                        ),
                        if (!_expanded &&
                            widget.subtitleWhenCollapsed != null) ...[
                          const SizedBox(height: 4),
                          // Fixed 60px header: one subtitle line, or it overflows.
                          DefaultTextStyle.merge(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SharedWidgetTheme.collapsibleSubtitle(
                              context,
                            ).copyWith(color: subtitleColor),
                            child: widget.subtitleWhenCollapsed!,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  RotationTransition(
                    turns: Tween<double>(
                      begin: 0.0,
                      end: 0.5,
                    ).animate(_chevronCtrl),
                    child: Icon(Icons.expand_more, color: titleColor, size: 20),
                  ),
                ],
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Padding(padding: widget.padding, child: widget.body)
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
