import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/widgets/toast/noa_toast.dart';

/// The app's in-app toasts: the island pill, or a stack when several arrive
/// ([NoaToasts]).
///
/// This is the **STANDARD** way to show notifications in the app.
/// DO NOT use `showOverlayNotification` or `showSimpleNotification` directly.
/// Always use the static methods provided by this class.
///
/// This replaces the previous custom overlay system with the overlay_support package
/// while maintaining the same retro/pixel aesthetic and API.
///
/// **Usage:**
/// ```dart
/// // Show a success notification
/// LocalNotification.showSuccess('Operation completed!');
///
/// // Show an error notification
/// LocalNotification.showError('Something went wrong');
///
/// // Show a warning notification
/// LocalNotification.showWarning('Please check your settings');
///
/// // Show an info notification
/// LocalNotification.showInfo('Bluetooth pairing in progress');
///
/// // With Riverpod WidgetRef extension
/// ref.showSuccessNotification('Task completed!');
/// ref.showErrorNotification('Failed to save');
/// ```
///
/// **Implementation Details:**
/// - Uses the `overlay_support` package for rendering and lifecycle management
/// - All notifications appear at the top of the screen with retro styling
/// - Notifications auto-dismiss after a duration (configurable)
/// - User can manually dismiss by tapping the close button
class LocalNotification {
  /// [iconPath] is kept for old callers; the toast picks its emoji by kind.
  static void showSuccess(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) => _show(message, NoaToastKind.success, duration ?? _success, onTap);

  /// Errors stay a little longer.
  static void showError(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) => _show(message, NoaToastKind.error, duration ?? _error, onTap);

  static void showWarning(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) => _show(message, NoaToastKind.warning, duration ?? _warning, onTap);

  /// [avatarUrl] (with its [avatarCacheKey]): a message from a person shows
  /// their avatar. [actionLabel] ("Open") says the toast can be opened; it
  /// needs [onTap].
  static void showInfo(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
    String? avatarUrl,
    String? avatarCacheKey,
    String? actionLabel,
  }) => _show(
    message,
    NoaToastKind.info,
    duration ?? _info,
    onTap,
    avatarUrl: avatarUrl,
    avatarCacheKey: avatarCacheKey,
    actionLabel: actionLabel,
  );

  /// A toast for something still running; it stays (with a spinner) until
  /// the returned handle is told `done`, `fail` or `dismiss`.
  static NoaToastProgress showProgress(String message) =>
      NoaToasts.progress(message);

  static const _success = Duration(seconds: 4);
  static const _error = Duration(seconds: 6);
  static const _warning = Duration(seconds: 5);
  static const _info = Duration(seconds: 3);

  static void _show(
    String message,
    NoaToastKind kind,
    Duration duration,
    VoidCallback? onTap, {
    String? avatarUrl,
    String? avatarCacheKey,
    String? actionLabel,
  }) {
    NoaToasts.show(
      NoaToastItem(
        message: message,
        kind: kind,
        duration: duration,
        onTap: onTap,
        avatarUrl: avatarUrl,
        avatarCacheKey: avatarCacheKey,
        actionLabel: actionLabel,
      ),
    );
  }
}

/// Riverpod-compatible helper for showing notifications with WidgetRef
extension NotificationRefExtension on WidgetRef {
  /// Show a success notification
  void showSuccessNotification(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) {
    LocalNotification.showSuccess(
      message,
      iconPath: iconPath,
      duration: duration,
      onTap: onTap,
    );
  }

  /// Show an error notification
  void showErrorNotification(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) {
    LocalNotification.showError(
      message,
      iconPath: iconPath,
      duration: duration,
      onTap: onTap,
    );
  }

  /// Show a warning notification
  void showWarningNotification(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) {
    LocalNotification.showWarning(
      message,
      iconPath: iconPath,
      duration: duration,
      onTap: onTap,
    );
  }

  /// Show an info notification
  void showInfoNotification(
    String message, {
    String? iconPath,
    Duration? duration,
    VoidCallback? onTap,
  }) {
    LocalNotification.showInfo(
      message,
      iconPath: iconPath,
      duration: duration,
      onTap: onTap,
    );
  }
}

/// Legacy widget for backwards compatibility - now does nothing
/// as notifications are handled by overlay_support globally
@Deprecated('Use LocalNotification static methods instead')
class RetroNotificationOverlay extends ConsumerWidget {
  final double topPadding;
  final double rightPadding;
  final double notificationSpacing;

  const RetroNotificationOverlay({
    super.key,
    this.topPadding = 56.0,
    this.rightPadding = 8.0,
    this.notificationSpacing = 12.0,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // No-op widget - overlay_support handles everything now
    return const SizedBox.shrink();
  }
}
