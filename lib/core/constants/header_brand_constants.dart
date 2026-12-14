import 'package:material_ui/material_ui.dart';

/// Top header brand logos — Home (Noa) and MiniApp (LAB).
///
/// Home hosts the map at all pinch zoom levels; MiniApp is the second swipe tab.
abstract final class HeaderBrandConstants {
  HeaderBrandConstants._();

  static const double logoWidth = 128;
  static const double logoAspectRatio = 246.0 / 98.0;
  static const double logoHeight = logoWidth / logoAspectRatio;

  static const String noaFilled = 'assets/images/noa-logo-blue.png';
  static const String noaOutlined = 'assets/images/noa-logo-blue-outlined.png';
  static const String labFilled = 'assets/images/lab-logo.png';

  /// PageView index → brand (0 home, 1 miniapp).
  static const int homePageIndex = 0;
  static const int miniAppPageIndex = 1;

  static double pageValue(PageController controller) {
    if (!controller.hasClients) {
      return controller.initialPage.toDouble();
    }
    return controller.page ?? controller.initialPage.toDouble();
  }

  /// Nearest chrome zone while dragging between Home and Lab.
  static int mapZoneForPage(double page) {
    if (page < 0.5) {
      return homePageIndex;
    }
    return miniAppPageIndex;
  }

  static double crossfadeOpacity(int brandPageIndex, double pagePosition) {
    final distance = (pagePosition - brandPageIndex).abs();
    if (distance >= 1.0) {
      return 0.0;
    }
    return 1.0 - distance;
  }

  /// Persistent home avatar — full on Home, fades into MiniApp.
  static double persistentAvatarOpacity(double pagePosition) {
    return crossfadeOpacity(homePageIndex, pagePosition);
  }

  /// Shared map opacity: full on Home, fades out into MiniApp.
  static double sharedMapOpacity(double pagePosition) {
    if (pagePosition <= homePageIndex.toDouble()) {
      return 1.0;
    }
    return (miniAppPageIndex - pagePosition).clamp(0.0, 1.0);
  }
}
