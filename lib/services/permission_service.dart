import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/onboarding/services/permission_checker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

/// Centralized permission service — OS-level dialogs only, no custom UI.
///
/// Three entry points:
///   • [requestAllMissing] — requests every missing permission sequentially
///     (use `force: true` for the post-login sweep; each permission is one OS dialog).
///   • [requestEssentials] — BT + Location only (notification is owned by FCM).
///     Used during the tutorial permission step for new users.
///   • [requestGlassesPermissions] — Microphone only.
///     Used just before connecting to glasses.
///
/// Each method checks current status first and only prompts for permissions
/// that are not yet granted. Permanently denied permissions open Settings,
/// except:
///   • [Permission.locationWhenInUse] — [LocationGate] owns the hard block /
///     Settings path; this service never auto-opens Settings for it.
///
/// Notification OS auth is owned by [FcmService.synchronizeOsNotificationAuthAndToken]
/// so we do not double-prompt with [Permission.notification].
///
/// All OS permission requests are serialized on a static chain so concurrent
/// callers (e.g. tutorial + post-login sweep) do not trigger
/// `ERROR_ALREADY_REQUESTING_PERMISSIONS` from permission_handler.
class PermissionService {
  static final _log = Logger('PermissionService');

  /// Ensures only one permission flow runs at a time across the whole app.
  static Future<void> _pluginRequestChain = Future.value();

  /// Android permissions the user denied in a dialog during this app session.
  /// In memory only — see [_handleAndroidRequestResult].
  static final Set<Permission> _androidDeniedThisSession = {};

  /// In-memory guard — prevents duplicate triggers within the same session.
  static bool _sessionPrompted = false;

  final PermissionChecker _checker = PermissionChecker();

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Request all missing permissions sequentially (OS dialogs).
  ///
  /// By default respects a one-shot guard (won't nag on every relaunch).
  /// Pass [force] = true to bypass the guard (e.g. from tutorial step).
  ///
  /// [delayBetween] controls the pause between successive OS dialogs so
  /// the user doesn't feel overwhelmed.
  Future<void> requestAllMissing({
    bool force = false,
    Duration delayBetween = const Duration(seconds: 1),
    void Function()? onLocationGranted,
  }) {
    return _serialized(() async {
      if (!force && _sessionPrompted) {
        _log.fine('Already prompted this session — skipping');
        return;
      }

      if (!force) {
        final storage = AppStorage.instance;
        if (storage.getBoolOrDefault(
          StorageKeys.permissionServiceAutoPrompted,
          fallback: false,
        )) {
          _log.fine('Already prompted this install — skipping');
          _sessionPrompted = true;
          return;
        }
      }

      _log.info('Requesting all missing permissions (force=$force)');

      final permissions = _consentFiltered(_allPermissions());
      await _requestSequentially(
        permissions,
        delayBetween: delayBetween,
        onLocationGranted: onLocationGranted,
      );

      // Persist so subsequent cold starts skip automatically.
      if (!force) {
        await AppStorage.instance.setBool(
          StorageKeys.permissionServiceAutoPrompted,
          true,
        );
      }
      _sessionPrompted = true;
    });
  }

  /// Request essential permissions only: BT + Location (When In Use).
  ///
  /// Notification is requested separately by FCM after this sweep.
  /// One-by-one with a longer pause between each — suitable for the
  /// tutorial flow where we don't want to overwhelm a new user.
  Future<void> requestEssentials({
    Duration delayBetween = const Duration(seconds: 1),
    void Function()? onLocationGranted,
  }) {
    return _serialized(() async {
      _log.info('Requesting essential permissions (tutorial flow)');

      final permissions = _consentFiltered(_essentialPermissions());
      await _requestSequentially(
        permissions,
        delayBetween: delayBetween,
        onLocationGranted: onLocationGranted,
      );
    });
  }

