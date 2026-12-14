import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/utils/miniapp_pending_request_parser.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

final _log = Logger('PendingProgramFcmCache');

/// Persists miniapp job FCM updates from the background isolate for the main
/// isolate to apply via [ProgramRequestFcmHandler].
abstract final class PendingProgramFcmCache {
  static const String _queueKey = 'pending_program_fcm_queue_v1';

  static Future<void> persistFromFcmData(Map<String, dynamic> raw) async {
    if (!isMiniappJobFcm(raw)) {
      return;
    }
    final req = parsePendingProgramRequestFromFcm(raw);
    if (req == null) {
      _log.warning('miniapp FCM cache: could not parse payload');
      return;
    }
    await AppStorage.init();
    final queue = _readQueue();
    queue.removeWhere((e) => e['id'] == req.id);
    queue.add(_encode(req));
    await AppStorage.instance.setString(_queueKey, jsonEncode(queue));
    _log.info('Cached miniapp FCM update id=${req.id} status=${req.status}');
  }

  static List<PendingProgramRequest> drainAll() {
    try {
      final queue = _readQueue();
      if (queue.isEmpty) {
        return [];
      }
      AppStorage.instance.delete(_queueKey);
      return queue.map(_decode).whereType<PendingProgramRequest>().toList();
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
      _log.warning('Failed to read miniapp FCM cache: $e');
      return [];
    }
  }

  static Map<String, dynamic> _encode(PendingProgramRequest req) {
    return {
      'id': req.id,
      'programId': req.programId,
      'status': req.status,
      'payload': req.payload,
      'error': req.error,
      'createdAt': req.createdAt.toIso8601String(),
      'isLocal': req.isLocal,
    };
  }

  static PendingProgramRequest? _decode(Map<String, dynamic> map) {
    try {
      final id = map['id']?.toString() ?? '';
      if (id.isEmpty) {
        return null;
      }
      return PendingProgramRequest(
        id: id,
        programId: map['programId']?.toString() ?? '',
        status: map['status']?.toString() ?? 'pending',
        payload: map['payload']?.toString() ?? '',
        error: map['error']?.toString(),
        createdAt:
            DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
            DateTime.now(),
        isLocal: map['isLocal'] == true,
      );
    } catch (e) {
      _log.warning('Skipping malformed cached miniapp request: $e');
      return null;
    }
  }
}
