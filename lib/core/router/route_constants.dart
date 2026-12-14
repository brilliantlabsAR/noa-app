/// Route constants used throughout the application
class RouteConstants {
  RouteConstants._();

  static const String splash = '/splash';
  static const String login = '/login';

  /// Ask / Make / Play welcome, once per install before consent and login.
  static const String welcome = '/welcome';

  /// Pre-login Cloud AI consent (App Review 5.1.1 / 5.1.2).
  static const String cloudAiConsent = '/cloud-ai-consent';

  static const String avatar = '/avatar';
  static const String tools = '/tools';
  static const String world = '/world';
  static const String home = '/home';

  static const String programEditor = '/tools/programs/:programId';

  /// Path prefix shared by every program editor route.
  static const String programEditorPrefix = '/tools/programs/';

  /// In-app Store listing deeplink (opens Tools → Store detail sheet).
  static const String storeProgram = '/tools/store/:programId';

  /// Public HTTPS path shape (`https://host/store/:programId`).
  static const String storeProgramPublic = '/store/:programId';

  static const String chat = '/chat';

  /// App Store paywall (iOS): Noa Plus / Noa Pro.
  static const String plans = '/plans';

  static String getTabRoute(int index) {
    switch (index) {
      case 0:
        return avatar;
      case 1:
        return tools;
      default:
        return avatar;
    }
  }

  static int getTabIndex(String route) {
    if (route.startsWith(tools)) {
      return 1;
    }
    // Home, avatar, legacy world, and /home all land on Home tab.
    if (route.startsWith(avatar) ||
        route.startsWith(home) ||
        route.startsWith(world)) {
      return 0;
    }
    return 0;
  }

  static String getProgramEditorRoute(String programId) {
    return '$programEditorPrefix$programId';
  }

  static String getStoreProgramRoute(String programId) {
    return '/tools/store/$programId';
  }
}
