import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

final _log = Logger("Foreground task");

/// Tracks whether the live FGS was started with mic/media types so we can
/// restart after [Permission.microphone] is granted mid-session.
bool? _lastStartedWithMicTypes;

final StreamController<void> _serviceStopped =
    StreamController<void>.broadcast();

/// Emits after [stopForegroundService] has stopped the service.
///
/// The service runs its own Flutter engine, and every plugin detaches from
/// that engine when it is destroyed. A plugin that cancels shared native
/// state on detach (activity recognition removes its one PendingIntent) also
/// cancels it for the main engine, so its listener re-registers here.
Stream<void> get foregroundServiceStopped => _serviceStopped.stream;

// Connection status for notification updates
enum ConnectionStatus { disconnected, connecting, connected, reconnecting }

void initializeForegroundService() {
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      // Use a fresh channelId so Android recreates the channel with our settings
      channelId: 'noa_foreground_halo_connected',
      channelName: 'Halo Connection Service',
      channelDescription: 'Maintains connection to your Halo device',
      // LOW importance = silently sits in the notification tray.
      // HIGH/MAX would cause a heads-up banner on every updateService() call.
      channelImportance: NotificationChannelImportance.LOW,
      priority: NotificationPriority.MIN,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: false,
      playSound: false,
    ),
    foregroundTaskOptions: ForegroundTaskOptions(
      // No periodic task event: nothing in the main isolate reads it, and a
      // repeat event wakes the task isolate on a timer for as long as the
      // service runs.
      eventAction: ForegroundTaskEventAction.nothing(),
      autoRunOnBoot: false,
      allowWakeLock: true,
      allowWifiLock: false,
      // Avoid the 5s RestartReceiver loop when typed-FGS validation fails
      // (e.g. connectedDevice started before BLE link is live).
      allowAutoRestart: false,
    ),
  );
}

Future<void> startForegroundService({String? deviceName}) async {
  if (!Platform.isAndroid) {
    return;
  }

  const int maxRetries = 3;
  const Duration retryDelay = Duration(milliseconds: 500);

  for (int attempt = 0; attempt < maxRetries; attempt++) {
    try {
      _log.info(
        "Starting foreground service process for device: ${deviceName ?? 'Halo'} (attempt ${attempt + 1}/$maxRetries)",
      );

      if (!await _canStartConnectedDeviceForegroundService(deviceName)) {
        return;
      }

      // Check notification permission first (required for Android 13+)
      final notificationPermission =
          await FlutterForegroundTask.checkNotificationPermission();
      _log.info("Current notification permission: $notificationPermission");

      // Never request notification permission here — Android allows only one
      // permission dialog at a time. Racing LocationGate / PermissionService
      // cancels those dialogs and can hang the location "Allow" loader.
      // Start FGS only when notification is already granted; callers retry later.
      if (notificationPermission != NotificationPermission.granted) {
        _log.info(
          "Notification permission not granted — deferring FGS start "
          "(will retry after PermissionService / resume)",
        );
        return;
      }

      final micGranted = (await Permission.microphone.status).isGranted;
      if (await FlutterForegroundTask.isRunningService) {
        if (_lastStartedWithMicTypes == false && micGranted) {
          if (WidgetsBinding.instance.lifecycleState !=
              AppLifecycleState.resumed) {
            _log.info(
              'Deferring FGS type upgrade until resumed (lifecycle=${WidgetsBinding.instance.lifecycleState})',
            );
            return;
          }
          _log.info(
            "Mic granted — restarting FGS with microphone/mediaPlayback types",
          );
          await stopForegroundService();
        } else {
          // Update the existing service with new connection info
          updateConnectionStatus(
            ConnectionStatus.connected,
            deviceName: deviceName,
          );
          _log.info("Foreground service was already running, updated status");
          return; // Success - service is running
        }
      }

      {
        // Add a small delay to ensure notification channel is created
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 100));
        }

        // In v9.x, specify service types for Android 14+ compatibility
        _log.info(
          "Starting foreground service with device: ${deviceName ?? 'Halo'}",
        );
        final result = await FlutterForegroundTask.startService(
          serviceId: 256, // Required unique ID for the service
          notificationTitle: deviceName != null
              ? 'Connected to $deviceName'
              : 'Halo Service Active',
          notificationText: 'Maintaining connection to your Halo device',
          // Halo session parity: mic + mediaPlayback declared up front (while
          // foregrounded) so wake-word sessions started from the lock screen
          // never need a background FGS type escalation, which Android 14+
          // forbids for the microphone type. Mic type requires RECORD_AUDIO,
          // so it is only included once that permission is granted.
          serviceTypes: await _sessionServiceTypes(),
          // Use the same drawable icon as FCM notifications
          notificationIcon: const NotificationIcon(
            metaDataName:
                'com.google.firebase.messaging.default_notification_icon',
          ),
          // Deep link to the app when tapping the notification
          notificationInitialRoute: '/',
          callback: _startForegroundCallback,
        );

        // Check if service started successfully
        switch (result) {
          case ServiceRequestSuccess():
            _log.info(
              "Foreground service started successfully on attempt ${attempt + 1}",
            );

            // Verify the service is actually running after a brief delay
            await Future.delayed(const Duration(milliseconds: 100));
            final isRunning = await FlutterForegroundTask.isRunningService;
            if (isRunning) {
              _lastStartedWithMicTypes = micGranted;
              _log.info("Foreground service startup verified");
              return; // Success
            } else {
              _log.warning(
                "Foreground service reported success but is not running",
              );
              throw Exception("Service started but not running");
            }

          case ServiceRequestFailure(:final error):
            _log.warning(
              "Failed to start foreground service on attempt ${attempt + 1}: $error",
            );
            if (attempt < maxRetries - 1) {
              _log.info(
                "Retrying foreground service startup in ${retryDelay.inMilliseconds}ms",
              );
              await Future.delayed(retryDelay);
              continue; // Retry
            } else {
              throw Exception(
                "Service startup failed after $maxRetries attempts: $error",
              );
            }
        }
      }
    } catch (error) {
      _log.warning(
        "Exception during foreground service startup attempt ${attempt + 1}: $error",
      );
      if (attempt < maxRetries - 1) {
        _log.info(
          "Retrying foreground service startup in ${retryDelay.inMilliseconds}ms",
        );
        await Future.delayed(retryDelay);
        continue; // Retry
      } else {
        _log.severe(
          "Failed to start foreground service after $maxRetries attempts: $error",
        );
        // Don't throw - foreground service is not critical for Bluetooth operation
        return;
      }
    }
  }
}

