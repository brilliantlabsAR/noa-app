import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

final _log = Logger('StorageSpace');

/// Free storage on the phone, from the native `StorageSpaceBridge`.
///
/// Never throws: a reading it cannot get is null, and callers treat null as
/// "do not block" so a missing number never stops a download.
///
/// iOS: disk space is a required-reason API (E174.1). The value may only be
/// used on the phone (to decide and to show the user); it must never be sent
/// off the device, so it never goes in a request, a crash report or a
/// release log.
abstract final class StorageSpace {
  static const MethodChannel _channel = MethodChannel(
    'xyz.brilliant.noa/storage_space',
  );

  /// Free bytes for downloads. [opportunistic]: optional background
  /// downloads (iOS reports less room for those). Null when unknown.
  static Future<int?> freeBytes({bool opportunistic = false}) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return null;
    }
    try {
      final value = await _channel.invokeMethod<num>('freeBytes', {
        'opportunistic': opportunistic,
      });
      return value?.toInt();
    } catch (e) {
      _log.fine('[STORAGE] free space unknown: $e');
      return null;
    }
  }

  /// Android can open its own "free up space" screen; iOS has no public
  /// link to iPhone Storage.
  static bool get canOpenManageStorage => !kIsWeb && Platform.isAndroid;

  /// Opens the system screen to free [bytes] (Android). False when nothing
  /// opened.
  static Future<bool> openManageStorage(int bytes) async {
    if (!canOpenManageStorage) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('openManageStorage', {
            'bytes': bytes,
          }) ??
          false;
    } catch (e) {
      _log.warning('[STORAGE] open storage settings failed: $e');
      return false;
    }
  }

  /// Byte counts may go in logs only on Android or in debug builds (see
  /// the iOS rule above).
  static bool get mayLogBytes => kDebugMode || !Platform.isIOS;

  /// "1.2 GB" / "650 MB", rounded up so the user frees enough. Decimal
  /// units, as iPhone and Android storage settings show them.
  static String format(int bytes) {
    const mb = 1000 * 1000;
    const gb = 1000 * mb;
    if (bytes >= gb) {
      final tenths = (bytes * 10 / gb).ceil();
      return '${(tenths / 10).toStringAsFixed(1)} GB';
    }
    final mbs = (bytes / mb).ceil();
    return '${mbs < 1 ? 1 : mbs} MB';
  }
}