  /// Request glasses-specific permissions: Microphone only.
  ///
  /// Halo camera capture uses BLE (not the phone camera). Called just before
  /// connecting so the user has context for why the mic is needed.
  Future<void> requestGlassesPermissions({
    Duration delayBetween = const Duration(milliseconds: 800),
  }) {
    return _serialized(() async {
      _log.info('Requesting glasses permissions (mic)');

      final permissions = _consentFiltered([Permission.microphone]);
      await _requestSequentially(permissions, delayBetween: delayBetween);
    });
  }

  /// Drops BT / mic from automatic sweeps when the in-app consent sheet
  /// opted them out (mirrors FCM's notification gate). Location is mandatory
  /// and never consent-gated. Explicit user actions (scan tap, enroll Start)
  /// bypass this via their own in-context requests.
  List<Permission> _consentFiltered(List<Permission> permissions) {
    return permissions.where((perm) {
      if (perm == Permission.bluetooth ||
          perm == Permission.bluetoothScan ||
          perm == Permission.bluetoothConnect) {
        return _consentAllows(StorageKeys.permissionConsentBluetoothOptIn);
      }
      if (perm == Permission.microphone) {
        return _consentAllows(StorageKeys.permissionConsentMicrophoneOptIn);
      }
      return true;
    }).toList();
  }

  static bool _consentAllows(String optInKey) {
    final storage = AppStorage.instance;
    final sheetCompleted = storage.getBoolOrDefault(
      StorageKeys.permissionConsentSheetCompleted,
      fallback: false,
    );
    if (!sheetCompleted) {
      return true;
    }
    return storage.getBoolOrDefault(optInKey, fallback: true);
  }

  /// In-context Bluetooth gate for the scan flow.
  ///
  /// Requests the OS Bluetooth permission right before scanning if the OS can
  /// still prompt. Returns true when scanning may proceed. Never opens
  /// Settings itself — on false the caller shows an explicit Settings CTA.
  Future<bool> ensureBluetoothForScan() {
    var allowed = false;
    return _serialized(() async {
      allowed = await _checkOrRequestBluetoothForScan();
    }).then((_) => allowed);
  }

  Future<bool> _checkOrRequestBluetoothForScan() async {
    try {
      if (Platform.isIOS) {
        final nativeStatus = await _iosBluetoothChannel.invokeMethod<String>(
          'checkBluetoothPermission',
        );
        if (nativeStatus == 'granted') {
          return true;
        }
        if (nativeStatus == 'denied' || nativeStatus == 'restricted') {
          return false;
        }
        // Not determined — trigger the one-time CoreBluetooth prompt.
        await _iosBluetoothChannel.invokeMethod<String>('initializeBluetooth');
        final after = await _iosBluetoothChannel.invokeMethod<String>(
          'checkBluetoothPermission',
        );
        // notDetermined after init: the OS alert may still be pending — let
        // the scan proceed; CoreBluetooth surfaces the final state at runtime.
        return after == 'granted' || after == 'notDetermined';
      }

      var scan = await Permission.bluetoothScan.status;
      var connect = await Permission.bluetoothConnect.status;
      if (scan.isGranted && connect.isGranted) {
        return true;
      }
      // Android `status` never reports permanentlyDenied; the request below
      // answers immediately, without a dialog, when it is.
      final results = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();
      scan = results[Permission.bluetoothScan] ?? scan;
      connect = results[Permission.bluetoothConnect] ?? connect;
      return scan.isGranted && connect.isGranted;
    } catch (e, st) {
      _log.warning('Bluetooth scan permission check failed: $e', e, st);
      // Never brick scanning on a status-plugin failure — the adapter-state
      // check downstream still reports real Bluetooth problems.
      return true;
    }
  }

  /// Check if all required permissions are granted.
  Future<bool> hasAllPermissions() async {
    try {
      final results = await _checker.checkAllPermissions();
      return results.values
          .where((r) => r.isRequired)
          .every((r) => r.isGranted);
    } catch (e) {
      _log.warning('Failed to check permissions: $e');
      return false;
    }
  }

  /// Reset the persisted auto-prompt flag (debug / dev tools only).
  Future<void> resetPromptFlag() async {
    _sessionPrompted = false;
    await AppStorage.instance.delete(StorageKeys.permissionServiceAutoPrompted);
    _log.info('Permission prompt flag reset');
  }

