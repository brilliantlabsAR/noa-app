import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/global/header_system.dart';

/// A widget that automatically handles header spacing using HeaderSystem
///
/// This widget eliminates the need for manual padding calculations by automatically
/// applying the correct top spacing based on floating headers. It supports both
/// scrollable and non-scrollable content with proper SafeArea handling.
class HeaderAwareContent extends StatelessWidget {
  const HeaderAwareContent({
    super.key,
    required this.child,
    this.scrollable = false,
    this.physics,
    this.padding = EdgeInsets.zero,
    this.controller,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    this.suppressHeaderPadding = false,
    this.useBottomSafeArea = true,
  });

  /// The content to display with header-aware spacing
  final Widget child;

  /// Whether the content should be scrollable
  final bool scrollable;

  /// Custom scroll physics (defaults to BouncingScrollPhysics for scrollable content)
  final ScrollPhysics? physics;

  /// Additional padding to apply to the content (in addition to header spacing)
  final EdgeInsets padding;

  /// Optional scroll controller for scrollable content
  final ScrollController? controller;

  /// How to dismiss the keyboard when scrolling
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  /// When true, disables automatic header top padding. Useful when content is already
  /// bounded beneath a global header (e.g., inside NavigationShell page band).
  final bool suppressHeaderPadding;

  /// Whether to apply bottom SafeArea padding. For in-tree overlays or bounded bands,
  /// set this to false to avoid double bottom spacing.
  final bool useBottomSafeArea;

  @override
  Widget build(BuildContext context) {
    // Calculate the top padding needed for headers
    final headerPadding = EdgeInsets.only(
      top: suppressHeaderPadding
          ? 0.0
          : HeaderSystem.calculateTotalHeaderHeight(context),
    );

    // Combine header padding with any additional padding
    final totalPadding = EdgeInsets.only(
      top: headerPadding.top + padding.top,
      left: padding.left,
      right: padding.right,
      bottom: padding.bottom,
    );

    if (scrollable) {
      return SafeArea(
        top: false, // Headers are floating, so we don't need top safe area
        bottom: useBottomSafeArea,
        child: SingleChildScrollView(
          controller: controller,
          physics: physics ?? const BouncingScrollPhysics(),
          keyboardDismissBehavior: keyboardDismissBehavior,
          child: Padding(padding: totalPadding, child: child),
        ),
      );
    } else {
      return SafeArea(
        top: false, // Headers are floating, so we don't need top safe area
        bottom: useBottomSafeArea,
        child: Padding(padding: totalPadding, child: child),
      );
    }
  }
}

/// A specialized version for scrollable lists with header awareness
class HeaderAwareListView extends StatelessWidget {
  const HeaderAwareListView({
    super.key,
    required this.children,
    this.physics,
    this.padding = EdgeInsets.zero,
    this.controller,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    this.itemSpacing = 0.0,
    this.suppressHeaderPadding = false,
    this.useBottomSafeArea = true,
  });

  /// List of widgets to display
  final List<Widget> children;

  /// Custom scroll physics (defaults to BouncingScrollPhysics)
  final ScrollPhysics? physics;

  /// Additional padding to apply to the content (in addition to header spacing)
  final EdgeInsets padding;

  /// Optional scroll controller
  final ScrollController? controller;

  /// How to dismiss the keyboard when scrolling
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  /// Spacing between list items
  final double itemSpacing;

  /// When true, disables automatic header top padding. Useful for in-tree overlays that render above headers.
  final bool suppressHeaderPadding;

  /// Whether to apply bottom SafeArea padding. For in-tree overlays, this should usually be false.
  final bool useBottomSafeArea;

  @override
  Widget build(BuildContext context) {
    // Calculate the top padding needed for headers
    final headerPadding = EdgeInsets.only(
      top: suppressHeaderPadding
          ? 0.0
          : HeaderSystem.calculateTotalHeaderHeight(context),
    );

    // Combine header padding with any additional padding
    final totalPadding = EdgeInsets.only(
      top: headerPadding.top + padding.top,
      left: padding.left,
      right: padding.right,
      bottom: padding.bottom,
    );

    return SafeArea(
      top: false, // Headers are floating, so we don't need top safe area
      bottom: useBottomSafeArea,
      child: ListView.separated(
        controller: controller,
        physics: physics ?? const BouncingScrollPhysics(),
        keyboardDismissBehavior: keyboardDismissBehavior,
        padding: totalPadding,
        itemCount: children.length,
        itemBuilder: (context, index) => children[index],
        separatorBuilder: (context, index) => SizedBox(height: itemSpacing),
      ),
    );
  }
}

/// A specialized version for grid views with header awareness
class HeaderAwareGridView extends StatelessWidget {
  const HeaderAwareGridView({
    super.key,
    required this.children,
    required this.gridDelegate,
    this.physics,
    this.padding = EdgeInsets.zero,
    this.controller,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
  });

  /// List of widgets to display in the grid
  final List<Widget> children;

  /// Grid layout configuration
  final SliverGridDelegate gridDelegate;

  /// Custom scroll physics (defaults to BouncingScrollPhysics)
  final ScrollPhysics? physics;

  /// Additional padding to apply to the content (in addition to header spacing)
  final EdgeInsets padding;

  /// Optional scroll controller
  final ScrollController? controller;

  /// How to dismiss the keyboard when scrolling
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  Widget build(BuildContext context) {
    // Calculate the top padding needed for headers
    final headerPadding = EdgeInsets.only(
      top: HeaderSystem.calculateTotalHeaderHeight(context),
    );

    // Combine header padding with any additional padding
    final totalPadding = EdgeInsets.only(
      top: headerPadding.top + padding.top,
      left: padding.left,
      right: padding.right,
      bottom: padding.bottom,
    );

    return SafeArea(
      top: false, // Headers are floating, so we don't need top safe area
      child: GridView(
        controller: controller,
        physics: physics ?? const BouncingScrollPhysics(),
        keyboardDismissBehavior: keyboardDismissBehavior,
        padding: totalPadding,
        gridDelegate: gridDelegate,
        children: children,
      ),
    );
  }
}
