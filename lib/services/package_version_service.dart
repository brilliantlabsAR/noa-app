class PackageVersionService {
  // Hardcoded brilliant_msg version hash used by the app and device scripts.
  // Keep in sync with PKG_VERSION in assets/lua/src/main.lua and pubspec brilliant_msg ref.
  static const String _hardcodedFrameMsgCommit = '373e5f73';

  /// Return the hardcoded frame_msg commit version (8-char hash).
  /// No dynamic detection from pubspec.lock or assets.
  static Future<String> getFrameMsgCommit() async {
    return _hardcodedFrameMsgCommit;
  }
}