  // ---------------------------------------------------------------------------
  // Private
  // ---------------------------------------------------------------------------

  /// Runs [body] on the app-wide OS-permission chain.
  ///
  /// Use for permission prompts issued by other plugins (e.g. Geolocator) so
  /// they cannot collide with permission_handler dialogs — Android drops one
  /// of two concurrent requests ("Can request only one set of permissions at
  /// a time").
  static Future<T> runExclusiveOsPrompt<T>(Future<T> Function() body) {
    final completer = Completer<T>();
    _pluginRequestChain = _pluginRequestChain
        .then((_) => body())
        .then((value) {
          completer.complete(value);
        })
        .catchError((Object e, StackTrace st) {
          completer.completeError(e, st);
        });
    return completer.future;
  }

  /// Runs [body] after any in-flight permission work completes.
  ///
  /// Errors are delivered to the returned [Future] without poisoning the
  /// static chain (the next caller still runs).
  Future<void> _serialized(Future<void> Function() body) {
    final completer = Completer<void>();
    _pluginRequestChain = _pluginRequestChain
        .then((_) => body())
        .then((_) {
          completer.complete();
        })
        .catchError((Object e, StackTrace st) {
          completer.completeError(e, st);
        });
    return completer.future;
  }

  /// All permissions this service may request — platform-specific.
  ///
  /// Notification is intentionally omitted (FCM owns that OS prompt).
  List<Permission> _allPermissions() {
    if (Platform.isIOS) {
      return [
        Permission.bluetooth,
        Permission.locationWhenInUse,
        Permission.microphone,
      ];
    } else {
      // Android 12+ (default sync list from PermissionChecker)
      return [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.locationWhenInUse,
        Permission.microphone,
      ];
    }
  }

  /// Essential permissions (BT + Location) — no mic; notification via FCM.
  List<Permission> _essentialPermissions() {
    if (Platform.isIOS) {
      return [Permission.bluetooth, Permission.locationWhenInUse];
    } else {
      return [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.locationWhenInUse,
      ];
    }
  }

  /// iOS: `permission_handler` can misreport mic status when WebRTC / `record`
  /// already hold the audio session. Trust [AudioRecorder.hasPermission].
  Future<bool> _iosMicrophoneUsable() async {
    final recorder = AudioRecorder();
    try {
      return await recorder.hasPermission();
    } catch (e) {
      _log.fine('iOS mic hasPermission check failed: $e');
      return false;
    } finally {
      await recorder.dispose();
    }
  }

  static const MethodChannel _iosBluetoothChannel = MethodChannel(
    BluetoothConstants.frameBluetoothChannel,
  );

  /// iOS Bluetooth must use CoreBluetooth (`CBManager.authorization`).
  ///
  /// `permission_handler`'s [Permission.bluetooth] request/status can diverge
  /// from the native authorization that [PermissionChecker] and BLE runtime
  /// actually trust — which left onboarding stuck on permissionsDenied even
  /// after the user toggled Bluetooth for Brilliant Noa in Settings.
  Future<void> _requestIosBluetoothViaCoreBluetooth() async {
    try {
      final nativeStatus = await _iosBluetoothChannel.invokeMethod<String>(
        'checkBluetoothPermission',
      );
      if (nativeStatus == 'granted') {
        _log.fine('iOS Bluetooth already granted via CoreBluetooth');
        return;
      }
      if (nativeStatus == 'denied' || nativeStatus == 'restricted') {
        _log.info(
          'iOS Bluetooth $nativeStatus — opening App Settings '
          '(cannot re-prompt CoreBluetooth)',
        );
        await openAppSettings();
        return;
      }

      _log.info(
        'Requesting iOS Bluetooth via CoreBluetooth initializeBluetooth',
      );
      final result = await _iosBluetoothChannel.invokeMethod<String>(
        'initializeBluetooth',
      );
      _log.info('iOS Bluetooth initializeBluetooth result: $result');
      // Do not auto-open Settings here — onboarding shows permissionsDenied
      // with an explicit Open Settings action when CoreBluetooth is still off.
    } catch (e, st) {
      _log.warning(
        'iOS Bluetooth CoreBluetooth request failed — falling back to '
        'permission_handler',
        e,
        st,
      );
      final result = await Permission.bluetooth.request();
      _log.info('Permission.bluetooth fallback result: $result');
    }
  }

