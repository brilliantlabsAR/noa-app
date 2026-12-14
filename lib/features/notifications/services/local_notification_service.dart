import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:logging/logging.dart';

final _log = Logger('LocalNotificationService');

class LocalNotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  /// Stable id for "Noa is ready" so reconnects replace instead of stacking.
  static const int readyNotificationId = 42001;

  static void Function(String? payload)? _onNotificationTap;

  static Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    _onNotificationTap = onNotificationTap;

    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false, // Already handled in onboarding
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _handleNotificationTap,
    );
    await _createFriendActivityChannel();
  }

  /// Friend activity pushes name this channel; until it exists Android falls
  /// back to the default one. Default importance: no heads-up interruption.
  static Future<void> _createFriendActivityChannel() async {
    const channel = AndroidNotificationChannel(
      'friend_activity',
      'Friend activity',
      description: 'Friends levelling up, PvP results',
      importance: Importance.defaultImportance,
    );
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);
    } catch (_) {
      // Channel creation failing leaves the default channel in use.
    }
  }

  static void _handleNotificationTap(NotificationResponse response) {
    _onNotificationTap?.call(response.payload);
  }

  static Future<void> cancelNotification(int id) async {
    await _plugin.cancel(id: id);
  }

  static Future<void> showNotification({
    required String title,
    required String body,
    String?
    payload, // Optional action data (JSON string, route, notification ID, etc.)
    int? id,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'noa_notifications',
      'Noa Notifications',
      channelDescription: 'Notifications from Noa',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@drawable/ic_notification',
    );
    const iosDetails = DarwinNotificationDetails();

    // iOS can refuse (UNErrorDomain 2003 "not authorized", NSCocoa 4097
    // helper unavailable). A missed banner must not surface as a crash.
    try {
      await _plugin.show(
        id: id ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        ),
        payload: payload,
      );
    } catch (e, st) {
      _log.warning('Local notification not shown', e, st);
    }
  }
}
