import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';

final _log = Logger('ProgramReviewFcmCache');

/// Persists review outcome FCM from the background isolate for main isolate apply.
abstract final class ProgramReviewFcmCache {
  static const String _queueKey = 'program_review_fcm_queue_v1';

  static Future<void> persistFromFcmData(Map<String, dynamic> raw) async {
    final review = parseMiniappReviewFromFcm(raw);
    if (review == null) {
      return;
    }
    await AppStorage.init();
    final queue = _readQueue();
    queue.removeWhere((e) => e['programId'] == review.programId);
    queue.add({
      'programId': review.programId,
      'status': review.status,
      'remark': review.remark,
    });
    await AppStorage.instance.setString(_queueKey, jsonEncode(queue));
    _log.info(
      'Cached review FCM prog=${review.programId} status=${review.status}',
    );
  }

  static List<MiniappReviewFcmPayload> drainAll() {
    try {
      final queue = _readQueue();
      if (queue.isEmpty) {
        return [];
      }
      AppStorage.instance.delete(_queueKey);
      return queue.map(_decode).whereType<MiniappReviewFcmPayload>().toList();
    } catch (_) {
      return [];
    }
  }

  static List<Map<String, dynamic>> _readQueue() {
    try {
      final raw = AppStorage.instance.getString(_queueKey);
      if (raw == null || raw.isEmpty) {
        return [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return [];
      }
      return decoded
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    } catch (e) {
      _log.warning('Failed to read review FCM cache: $e');
      return [];
    }
  }

  static MiniappReviewFcmPayload? _decode(Map<String, dynamic> map) {
    final programId = map['programId']?.toString().trim() ?? '';
    final status = map['status']?.toString().trim() ?? '';
    if (programId.isEmpty || !isMiniappReviewTerminalStatus(status)) {
      return null;
    }
    final remark = map['remark']?.toString().trim();
    return MiniappReviewFcmPayload(
      programId: programId,
      status: status.toLowerCase(),
      remark: remark != null && remark.isNotEmpty ? remark : null,
    );
  }
}
