import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:noa/core/api/repositories/devices_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/notifications/services/fcm_debug_logger.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/notifications/services/local_notification_service.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/features/programs/notifications/pending_program_fcm_cache.dart';
import 'package:noa/features/programs/notifications/program_request_fcm_handler.dart';
import 'package:noa/features/programs/notifications/program_review_fcm_cache.dart';
import 'package:noa/features/programs/notifications/program_review_fcm_handler.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/messaging/game_app_message.dart';
import 'package:noa/services/permission_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'fcm_service.g.dart';

bool _foregroundFcmListenerAttached = false;

/// Registers `FirebaseMessaging.onMessage` as soon as [container] exists.
///
/// Call from [main] after [ProviderContainer] is created — before [runApp] —
/// so foreground pushes are logged and handled even if [FcmService.initialize]
/// has not run yet.
void attachFcmForegroundMessageListener(ProviderContainer container) {
  if (_foregroundFcmListenerAttached) {
    return;
  }
  _foregroundFcmListenerAttached = true;

  FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
    logFcmReceived(message, source: 'foreground');
    try {
      // main() attaches this before storage opens; a queued push can land in
      // that window and hit MMKV-backed providers (map presence).
      await AppStorage.init();
      await container
          .read(fcmServiceProvider.notifier)
          .handleForegroundMessage(message);
    } catch (e, st) {
      FcmDebugLogger.logError('Foreground handler failed', e, st);
    }
  });

  FcmDebugLogger.logEvent('LISTENER', 'foreground onMessage attached');
  _attachMainIsolateRelay(container);
}

/// Port the running app listens on for silent pushes that land in
/// [firebaseMessagingBackgroundHandler] instead of `onMessage` (Android runs
/// that handler in its own isolate while the app is backgrounded or the phone
/// is locked, where Halo and the providers are out of reach).
const String _mainIsolateRelayPortName = 'noa_fcm_main_isolate_relay';

void _attachMainIsolateRelay(ProviderContainer container) {
  final port = ReceivePort();
  IsolateNameServer.removePortNameMapping(_mainIsolateRelayPortName);
  IsolateNameServer.registerPortWithName(
    port.sendPort,
    _mainIsolateRelayPortName,
  );
  port.listen((Object? data) async {
    if (data is! Map) {
      return;
    }
    try {
      await AppStorage.init();
      await container
          .read(fcmServiceProvider.notifier)
          .handleForegroundMessage(
            RemoteMessage(data: Map<String, dynamic>.from(data)),
          );
    } catch (e, st) {
      FcmDebugLogger.logError('Relayed background push failed', e, st);
    }
  });
}

/// Silent pushes the running app must act on itself: the wear "+XP" award
/// (sent as a push when no socket took it, e.g. a locked phone).
bool _relaysToMainIsolate(Map<String, dynamic> data) =>
    data['type']?.toString() == GrowthFcmTypes.growthPointsAwarded;

