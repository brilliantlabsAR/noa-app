import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Retro-styled dropdown with animations
class RetroDropdown<T> extends StatefulWidget {
  final T? value;
  final List<RetroDropdownItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? label;
  final String? hintText;
  final bool enabled;
  final double width;
  final RetroAnimationStyle? entranceAnimation;
  final String? errorText;

  const RetroDropdown({
    super.key,
    this.value,
    required this.items,
    this.onChanged,
    this.label,
    this.hintText,
    this.enabled = true,
    this.width = double.infinity,
    this.entranceAnimation,
    this.errorText,
  });

  @override
  State<RetroDropdown<T>> createState() => _RetroDropdownState<T>();
}

class _RetroDropdownState<T> extends State<RetroDropdown<T>>
    with TickerProviderStateMixin {
  late AnimationController _expandController;
  late AnimationController _arrowController;
  late Animation<double> _expandAnimation;
  late Animation<double> _arrowRotation;
  bool _isExpanded = false;
  OverlayEntry? _overlayEntry;
  OverlayEntry? _barrierEntry;
  final _layerLink = LayerLink();

  @override
  void initState() {
    super.initState();

    _expandController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _arrowController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: const RetroStepCurve(steps: 6),
    );

    _arrowRotation = Tween<double>(begin: 0.0, end: 0.5).animate(
      CurvedAnimation(
        parent: _arrowController,
        curve: const RetroStepCurve(steps: 4),
      ),
    );
  }

  @override
  void dispose() {
    // Remove overlay without animating when disposing to avoid calling
    // AnimationController methods after dispose.
    _overlayEntry?.remove();
    _overlayEntry = null;
    // The full-screen tap-to-close layer too, or it outlives the dropdown
    // and swallows every touch on the screen.
    _barrierEntry?.remove();
    _barrierEntry = null;
    _expandController.dispose();
    _arrowController.dispose();
    super.dispose();
  }

  void _toggleDropdown() {
    if (!widget.enabled) return;

    setState(() {
      _isExpanded = !_isExpanded;
    });

    if (_isExpanded) {
      _arrowController.forward();
      _showOverlay();
    } else {
      _arrowController.reverse();
      _removeOverlay();
    }
  }

  void _showOverlay() {
    final RenderBox renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;
    // Fullscreen barrier to close on outside tap
    _barrierEntry = OverlayEntry(
      builder: (context) => Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleDropdown,
          child: const SizedBox.shrink(),
        ),
      ),
    );

    _overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        width: size.width,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: Offset(0, size.height + 2),
          child: Material(
            color: Colors.transparent,
            child: _buildDropdownMenu(),
          ),
        ),
      ),
    );

    final overlay = Overlay.of(context);
    overlay.insertAll([_barrierEntry!, _overlayEntry!]);
    _expandController.forward();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    _barrierEntry?.remove();
    _barrierEntry = null;
    // Animate close only if controller is still mounted (not in dispose path)
    if (mounted && _expandController.isAnimating == false) {
      try {
        _expandController.reverse();
      } catch (_) {
        // Safe-guard in case of edge timing
      }
    }
  }

  Widget _buildDropdownMenu() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        color: AppColors.retroGreenLight,
        border: Border.all(color: AppColors.primary, width: 2),
      ),
      child: AnimatedBuilder(
        animation: _expandAnimation,
        builder: (context, child) {
          return ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: _expandAnimation.value,
              child: child,
            ),
          );
        },
        child: ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: widget.items.length,
          itemBuilder: (context, index) {
            final item = widget.items[index];
            final isSelected = item.value == widget.value;

            return InkWell(
              onTap: () {
                widget.onChanged?.call(item.value);
                _toggleDropdown();
              },
              child:
                  Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.35)
                              : Colors.transparent,
                          border: Border(
                            bottom: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (item.icon != null) ...[
                              item.icon!,
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                item.label,
                                style: SharedWidgetTheme.dropdownItem(
                                  context,
                                  selected: isSelected,
                                ),
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check,
                                size: 16,
                                color: SharedWidgetTheme.dropdownText,
                              ),
                          ],
                        ),
                      )
                      .animate(delay: Duration(milliseconds: index * 30))
                      .slideX(
                        begin: -0.2,
                        end: 0,
                        duration: 200.ms,
                        curve: const RetroStepCurve(steps: 4),
                      )
                      .fadeIn(duration: 200.ms),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Nothing picked (or a value no item has) shows the hint. Never build a
    // placeholder item: `null as T` throws for a non-nullable T.
    final selectedItem = widget.items
        .where((item) => item.value == widget.value)
        .firstOrNull;

    Widget dropdown = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(widget.label!, style: SharedWidgetTheme.dropdownLabel(context)),
          const SizedBox(height: 4),
        ],

        CompositedTransformTarget(
          link: _layerLink,
          child: GestureDetector(
            onTap: _toggleDropdown,
            child: Container(
              width: widget.width,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: widget.enabled
                    ? AppColors.retroGreenLight
                    : SharedWidgetTheme.dropdownDisabledBackground,
                border: Border.all(
                  color: widget.errorText != null
                      ? SharedWidgetTheme.dropdownError
                      : (_isExpanded
                            ? AppColors.primary
                            : AppColors.primary.withValues(alpha: 0.75)),
                  width: _isExpanded ? 2.0 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  if (selectedItem?.icon != null) ...[
                    selectedItem!.icon!,
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      selectedItem?.label ?? widget.hintText ?? 'Select...',
                      style: SharedWidgetTheme.dropdownItem(
                        context,
                        opacity: widget.value == null ? 0.5 : 1.0,
                      ),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _arrowRotation,
                    builder: (context, child) {
                      return Transform.rotate(
                        angle: _arrowRotation.value * 3.14159,
                        child: Icon(
                          Icons.arrow_drop_down,
                          color: AppColors.primary.withValues(alpha: 0.75),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),

        if (widget.errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            widget.errorText!,
            style: SharedWidgetTheme.dropdownErrorText(context),
          ).animate().shake(
            hz: 4,
            offset: const Offset(2, 0),
            duration: 200.ms,
          ),
        ],
      ],
    );

    if (widget.entranceAnimation != null) {
      dropdown = dropdown.retro(widget.entranceAnimation!);
    }

    return dropdown;
  }
}

/// Item for RetroDropdown
class RetroDropdownItem<T> {
  final T value;
  final String label;
  final Widget? icon;

  const RetroDropdownItem({
    required this.value,
    required this.label,
    this.icon,
  });
}