  /// Request each permission sequentially, skipping already-granted ones.
  ///
  /// Permanently denied → Settings (except location — see below).
  /// [Permission.locationWhenInUse] never auto-opens Settings — LocationGate
  /// owns that path.
  Future<void> _requestSequentially(
    List<Permission> permissions, {
    Duration delayBetween = const Duration(milliseconds: 800),
    void Function()? onLocationGranted,
  }) async {
    for (var i = 0; i < permissions.length; i++) {
      final perm = permissions[i];

      if (Platform.isIOS && perm == Permission.bluetooth) {
        await _requestIosBluetoothViaCoreBluetooth();
        if (i < permissions.length - 1) {
          await Future.delayed(delayBetween);
        }
        continue;
      }

      if (perm == Permission.microphone && Platform.isIOS) {
        if (await _iosMicrophoneUsable()) {
          _log.fine(
            'Microphone usable via native session — skipping permission_handler',
          );
          continue;
        }
      }

      // Check current status — skip if already granted.
      final status = await perm.status;
      if (status.isGranted) {
        _log.fine('$perm already granted — skipping');
        continue;
      }

      // Permanently denied → Settings (location When In Use is LocationGate-owned).
      if (status.isPermanentlyDenied) {
        if (perm == Permission.microphone &&
            Platform.isIOS &&
            await _iosMicrophoneUsable()) {
          _log.info(
            'Microphone usable despite permission_handler permanentlyDenied',
          );
          continue;
        }
        if (perm == Permission.locationWhenInUse ||
            perm == Permission.location) {
          _log.info(
            '$perm permanently denied — skip Settings '
            '(LocationGate owns hard-block)',
          );
          continue;
        }
        _log.info('$perm permanently denied — opening Settings');
        await openAppSettings();
        continue;
      }

      // Request via OS dialog.
      _log.info('Requesting $perm');
      final result = await perm.request();
      _log.info('$perm result: $result');

      if (Platform.isAndroid) {
        await _handleAndroidRequestResult(perm, result);
      }

      if (result.isGranted && _isLocationPermission(perm)) {
        onLocationGranted?.call();
      }

      // Pause between dialogs so the user isn't overwhelmed.
      if (i < permissions.length - 1) {
        await Future.delayed(delayBetween);
      }
    }
  }

  /// Android only: since permission_handler_android 14.1, `status` cannot
  /// report permanentlyDenied — only `request()` can (the OS answers at once,
  /// without a dialog). A permanentlyDenied right after a denial in this
  /// session is the user's second "Don't allow" in the dialog: stay quiet, and
  /// Settings opens on the next attempt (as when `status` reported it). Never
  /// persisted, so a later reset to "Ask every time" just shows the dialog.
  static Future<void> _handleAndroidRequestResult(
    Permission perm,
    PermissionStatus result,
  ) async {
    if (result.isDenied) {
      _androidDeniedThisSession.add(perm);
      return;
    }
    if (!result.isPermanentlyDenied) {
      _androidDeniedThisSession.remove(perm);
      return;
    }
    if (_androidDeniedThisSession.remove(perm)) {
      _log.info('$perm denied again — Settings on the next attempt');
      return;
    }
    if (perm == Permission.locationWhenInUse || perm == Permission.location) {
      _log.info(
        '$perm permanently denied — skip Settings '
        '(LocationGate owns hard-block)',
      );
      return;
    }
    _log.info('$perm permanently denied — opening Settings');
    await openAppSettings();
  }

  static bool _isLocationPermission(Permission perm) =>
      perm == Permission.locationWhenInUse ||
      perm == Permission.location ||
      perm == Permission.locationAlways;
}