// ─────────────────────────────────────────────────────────────────────────────
// Top-level background message handler (required by Firebase – must be
// top-level, NOT a method).  Runs in an isolate when the app is killed or
// backgrounded with no Flutter engine running.
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Note: Firebase.initializeApp() is NOT needed here – the plugin handles it
  // automatically in the background isolate.
  logFcmReceived(message, source: 'background_isolate');
  final data = Map<String, dynamic>.from(message.data);
  // Hand it to the running app so the coin plays. A killed app has no port:
  // nothing to show then (the next award or a resume catches up).
  if (data.isNotEmpty && _relaysToMainIsolate(data)) {
    final relay = IsolateNameServer.lookupPortByName(_mainIsolateRelayPortName);
    relay?.send(data);
    debugPrint(
      '[FCM] ${data['type']} ${relay == null ? 'dropped — app not running' : 'relayed to the app'}',
    );
    return;
  }
  if (data.isNotEmpty && isMiniappJobFcm(data)) {
    try {
      await PendingProgramFcmCache.persistFromFcmData(data);
    } catch (e) {
      debugPrint('[FCM] miniapp background cache failed: $e');
    }
  }
  if (data.isNotEmpty && isMiniappReviewFcm(data)) {
    try {
      await ProgramReviewFcmCache.persistFromFcmData(data);
    } catch (e) {
      debugPrint('[FCM] review background cache failed: $e');
    }
  }
  if (data.isNotEmpty && isSilentFcmData(data)) {
    return;
  }

  final title = message.notification?.title ?? 'Noa';
  final body = message.notification?.body ?? '';
  final type = data.isNotEmpty
      ? (data['type']?.toString() ??
            (data['data'] is Map ? data['data']['type']?.toString() : null))
      : null;
  if (shouldSuppressForegroundAlertBanner(type)) {
    return;
  }

  // Notification+data: OS already surfaces the tray banner when killed/backgrounded.
  // Only data-only messages need a local show here.
  if (message.notification != null) {
    return;
  }

  if (body.isNotEmpty) {
    await LocalNotificationService.showNotification(
      title: title,
      body: body,
      payload: data.isNotEmpty ? jsonEncode(data) : null,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FcmService – singleton Riverpod notifier (keepAlive: true).
//
// Responsibilities:
//   • FCM registration by Firebase Installation ID (`register()`), sent to
//     Django as `fid` (`POST /api/devices/fcm/register/`).
//   • `onRegistered` listener → re-register on every FID it reports.
//   • Foreground message listener → show local notification banner.
//   • Background tap listener (onMessageOpenedApp) → route notification.
//   • Cold-start tap handler (getInitialMessage) → route notification.
//   • releaseTokenForLogout() on logout — `POST /api/auth/logout/` drops the
//     token for the old account; the next login registers it again.
//
// Routing pipeline:
//   FCM RemoteMessage → _buildSyntheticNotification →
//   InboxNotification → NotificationHandlerRegistry.dispatch()
//   (same registry used by in-app notification taps)
//
// Backend FCM data payload schema — ask backend to include:
//   {
//     "in_app_notification_id": "<server id>",  // markAsRead / dismiss
//     "type":            "action",
//     "category":        "game",             // or challenge|challenge_accepted|
//                                            //    challenge_turn|challenge_result|
//                                            //    challenge_declined|social
//     // PvE:  profile_slug, image_url, profile_name, total_rounds, …
//     // PvP:  challenge_id, opponent_id, round, winner, …
//     // Social: requestId, senderId
//   }
// ─────────────────────────────────────────────────────────────────────────────
@Riverpod(keepAlive: true)
class FcmService extends _$FcmService {
  /// Cached pending FID – arrives before the user logs in.
  String? _pendingToken;

  String? _registeredToken;

  /// In-flight registration for [token] (dedupes parallel login + permission paths).
  final Map<String, Future<void>> _registerFutures = {};

  /// In-flight token fetch (APNs + FCM can race if called concurrently).
  Future<void>? _fetchTokenFuture;

  @override
  void build() {
    // keepAlive: true → build() runs exactly ONCE on first provider access.
    // Firebase.initializeApp() already completed in main() before runApp(),
    // so it is safe to kick off initialization here immediately.
    Future.microtask(initialize);
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Public API
  // ───────────────────────────────────────────────────────────────────────────

  /// Call this once from main() after Firebase.initializeApp().
  /// Safe to call multiple times; idempotent.
  ///
  /// Does **not** prompt for notification authorization — that runs only after
  /// tutorial / sequential [PermissionService] flows so new users aren't hit
  /// before the Noa bubble explains why.
  Future<void> initialize() async {
    // No OS banner while Noa is in front: the foreground handler turns the
    // push into an in-app toast instead. Background and
    // killed pushes still show as system notifications. `onMessage` keeps
    // firing with alert off, so routing is unchanged.
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: false,
          badge: true,
          sound: false,
        );
    // Listen first: an FID only arrives on `onRegistered`, which `register()`
    // (and the SDK's own start-up registration) fires.
    _listenTokenRefresh();
    await _fetchAndSaveToken();
    if (!_foregroundFcmListenerAttached) {
      attachFcmForegroundMessageListener(ref.container);
    }
    _listenBackgroundTap();
    await _handleColdStartMessage();
    await flushPendingProgramFcmCache(ref);
    await flushProgramReviewFcmCache(ref);
    FcmDebugLogger.logEvent('INIT', 'FcmService initialised');
  }

  /// Processes a foreground FCM [message] via the centralized [AppMessageRouter].
  Future<void> handleForegroundMessage(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    final silent = data.isNotEmpty && isSilentFcmData(data);
    final appMessage = data.isEmpty
        ? null
        : AppMessageParser.parseFromRemoteMessage(message);
    // Game features off: no toast either; the router drops the message.
    if (appMessage != null &&
        !ref.read(appStateManagerProvider).gameMode &&
        isGameAppMessage(appMessage)) {
      return;
    }

    final notification = message.notification;
    if (notification != null && !silent) {
      final payload = data.isNotEmpty ? jsonEncode(data) : null;
      await ForegroundUserAlertBanner.maybeShowFromFcm(
        title: notification.title ?? 'Noa',
        body: notification.body ?? '',
        data: data,
        payload: payload,
        overlay: OverlayAlertContext.read(ref.read),
        onTap: payload == null
            ? null
            : () => routeLocalNotificationTap(payload),
      );
    }

    if (appMessage == null) {
      return;
    }
    await ref.read(appMessageRouterProvider).route(appMessage);
  }

  Future<void> syncPendingToken() async {
    if (_pendingToken != null) {
      await _registerTokenWithBackend(_pendingToken!);
    }
  }

  /// Sole owner of the notification OS authorization prompt, then refreshes token.
  ///
  /// Runs only after the in-app consent sheet is completed and notifications
  /// remain opted in — never from the sheet Continue action itself.
  Future<void> synchronizeOsNotificationAuthAndToken() async {
    if (!_notificationsConsentAllowsOsPrompt()) {
      FcmDebugLogger.logEvent(
        'NOTIF_CONSENT',
        'Skipping OS notification prompt (sheet incomplete or opted out)',
      );
      return;
    }
    final osGranted = await _notificationOsPermissionGranted();
    if (!osGranted) {
      await _requestPermissions();
    }
    if (_registeredToken != null && _registeredToken!.isNotEmpty) {
      return;
    }
    if (_pendingToken != null && _pendingToken!.isNotEmpty) {
      await _registerTokenWithBackend(_pendingToken!);
      return;
    }
    await _fetchAndSaveToken();
  }

  static bool _notificationsConsentAllowsOsPrompt() {
    final storage = AppStorage.instance;
    final sheetCompleted = storage.getBoolOrDefault(
      StorageKeys.permissionConsentSheetCompleted,
      fallback: false,
    );
    if (!sheetCompleted) {
      return false;
    }
    return storage.getBoolOrDefault(
      StorageKeys.permissionConsentNotificationsOptIn,
      fallback: true,
    );
  }

  /// Logout / account delete: returns this phone's token for the server
  /// logout call and forgets that it is registered, so the next login
  /// registers it for the new account even if the server call fails.
  ///
  /// Before this, a failed unregister left [_registeredToken] set and the next
  /// login skipped registration — the token stayed on the old account.
  String? releaseTokenForLogout() {
    final token = _registeredToken ?? _pendingToken;
    _registeredToken = null;
    _pendingToken = token;
    return token;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Private helpers
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> _requestPermissions() async {
    await PermissionService.runExclusiveOsPrompt(() async {
      if (Platform.isIOS) {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        return;
      }
      if (Platform.isAndroid) {
        // On Android 13+ runtime permission is requested via permission_handler
        // or handled automatically by firebase_messaging >= 14.
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: false,
          sound: true,
        );
      }
    });
  }

  Future<bool> _notificationOsPermissionGranted() async {
    try {
      if (Platform.isAndroid) {
        return (await Permission.notification.status).isGranted;
      }
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      FcmDebugLogger.logWarning(
        'Failed to read notification OS permission state: $e',
      );
      return false;
    }
  }

  Future<void> _fetchAndSaveToken() {
    final inFlight = _fetchTokenFuture;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _fetchAndSaveTokenImpl();
    _fetchTokenFuture = future;
    return future.whenComplete(() {
      if (identical(_fetchTokenFuture, future)) {
        _fetchTokenFuture = null;
      }
    });
  }

  Future<void> _fetchAndSaveTokenImpl() async {
    try {
      // On iOS, the APNs token must be available before FCM can register.
      // Without it the SDK registers on its own later and `onRegistered`
      // still reports the FID.
      if (Platform.isIOS) {
        final apns = await FirebaseMessaging.instance.getAPNSToken();
        if (apns == null) {
          FcmDebugLogger.logWarning(
            'APNs token not yet available — deferring FCM registration',
          );
          return;
        }
      }
      // The FID comes on `onRegistered` (see _listenTokenRefresh), every time
      // this finishes, even when it is already registered. The token APIs
      // fail: FirebaseMessagingInstallationIdEnabled /
      // firebase_messaging_installation_id_enabled are on.
      await FirebaseMessaging.instance.register();
    } catch (e) {
      FcmDebugLogger.logWarning('Failed to register with FCM: $e');
    }
  }

  void _listenTokenRefresh() {
    FirebaseMessaging.instance.onRegistered.listen(
      (id) async {
        await _registerTokenWithBackend(id);
      },
      onError: (Object e) {
        FcmDebugLogger.logWarning('FCM registration failed: $e');
      },
    );
  }

  void _listenBackgroundTap() {
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      logFcmReceived(message, source: 'tap_background');
      unawaited(_routeNotification(message));
    });
  }

  Future<void> _handleColdStartMessage() async {
    final message = await FirebaseMessaging.instance.getInitialMessage();
    if (message == null) {
      return;
    }
    logFcmReceived(message, source: 'tap_cold_start');
    // Wait for session restore + router leave splash — fixed delays race auth.
    await _waitForAppReady();
    await _routeNotification(message);
  }

  /// Called by the local-notification tap handler and the in-app toast tap
  /// (foreground user alerts). [payload] is the JSON-encoded FCM data map.
  void routeLocalNotificationTap(String payload) {
    unawaited(_routeLocalNotificationTapAsync(payload));
  }

  Future<void> _routeLocalNotificationTapAsync(String payload) async {
    try {
      await _waitForAppReady();
      final data = (jsonDecode(payload) as Map).cast<String, dynamic>();
      final appMessage = AppMessageParser.parseFromTapPayload(data);
      if (appMessage == null) {
        return;
      }
      FcmDebugLogger.logEvent(
        'TAP',
        'local notification → type=${appMessage.type}',
      );
      await ref.read(appMessageRouterProvider).route(appMessage);
    } catch (e) {
      FcmDebugLogger.logWarning('routeLocalNotificationTap failed: $e');
    }
  }

  Future<void> _routeNotification(RemoteMessage message) async {
    await _waitForAppReady();
    final appMessage = AppMessageParser.parseFromRemoteMessage(
      message,
      channel: AppMessageChannel.fcmTap,
    );
    if (appMessage == null) {
      return;
    }
    FcmDebugLogger.logEvent('ROUTE', 'type=${appMessage.type} tap');
    await ref.read(appMessageRouterProvider).route(appMessage);
  }

  /// Blocks until [AppServiceStatus.ready] (or error) so kill-state taps resume
  /// the same handler path as foreground/background taps.
  Future<void> _waitForAppReady({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final status = ref.read(appStateManagerProvider).serviceStatus;
    if (status == AppServiceStatus.ready || status == AppServiceStatus.error) {
      return;
    }

    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!ref.mounted) {
        return;
      }
      final next = ref.read(appStateManagerProvider).serviceStatus;
      if (next == AppServiceStatus.ready || next == AppServiceStatus.error) {
        return;
      }
    }
    FcmDebugLogger.logWarning(
      'App ready wait timed out after ${timeout.inSeconds}s — routing tap anyway',
    );
  }

  Future<void> _registerTokenWithBackend(String token) {
    if (_registeredToken == token) {
      return Future<void>.value();
    }

    final inFlight = _registerFutures[token];
    if (inFlight != null) {
      return inFlight;
    }

    final future = _registerTokenWithBackendImpl(token);
    _registerFutures[token] = future;
    return future.whenComplete(() {
      _registerFutures.remove(token);
    });
  }

  Future<void> _registerTokenWithBackendImpl(String token) async {
    bool hasAuth;
    try {
      hasAuth = await ref.read(secureTokenStorageProvider).hasSession();
    } catch (e) {
      if (!SecureTokenStorage.isKeychainUnavailable(e)) {
        rethrow;
      }
      // Locked Keychain: keep the token pending like a signed-out start.
      hasAuth = false;
    }
    if (!hasAuth) {
      _pendingToken = token;
      return;
    }

    if (_registeredToken == token) {
      return;
    }

    try {
      await ref
          .read(devicesRepositoryProvider)
          .registerFcmInstallationId(fid: token);
      _registeredToken = token;
      _pendingToken = null;
    } catch (e) {
      FcmDebugLogger.logWarning(
        'Failed to register FCM token with backend: $e',
      );
      _pendingToken = token;
    }
  }
}