/// Android 14+ typed [connectedDevice] FGS requires BLUETOOTH_CONNECT and an
/// active Halo link — starting early causes validateForegroundServiceType.
Future<bool> _canStartConnectedDeviceForegroundService(
  String? deviceName,
) async {
  final trimmed = deviceName?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    _log.info("No connected Halo device — deferring connectedDevice FGS");
    return false;
  }

  final btStatus = await Permission.bluetoothConnect.status;
  if (!btStatus.isGranted) {
    _log.info("BLUETOOTH_CONNECT not granted — deferring FGS start");
    return false;
  }

  return true;
}

/// FGS types for a Halo connection. connectedDevice always; microphone +
/// mediaPlayback only when RECORD_AUDIO is granted (typed-FGS requirement).
Future<List<ForegroundServiceTypes>> _sessionServiceTypes() async {
  final micGranted = (await Permission.microphone.status).isGranted;
  if (!micGranted) {
    _log.info("Mic permission not granted — FGS type connectedDevice only");
    return [ForegroundServiceTypes.connectedDevice];
  }
  return [
    ForegroundServiceTypes.connectedDevice,
    ForegroundServiceTypes.microphone,
    ForegroundServiceTypes.mediaPlayback,
  ];
}

/// Mirrors live session status (listening / speaking / idle) into the FGS
/// notification — the Android counterpart of the iOS Live Activity.
void updateSessionNotification({required String status, String? deviceName}) {
  try {
    FlutterForegroundTask.updateService(
      notificationTitle: deviceName != null && deviceName.isNotEmpty
          ? 'Connected to $deviceName'
          : 'Halo Connected',
      notificationText: status,
    );
  } catch (error) {
    _log.warning("Failed to update session notification: $error");
  }
}

void updateConnectionStatus(ConnectionStatus status, {String? deviceName}) {
  try {
    String title;
    String text;

    switch (status) {
      case ConnectionStatus.connected:
        title = deviceName != null
            ? 'Connected to $deviceName'
            : 'Halo Connected';
        text = 'Tap to open Noa';
        break;
      case ConnectionStatus.connecting:
        title = 'Connecting to Halo...';
        text = 'Please wait';
        break;
      case ConnectionStatus.reconnecting:
        title = 'Reconnecting to Halo...';
        text = 'Connection lost, attempting to reconnect';
        break;
      case ConnectionStatus.disconnected:
        title = 'Halo Disconnected';
        text = 'Tap to connect';
        break;
    }

    FlutterForegroundTask.updateService(
      notificationTitle: title,
      notificationText: text,
    );
  } catch (error) {
    _log.warning("Failed to update foreground service status: $error");
    // Don't throw - foreground service updates are not critical
  }
}

@pragma('vm:entry-point')
void _startForegroundCallback() {
  FlutterForegroundTask.setTaskHandler(_ForegroundFirstTaskHandler());
}

class _ForegroundFirstTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Note: timestamp is now in UTC as of v7.0.0 (was local time in v6.x)
    _log.info(
      "Starting foreground task at ${timestamp.toUtc()} (starter: ${starter.name})",
    );

    // Listen for data from main isolate
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterForegroundTask.receivePort?.listen((data) {
      _log.info("Received from main isolate: $data");
    });

    // Send initial status to main isolate
    FlutterForegroundTask.sendDataToMain({'action': 'service_started'});
  }

  /// Not called: the service is set up with
  /// [ForegroundTaskEventAction.nothing].
  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    // Note: timestamp is now in UTC as of v7.0.0
    _log.info(
      "Destroying foreground task at ${timestamp.toUtc()} (timeout: $isTimeout)",
    );
    FlutterForegroundTask.sendDataToMain({'action': 'service_stopped'});
    // Let the system stop the service; avoid redundant stop calls here
  }

  // Note: onButtonPressed removed in v7.0.0
  // Notification buttons must now be handled differently
  // Consider using notification actions through Android's notification API directly
  // or implementing custom UI within the app

  @override
  void onNotificationPressed() {
    // Handle notification tap - this will bring the app to foreground
    FlutterForegroundTask.launchApp();
    FlutterForegroundTask.sendDataToMain({'action': 'notification_pressed'});
  }
}

// Helper to stop the service
Future<void> stopForegroundService() async {
  try {
    await FlutterForegroundTask.stopService();
    _lastStartedWithMicTypes = null;
    _log.info("Foreground service stopped successfully");
    _serviceStopped.add(null);
  } catch (error) {
    _log.warning("Failed to stop foreground service: $error");
    // Don't throw - service may have already been stopped
  }
}
