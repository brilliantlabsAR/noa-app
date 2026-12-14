import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_theme.dart';

/// A popup context menu component using Flutter's native showMenu().
///
/// Provides a positioned popup menu with retro styling, supporting
/// icons, destructive actions, toggle items, and dividers.
///
/// Example usage:
/// ```dart
/// BaseContextMenu.show(
///   context: context,
///   position: details.globalPosition, // from GestureDetector
///   items: [
///     BaseContextMenuItem(label: 'Edit', icon: Icons.edit, onTap: _edit),
///     BaseContextMenuItem(label: 'Duplicate', icon: Icons.copy, onTap: _duplicate),
///     const BaseContextMenuDivider(),
///     BaseContextMenuItem(
///       label: 'Delete',
///       icon: Icons.delete,
///       isDestructive: true,
///       onTap: _delete,
///     ),
///   ],
///   title: 'Options',
/// );
/// ```
class BaseContextMenu {
  // Retro styling colors - solid blue menu background
  static const Color _menuBackground = Color(0xFF5BA4D9);
  static const Color _textColor = Colors.white;
  static const Color _dividerColor = Colors.white24;

  /// Show the context menu as a popup at the specified position.
  ///
  /// [context] - BuildContext for showing the menu
  /// [position] - Global position (Offset) where menu should appear
  /// [items] - List of menu items to display
  /// [title] - Optional title displayed as header in the menu
  static Future<void> show({
    required BuildContext context,
    required Offset position,
    required List<BaseContextMenuEntry> items,
    String? title,
  }) async {
    // Haptic feedback on open
    HapticFeedback.mediumImpact();

    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    final RelativeRect positionRect = RelativeRect.fromRect(
      Rect.fromLTWH(position.dx, position.dy, 0, 0),
      Offset.zero & overlay.size,
    );

    // Build the popup menu items
    final List<PopupMenuEntry<int>> menuItems = _buildMenuItems(
      context: context,
      items: items,
      title: title,
    );

    final int? selectedIndex = await showMenu<int>(
      context: context,
      position: positionRect,
      items: menuItems,
      elevation: 8,
      color: _menuBackground,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 200),
    );

    // Handle selection
    if (selectedIndex != null && selectedIndex >= 0) {
      int currentIndex = 0;
      for (final entry in items) {
        if (entry is BaseContextMenuItem) {
          if (currentIndex == selectedIndex && entry.enabled) {
            HapticFeedback.lightImpact();
            entry.onTap?.call();
            break;
          }
          currentIndex++;
        }
      }
    }
  }

  static List<PopupMenuEntry<int>> _buildMenuItems({
    required BuildContext context,
    required List<BaseContextMenuEntry> items,
    String? title,
  }) {
    final List<PopupMenuEntry<int>> menuItems = [];
    int itemIndex = 0;

    // Add title header if provided
    if (title != null && title.isNotEmpty) {
      menuItems.add(_TitleHeader(title: title));
    }

    for (final entry in items) {
      if (entry is BaseContextMenuDivider) {
        menuItems.add(const _StyledDivider());
      } else if (entry is BaseContextMenuSwitch) {
        menuItems.add(_StyledMenuSwitch(entry: entry));
      } else if (entry is BaseContextMenuItem) {
        menuItems.add(_StyledMenuItem(item: entry, index: itemIndex));
        itemIndex++;
      }
    }

    return menuItems;
  }
}

/// Custom title header for the popup menu
class _TitleHeader extends PopupMenuEntry<int> {
  final String title;

  const _TitleHeader({required this.title});

  @override
  double get height => 44;

  @override
  bool represents(int? value) => false;

  @override
  State<_TitleHeader> createState() => _TitleHeaderState();
}

class _TitleHeaderState extends State<_TitleHeader> {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: BaseContextMenu._dividerColor, width: 1),
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          widget.title,
          style: AppTheme.textTitleMedium.copyWith(
            color: BaseContextMenu._textColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

/// Custom styled divider for the popup menu
class _StyledDivider extends PopupMenuEntry<int> {
  const _StyledDivider();

  @override
  double get height => 9;

  @override
  bool represents(int? value) => false;

  @override
  State<_StyledDivider> createState() => _StyledDividerState();
}

class _StyledDividerState extends State<_StyledDivider> {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 9,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(height: 1, color: BaseContextMenu._dividerColor),
    );
  }
}

/// A menu entry that renders as a label + Switch row.
class _StyledMenuSwitch extends PopupMenuEntry<int> {
  final BaseContextMenuSwitch entry;
  const _StyledMenuSwitch({required this.entry});

  @override
  double get height => 48;

