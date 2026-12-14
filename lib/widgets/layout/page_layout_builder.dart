import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/navigation/providers/bottom_nav_bounds_provider.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/widgets/global/header_system.dart';

// Centralized visual fudges so we can tune spacing quickly
const double _kTopFudgePx = -28.0; // move content much closer to NOA logo
const double _kBottomFudgePx = 12.0; // 8 -> 12px gap above bottom circles

class PageLayout {
  final double headerHeight; // measured header bottom + desired gap
  final Rect? navRect; // full row rect (fallback)
  final double? navVisibleTop; // measured visible circle top
  final double safeBottom; // OS safe-area (home indicator, etc.)
  const PageLayout({
    required this.headerHeight,
    required this.navRect,
    required this.navVisibleTop,
    required this.safeBottom,
  });

  double overlayTop() => headerHeight;
  double overlayBottom(
    double overlayHeight, {
    double visualGap = _kBottomFudgePx,
  }) {
    if (navVisibleTop != null) {
      final bandFromBottom = overlayHeight - navVisibleTop!;
      return (bandFromBottom > 0 ? bandFromBottom : 0) + visualGap;
    }
    if (navRect == null) {
      // No bottom nav mounted → don't reserve a fake "nav band". Just respect
      // the OS safe-area so content can sit as low as it can.
      return safeBottom;
    }
    final bandFromBottom = overlayHeight - navRect!.top;
    return (bandFromBottom > 0 ? bandFromBottom : 0) + visualGap;
  }
}

typedef PageLayoutWidgetBuilder = Widget Function(
  BuildContext context,
  PageLayout layout,
  double overlayHeight,
);

/// Shell-level builder that provides consistent header/nav bounds.
class PageLayoutBuilder extends ConsumerWidget {
  final PageLayoutWidgetBuilder builder;
  const PageLayoutBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bounds = ref.watch(pageBoundsProvider);
    final header =
        (bounds.headerRect?.bottom ??
            HeaderSystem.calculateTotalHeaderHeight(context)) +
        _kTopFudgePx;
    final navTop = bounds.navVisibleTop;
    final navRow = ref.watch(bottomNavRectProvider)?.row;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = PageLayout(
          headerHeight: header,
          navRect: navRow,
          navVisibleTop: navTop,
          safeBottom: safeBottom,
        );
        return builder(context, layout, constraints.maxHeight);
      },
    );
  }
}
