import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Visual severity for app-wide transient messages (always top banner).
enum AppToastKind { info, success, error, warning }

/// Shows a top-of-screen retro banner via [LocalNotification].
void showAppToast(
  String message, {
  AppToastKind kind = AppToastKind.info,
  Duration? duration,
}) {
  switch (kind) {
    case AppToastKind.success:
      LocalNotification.showSuccess(message, duration: duration);
    case AppToastKind.error:
      LocalNotification.showError(message, duration: duration);
    case AppToastKind.warning:
      LocalNotification.showWarning(message, duration: duration);
    case AppToastKind.info:
      LocalNotification.showInfo(message, duration: duration);
  }
}

/// Back-compat wrapper; [context] is ignored — all feedback uses top banners.
void showToast(
  String message,
  BuildContext context, {
  AppToastKind kind = AppToastKind.info,
  Duration? duration,
}) {
  showAppToast(message, kind: kind, duration: duration);
}
