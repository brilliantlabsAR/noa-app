import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/navigation/providers/bottom_nav_bounds_provider.dart';
import 'package:noa/widgets/global/header_system.dart';

class PageBoundsData {
  final Rect? headerRect;
  final BottomNavBounds? navBounds;

  const PageBoundsData({this.headerRect, this.navBounds});

  double? get navVisibleTop {
    final b = navBounds;
    if (b == null) {
      return null;
    }
    final t1 = b.leftCircle?.top ?? b.left?.top;
    final t2 = b.rightCircle?.top ?? b.right?.top;
    if (t1 != null && t2 != null) {
      return t1 < t2 ? t1 : t2;
    }
    return b.row.top;
  }
}

class PageBoundsNotifier extends Notifier<PageBoundsData> {
  @override
  PageBoundsData build() => const PageBoundsData();

  void setHeaderRect(Rect rect) {
    // Guard: Rect implements value equality — skip notification when unchanged.
    if (state.headerRect == rect) {
      return;
    }
    state = PageBoundsData(headerRect: rect, navBounds: state.navBounds);
  }

  /// Restores header layout metrics when the NOA header returns after Growth HUD dismiss.
  ///
  /// Used when live measurement is skipped or stale while the header was slid off-screen.
  void restoreDefaultHeaderRect(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final height = HeaderSystem.calculateTotalHeaderHeight(context);
    setHeaderRect(Rect.fromLTWH(0, 0, width, height));
  }

  void setNavBounds(BottomNavBounds? bounds) {
    // Guard: during encounters setNavBounds(null) fires every build; skip when
    // already null (or same reference) to avoid cascading 11-widget rebuilds.
    if (bounds == null && state.navBounds == null) {
      return;
    }
    state = PageBoundsData(headerRect: state.headerRect, navBounds: bounds);
  }

  void clear() {
    if (state.headerRect == null && state.navBounds == null) {
      return;
    }
    state = const PageBoundsData();
  }
}

final pageBoundsProvider = NotifierProvider<PageBoundsNotifier, PageBoundsData>(
  PageBoundsNotifier.new,
);
