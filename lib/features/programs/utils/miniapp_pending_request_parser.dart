import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/utils/miniapp_job_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

/// Parses miniapp job FCM / inbox payloads into [PendingProgramRequest].
PendingProgramRequest? parsePendingProgramRequestFromFcm(
  Map<String, dynamic> raw,
) {
  final data = flattenNotificationFcmData(raw);
  final jobRequestId = (data['jobRequestId'] ?? '').toString().trim();
  if (jobRequestId.isEmpty) {
    return null;
  }
  final payload = data['payload'];
  final payloadText = payload is String
      ? payload
      : payload is Map
      ? MiniappJobPayload.description(payload)
      : (data['body'] ?? data['description'] ?? '').toString();
  final status = (data['status'] ?? 'pending').toString();
  // noaapi sends the failure reason as the notification `body`, not `error`.
  final body = data['body']?.toString().trim() ?? '';
  final error =
      data['error']?.toString() ??
      (status == 'failed' && body.isNotEmpty ? body : null);
  return PendingProgramRequest.fromFcm(
    jobRequestId: jobRequestId,
    programId: (data['programId'] ?? '').toString(),
    status: status,
    payload: payloadText,
    error: error,
  );
}
