import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

/// Debug-only FCM trace using [debugPrint] (not `dart:developer` log).
///
/// Pretty JSON data blocks are easy to copy from the console. No work when
/// [enabled] is false (release/profile builds).
class FcmDebugLogger {
  FcmDebugLogger._();

  static const String _banner = '════════ NOA FCM ════════';

  /// Master switch — defaults to [kDebugMode].
  static bool enabled = kDebugMode;

  /// When true, prints indented JSON for the data payload.
  static bool prettyJson = true;

  /// One-line event (listener attached, routing, token, etc.).
  static void logEvent(String tag, String message) {
    if (!enabled) {
      return;
    }
    _emit(tag, message);
  }

  static void logWarning(String message) {
    if (!enabled) {
      return;
    }
    _emit('WARN', message);
  }

  static void logError(String message, [Object? error, StackTrace? stack]) {
    if (!enabled) {
      return;
    }
    final buffer = StringBuffer()..writeln(message);
    if (error != null) {
      buffer.writeln(error.toString());
    }
    if (stack != null) {
      buffer.writeln(stack.toString());
    }
    _emit('ERROR', buffer.toString().trimRight());
  }

  /// Full receive log: summary line + copyable data JSON.
  static void logReceived(RemoteMessage message, {required String source}) {
    if (!enabled) {
      return;
    }

    final data = Map<String, dynamic>.from(message.data);
    if (data.isNotEmpty && isMiniappReviewFcm(data)) {
      final flat = flattenNotificationFcmData(data);
      MiniAppLog.reviewStatus(
        programId: (flat['programId'] ?? flat['program_id'] ?? '').toString(),
        status: (flat['status'] ?? '').toString(),
      );
      return;
    }
    if (data.isNotEmpty && isMiniappJobFcm(data)) {
      final flat = flattenNotificationFcmData(data);
      MiniAppLog.fcm(
        source: source,
        jobId: flat['jobRequestId']?.toString(),
        status: flat['status']?.toString(),
        programId: flat['programId']?.toString(),
      );
      return;
    }

    final flat = data.isNotEmpty
        ? flattenNotificationFcmData(data)
        : const <String, dynamic>{};
    final routing = flat.isNotEmpty ? GameFcmRouting.fromRaw(flat) : null;

    final categoryTop = data['category'];
    final categoryFlat = flat['category'];
    final category = categoryTop ?? categoryFlat;
    final categoryMismatch =
        categoryTop != null &&
        categoryFlat != null &&
        categoryTop.toString() != categoryFlat.toString();

    final parts = <String>['source=$source'];

    _addPart(
      parts,
      'messageId',
      message.messageId?.isNotEmpty == true ? message.messageId : null,
    );
    _addPart(parts, 'type', gameFcmType(data));
    _addPart(parts, 'category', category);
    if (categoryMismatch) {
      _addPart(parts, 'category_flat', categoryFlat);
    }

    _addPart(parts, 'title', message.notification?.title);
    _addPart(parts, 'body', message.notification?.body);

    parts.add('dataKeys=${flat.isEmpty ? 'none' : flat.keys.join(',')}');

    _addPart(parts, 'profile_slug', routing?.profileSlug);
    _addPart(parts, 'session_id', routing?.sessionId);
    _addPart(parts, 'challenge_id', routing?.challengeId);
    _addPart(parts, 'job_request_id', routing?.jobRequestId);

    if (data.isNotEmpty && isSilentFcmData(data)) {
      parts.add('silent=true');
    }
    if (isGameCategoryFcm(data)) {
      parts.add('game_category=true');
    }

    final buffer = StringBuffer()..writeln('Received ${parts.join(' | ')}');

    if (flat.isNotEmpty) {
      buffer
        ..writeln('Data payload:')
        ..writeln(_formatPayload(flat));
    } else if (data.isNotEmpty) {
      buffer
        ..writeln('Raw data:')
        ..writeln(_formatPayload(data));
    }

    _emit('RECEIVED', buffer.toString().trimRight());
  }

  static String _field(Object? value) => switch (value) {
    null => '(missing)',
    _ when value.toString().trim().isEmpty => '(empty)',
    _ => value.toString().trim(),
  };

  static void _addPart(List<String> parts, String key, Object? value) {
    if (value != null) {
      parts.add('$key=${_field(value)}');
    }
  }

  static String _formatPayload(Map<String, dynamic> data) {
    if (!prettyJson) {
      final keys = data.keys.map((k) => k.toString()).toList()..sort();
      return 'keys: ${keys.join(', ')}';
    }
    try {
      final pretty = const JsonEncoder.withIndent('  ').convert(data);
      const max = ApiConstants.apiDebugMaxJsonChars;
      if (pretty.length <= max) {
        return pretty;
      }
      return '${pretty.substring(0, max)}\n… truncated (${pretty.length} chars total)';
    } catch (_) {
      return data.toString();
    }
  }

  static void _emit(String tag, String message) {
    debugPrint(_banner);
    debugPrint('[$tag]');
    for (final line in message.split('\n')) {
      debugPrint(line);
    }
    debugPrint(_banner);
  }
}

/// Top-level hook for background isolate (forwards to [FcmDebugLogger]).
void logFcmReceived(RemoteMessage message, {required String source}) {
  FcmDebugLogger.logReceived(message, source: source);
}
