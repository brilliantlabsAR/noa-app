import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';

/// Device-local hatch naming resume payload (survives process death).
class PendingGenesisHatchNaming {
  const PendingGenesisHatchNaming({
    required this.userId,
    this.inboxNotificationId,
    this.nameScenario,
    this.meetSystemResponse,
  });

  final String userId;
  final String? inboxNotificationId;
  final String? nameScenario;
  final String? meetSystemResponse;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    if (inboxNotificationId != null) 'inboxNotificationId': inboxNotificationId,
    if (nameScenario != null) 'nameScenario': nameScenario,
    if (meetSystemResponse != null) 'meetSystemResponse': meetSystemResponse,
  };

  factory PendingGenesisHatchNaming.fromJson(Map<String, dynamic> json) {
    return PendingGenesisHatchNaming(
      userId: (json['userId'] as String?)?.trim() ?? '',
      inboxNotificationId: (json['inboxNotificationId'] as String?)?.trim(),
      nameScenario: (json['nameScenario'] as String?)?.trim(),
      meetSystemResponse: (json['meetSystemResponse'] as String?)?.trim(),
    );
  }
}

abstract final class PendingGenesisHatchNamingStore {
  static final _log = Logger('PendingGenesisHatchNamingStore');

  static Future<void> save(PendingGenesisHatchNaming pending) async {
    if (pending.userId.isEmpty) {
      return;
    }
    final hasPayload =
        (pending.inboxNotificationId?.isNotEmpty ?? false) ||
        (pending.nameScenario?.isNotEmpty ?? false) ||
        (pending.meetSystemResponse?.isNotEmpty ?? false);
    if (!hasPayload) {
      return;
    }
    try {
      await AppStorage.instance.setString(
        StorageKeys.pendingGenesisHatchNaming,
        jsonEncode(pending.toJson()),
      );
    } catch (e, st) {
      _log.warning('Failed to persist hatch naming payload: $e', e, st);
    }
  }

  static PendingGenesisHatchNaming? loadForUser(String userId) {
    if (userId.isEmpty) {
      return null;
    }
    try {
      final raw = AppStorage.instance.getString(
        StorageKeys.pendingGenesisHatchNaming,
      );
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final pending = PendingGenesisHatchNaming.fromJson(map);
      if (pending.userId != userId) {
        return null;
      }
      return pending;
    } catch (e, st) {
      _log.warning('Failed to load hatch naming payload: $e', e, st);
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      await AppStorage.instance.delete(StorageKeys.pendingGenesisHatchNaming);
    } catch (e, st) {
      _log.warning('Failed to clear hatch naming payload: $e', e, st);
    }
  }
}
