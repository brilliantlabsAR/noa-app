import 'package:noa/services/game/game_inbox_payload.dart';

/// Terminal moderation outcomes pushed when a submitted mini-app is reviewed.
const miniappReviewTerminalStatuses = {'approved', 'rejected'};

bool isMiniappReviewTerminalStatus(String status) {
  return miniappReviewTerminalStatuses.contains(status.trim().toLowerCase());
}

/// True for FCM payloads like `App Approved` / `App Rejected` (no build job id).
bool isMiniappReviewFcm(Map<String, dynamic> raw) {
  return parseMiniappReviewFromFcm(raw) != null;
}

bool isMiniappReviewPayload(Map<String, dynamic> map) {
  final programId = (map['programId'] ?? '').toString().trim();
  final status = (map['status'] ?? '').toString();
  final jobId = (map['jobRequestId'] ?? '').toString().trim();
  return programId.isNotEmpty &&
      jobId.isEmpty &&
      isMiniappReviewTerminalStatus(status);
}

MiniappReviewFcmPayload? parseMiniappReviewFromFcm(Map<String, dynamic> raw) {
  final flat = flattenNotificationFcmData(raw);
  if (!isMiniappReviewPayload(flat)) {
    return null;
  }

  final programId = (flat['programId'] ?? '').toString().trim();
  final status = (flat['status'] ?? '').toString().trim().toLowerCase();
  final remarkRaw = flat['remark'] ?? flat['publishRemark'];
  final remark = remarkRaw?.toString().trim();

  return MiniappReviewFcmPayload(
    programId: programId,
    status: status,
    remark: remark != null && remark.isNotEmpty ? remark : null,
  );
}

final class MiniappReviewFcmPayload {
  const MiniappReviewFcmPayload({
    required this.programId,
    required this.status,
    this.remark,
  });

  final String programId;
  final String status;
  final String? remark;

  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}
