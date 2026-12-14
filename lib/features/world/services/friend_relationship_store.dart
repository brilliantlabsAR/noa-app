import 'dart:async';

import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';

/// Friend request id → user id index (resolves a rejected request's user).
/// Relationship statuses are not saved: server rows and the recovery read
/// (`GET /api/game/open/`) are the truth after a restart.
abstract final class FriendRelationshipStore {
  static AppStorage get _storage => AppStorage.instance;

  /// Saved overrides beat server rows and outlived logout; they are gone.
  static void clearLegacyOverrides() {
    if (_storage.containsKey(StorageKeys.friendRelationshipOverrides)) {
      unawaited(_storage.delete(StorageKeys.friendRelationshipOverrides));
    }
  }

  static Map<String, String> readRequestIndex() {
    final raw = _storage.getJson(StorageKeys.friendRequestIdIndex);
    if (raw == null || raw.isEmpty) {
      return {};
    }
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final requestId = entry.key.trim();
      final userId = entry.value?.toString().trim() ?? '';
      if (requestId.isEmpty || userId.isEmpty) {
        continue;
      }
      out[requestId] = userId;
    }
    return out;
  }

  static Future<void> writeRequestIndex(Map<String, String> index) async {
    await _storage.setJson(StorageKeys.friendRequestIdIndex, index);
  }

  static String? userIdForRequest(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) {
      return null;
    }
    return readRequestIndex()[id];
  }

  static Future<void> setRequestOwner({
    required String requestId,
    required String userId,
  }) async {
    final rid = requestId.trim();
    final uid = userId.trim();
    if (rid.isEmpty || uid.isEmpty) {
      return;
    }
    final next = Map<String, String>.from(readRequestIndex());
    next[rid] = uid;
    await writeRequestIndex(next);
  }

  static Future<void> clearRequestOwner(String requestId) async {
    final rid = requestId.trim();
    if (rid.isEmpty) {
      return;
    }
    final next = Map<String, String>.from(readRequestIndex());
    if (next.remove(rid) == null) {
      return;
    }
    await writeRequestIndex(next);
  }

  /// Drops every saved patch and request owner (logout / account switch).
  /// They belong to the account that received the events: left in place,
  /// User B's map and search showed User A's friend states.
  static Future<void> clearAll() async {
    for (final key in const [
      StorageKeys.friendRelationshipOverrides,
      StorageKeys.friendRequestIdIndex,
    ]) {
      if (_storage.containsKey(key)) {
        await _storage.delete(key);
      }
    }
  }
}
