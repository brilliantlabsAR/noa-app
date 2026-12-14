/// User-facing copy for the app update overlay.
abstract final class AppUpdateCopy {
  AppUpdateCopy._();

  static const forceTitle = 'Update required';
  static const softTitle = 'Update available';
  static const defaultMessage =
      'A new version of NOA is available with improvements and fixes.';
  static const updateNow = 'Update';
  static const later = 'Later';
}