  @override
  bool represents(int? value) => false;

  @override
  State<_StyledMenuSwitch> createState() => _StyledMenuSwitchState();
}

class _StyledMenuSwitchState extends State<_StyledMenuSwitch> {
  late bool _value;

  @override
  void initState() {
    super.initState();
    _value = widget.entry.value;
  }

  @override
  Widget build(BuildContext context) {
    const textColor = BaseContextMenu._textColor;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (widget.entry.icon != null) ...[
            Icon(widget.entry.icon, size: 16, color: textColor),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              widget.entry.label,
              style: AppTheme.textBodySmall.copyWith(
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Transform.scale(
            scale: 0.75,
            child: Switch(
              value: _value,
              activeThumbColor: Colors.white,
              activeTrackColor: Colors.white.withValues(alpha: 0.4),
              inactiveThumbColor: Colors.white60,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.15),
              onChanged: (val) {
                setState(() => _value = val);
                widget.entry.onChanged(val);
                // Close menu after toggling
                Navigator.of(context).pop(-1);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom styled menu item for the popup menu
class _StyledMenuItem extends PopupMenuEntry<int> {
  final BaseContextMenuItem item;
  final int index;

  const _StyledMenuItem({required this.item, required this.index});

  @override
  double get height => 44;

  @override
  bool represents(int? value) => value == index;

  @override
  State<_StyledMenuItem> createState() => _StyledMenuItemState();
}

class _StyledMenuItemState extends State<_StyledMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const textColor = BaseContextMenu._textColor;
    const disabledTextColor = Colors.white38;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: InkWell(
        onTap: widget.item.enabled
            ? () => Navigator.of(context).pop(widget.index)
            : null,
        hoverColor: Colors.white.withValues(alpha: 0.15),
        splashColor: Colors.white.withValues(alpha: 0.25),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _isHovered && widget.item.enabled
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.transparent,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.item.label,
              style: AppTheme.textBodySmall.copyWith(
                fontWeight: FontWeight.w700,
                color: widget.item.enabled ? textColor : disabledTextColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

/// Base class for context menu entries (items and dividers)
sealed class BaseContextMenuEntry {
  const BaseContextMenuEntry();
}

/// Data class for context menu items.
///
/// Supports various configurations:
/// - Standard items with label, icon, and color
/// - Destructive items (displayed in red)
/// - Toggle items (shows checkmark when active)
/// - Disabled items (greyed out, non-interactive)
/// - Keyboard shortcut hints
class BaseContextMenuItem extends BaseContextMenuEntry {
  /// The text label displayed for this menu item.
  final String label;

  /// Optional icon displayed before the label.
  final IconData? icon;

  /// Custom color for the item. Overridden by [isDestructive].
  final Color? color;

  /// Callback when the item is tapped.
  final VoidCallback? onTap;

  /// Whether this is a destructive action (displays in red).
  final bool isDestructive;

  /// Whether this item represents a toggle state.
  final bool isToggle;

  /// Current toggle state (only used when [isToggle] is true).
  final bool? toggleValue;

  /// Keyboard shortcut hint displayed on the right side.
  final String? shortcut;

  /// Whether the item is enabled. Disabled items are greyed out.
  final bool enabled;

  const BaseContextMenuItem({
    required this.label,
    this.icon,
    this.color,
    this.onTap,
    this.isDestructive = false,
    this.isToggle = false,
    this.toggleValue,
    this.shortcut,
    this.enabled = true,
  });

  /// Creates a copy of this item with the given fields replaced.
  BaseContextMenuItem copyWith({
    String? label,
    IconData? icon,
    Color? color,
    VoidCallback? onTap,
    bool? isDestructive,
    bool? isToggle,
    bool? toggleValue,
    String? shortcut,
    bool? enabled,
  }) {
    return BaseContextMenuItem(
      label: label ?? this.label,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      onTap: onTap ?? this.onTap,
      isDestructive: isDestructive ?? this.isDestructive,
      isToggle: isToggle ?? this.isToggle,
      toggleValue: toggleValue ?? this.toggleValue,
      shortcut: shortcut ?? this.shortcut,
      enabled: enabled ?? this.enabled,
    );
  }
}

/// A visual divider between menu item groups.
class BaseContextMenuDivider extends BaseContextMenuEntry {
  const BaseContextMenuDivider();
}

/// A menu entry that renders as a label + inline Switch toggle.
/// Useful for boolean settings like Auto-update.
class BaseContextMenuSwitch extends BaseContextMenuEntry {
  final String label;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool> onChanged;

  const BaseContextMenuSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
  });
}
