import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

final _log = Logger('LocationGateOsPrompt');

/// OS When-In-Use prompt helpers for [LocationGateNotifier].
///
/// Android drops a permission dialog if the Activity is not resumed or another
/// plugin already owns the prompt. A dropped request returns [denied] in
/// milliseconds with no UI — we must not treat that as a real user denial.
abstract final class LocationGateOsPrompt {
  LocationGateOsPrompt._();

  static const Duration droppedPromptMaxElapsed = Duration(milliseconds: 500);
  static const Duration postResumeSettle = Duration(milliseconds: 300);
  static const Duration resumeWaitTimeout = Duration(seconds: 20);
  static const int maxDroppedPromptRetries = 3;

  static bool isLikelyDroppedAndroidPrompt({
    required LocationPermission result,
    required Duration elapsed,
    bool? isAndroid,
  }) {
    final android = isAndroid ?? Platform.isAndroid;
    return android &&
        result == LocationPermission.denied &&
        elapsed < droppedPromptMaxElapsed;
  }

  /// Maps [permission_handler] so the request shares the same plugin queue as
  /// mic / Bluetooth (Geolocator uses a second Activity path on Android).
  static Future<LocationPermission> requestWhenInUse() async {
    final status = await Permission.locationWhenInUse.request();
    if (status.isGranted || status.isLimited) {
      return LocationPermission.whileInUse;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return LocationPermission.deniedForever;
    }
    return LocationPermission.denied;
  }

  /// Android ActivityCompat dialogs are dropped unless the Activity is resumed
  /// (first login often returns from a browser / Google sheet still paused).
  static Future<void> waitUntilResumed() async {
    final binding = WidgetsBinding.instance;
    final now = binding.lifecycleState;
    if (now == null || now == AppLifecycleState.resumed) {
      await Future<void>.delayed(postResumeSettle);
      return;
    }

    _log.info('Waiting for resumed before location OS prompt (now=$now)');
    final done = Completer<void>();
    final listener = AppLifecycleListener(
      onResume: () {
        if (!done.isCompleted) {
          done.complete();
        }
      },
    );
    try {
      await done.future.timeout(resumeWaitTimeout);
    } on TimeoutException {
      _log.warning(
        'Timed out waiting for AppLifecycleState.resumed — prompting anyway',
      );
    } finally {
      listener.dispose();
    }
    await Future<void>.delayed(postResumeSettle);
  }
}
