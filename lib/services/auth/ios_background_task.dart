import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

final _log = Logger('IosBackgroundTask');

/// Runs work that must finish once started, even if [action] spans the app
/// going to the background.
///
/// [name] is the label iOS shows for the task.
typedef BackgroundTaskRunner = Future<T> Function<T>(
  String name,
  Future<T> Function() action,
);

/// Asks iOS for a little background time around short work, so a suspend
/// can't cut it off halfway. Other platforms run [action] as is.
///
/// Backed by `xyz.brilliant.noa/background_task` in `AppDelegate.swift`
/// (`beginBackgroundTask` / `endBackgroundTask`). If iOS refuses or the
/// channel fails, [action] still runs, just without the extra time.
abstract final class IosBackgroundTask {
  static const MethodChannel _channel = MethodChannel(
    'xyz.brilliant.noa/background_task',
  );

  static Future<T> run<T>(String name, Future<T> Function() action) async {
    if (kIsWeb || !Platform.isIOS) {
      return action();
    }
    int? token;
    try {
      token = await _channel.invokeMethod<int>('begin', {'name': name});
    } catch (e) {
      _log.fine('Background time not granted for $name: $e');
    }
    try {
      return await action();
    } finally {
      if (token != null) {
        unawaited(_end(token));
      }
    }
  }

  static Future<void> _end(int token) async {
    try {
      await _channel.invokeMethod<void>('end', {'token': token});
    } catch (e) {
      _log.fine('Could not end background task $token: $e');
    }
  }
}
