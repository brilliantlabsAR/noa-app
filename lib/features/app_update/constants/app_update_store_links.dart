import 'dart:io';

/// Hardcoded store-listing fallbacks for the update gate.
///
/// The force overlay must never dead-end: when the backend sends an empty or
/// invalid `updateUrl`, the Update button falls back to the platform store
/// page so the user always has a way forward.
abstract final class AppUpdateStoreLinks {
  AppUpdateStoreLinks._();

  static const String appStoreListing =
      'https://apps.apple.com/app/id6462873937';

  static const String playStoreListing =
      'https://play.google.com/store/apps/details?id=xyz.brilliant.noa';

  /// Store page for the current platform.
  static String get platformListing {
    if (Platform.isIOS) {
      return appStoreListing;
    }
    return playStoreListing;
  }

  /// Resolves the URL to launch: backend-provided when valid, otherwise the
  /// hardcoded platform store listing.
  static String resolveUpdateUrl(String? backendUrl) {
    final trimmed = backendUrl?.trim() ?? '';
    if (trimmed.isEmpty) {
      return platformListing;
    }
    final parsed = Uri.tryParse(trimmed);
    final isLaunchable =
        parsed != null &&
        (parsed.isScheme('https') ||
            parsed.isScheme('http') ||
            parsed.isScheme('itms-apps') ||
            parsed.isScheme('market'));
    if (!isLaunchable) {
      return platformListing;
    }
    return trimmed;
  }
}
