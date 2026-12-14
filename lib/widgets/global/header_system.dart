import 'package:material_ui/material_ui.dart';

/// Centralized header system for consistent positioning and spacing
class HeaderSystem {
  /// Standard header component heights
  // Status header removed from global layout; reserve 0 height
  static const double statusHeaderHeight = 0.0;
  static const double pageHeaderHeight = 40.0;
  static const double headerSpacing = 10.0;

  /// Extra vertical offset to drop the NOA logo slightly from the top edge (visual only)
  static const double logoTopExtra = 6.0;

  /// Calculate total header height including device safe area
  static double calculateTotalHeaderHeight(BuildContext context) {
    final statusBarHeight = MediaQuery.of(context).viewPadding.top;
    return statusBarHeight +
        statusHeaderHeight +
        pageHeaderHeight +
        headerSpacing;
  }

  /// Get standard content padding that accounts for floating headers
  static EdgeInsets getContentPadding(BuildContext context) {
    return EdgeInsets.only(top: calculateTotalHeaderHeight(context));
  }

  /// Get header container decoration for consistent theming
  static BoxDecoration getHeaderDecoration(BuildContext context) {
    return const BoxDecoration(
      // Transparent decoration for floating headers
      color: Colors.transparent,
      backgroundBlendMode: BlendMode.overlay,
    );
  }

  /// Header chrome without [Positioned] — use inside [Stack] children that
  /// already apply positioning or slide animations.
  static Widget buildHeaderContent({
    required BuildContext context,
    required List<Widget> children,
  }) {
    return Container(
      decoration: getHeaderDecoration(context),
      child: SafeArea(
        bottom: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  /// Build a positioned header container with proper safe area handling
  static Widget buildHeaderContainer({
    required BuildContext context,
    required List<Widget> children,
  }) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: buildHeaderContent(context: context, children: children),
    );
  }

  /// Constants for common header heights (for backward compatibility)
  static const double standardContentTopPadding = 120.0;

  /// Legacy method for components that haven't been migrated yet
  @Deprecated('Use calculateTotalHeaderHeight() for dynamic calculation')
  static EdgeInsets get legacyContentPadding {
    return const EdgeInsets.only(top: standardContentTopPadding);
  }
}
