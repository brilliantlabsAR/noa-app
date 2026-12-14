import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';

/// Persisted ready-but-unanswered (or submitted-but-not-complete) evolution.
class EvolutionPendingRecord {
  const EvolutionPendingRecord({
    required this.questionId,
    required this.evolutionLevel,
    required this.submitted,
    this.submittedAt,
    this.failureNotice,
  });

  final int questionId;
  final int evolutionLevel;

  /// True once answers were POSTed and we await `evolution_complete`.
  final bool submitted;

  /// When the answers were POSTed. Null on records written before this field
  /// existed; the notifier then counts from the restore.
  final DateTime? submittedAt;

  /// Reason of a failed evolution the user has not acknowledged yet, so the
  /// "Evolution failed" callout survives a restart.
  final String? failureNotice;

  Map<String, dynamic> toJson() => {
    'question_id': questionId,
    'evolution_level': evolutionLevel,
    'submitted': submitted,
    if (submittedAt != null)
      'submitted_at_ms': submittedAt!.millisecondsSinceEpoch,
    if (failureNotice != null) 'failure_notice': failureNotice,
  };

  static EvolutionPendingRecord? fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return null;
    }
    final id = json['question_id'];
    if (id is! int) {
      return null;
    }
    final level = json['evolution_level'];
    final submittedAtMs = json['submitted_at_ms'];
    return EvolutionPendingRecord(
      questionId: id,
      evolutionLevel: level is int ? level : 0,
      submitted: json['submitted'] == true,
      submittedAt: submittedAtMs is int
          ? DateTime.fromMillisecondsSinceEpoch(submittedAtMs)
          : null,
      failureNotice: json['failure_notice'] as String?,
    );
  }
}

/// JSON key of the account that wrote a stored [EvolutionPendingRecord].
const String evolutionRecordOwnerKey = 'owner_user_id';

/// The stored record for [userId], or null when another account wrote it.
/// Records from before the owner field are the same phone's last user.
EvolutionPendingRecord? evolutionRecordForUser(
  Map<String, dynamic>? json,
  String? userId,
) {
  final owner = json?[evolutionRecordOwnerKey];
  if (owner is String && owner != userId) {
    return null;
  }
  return EvolutionPendingRecord.fromJson(json);
}

/// Contract so the notifier can run without MMKV in tests.
abstract class EvolutionPendingStore {
  EvolutionPendingRecord? read();
  Future<void> write(EvolutionPendingRecord record);
  Future<void> clear();
}

/// MMKV-backed store via [AppStorage].
///
/// One key for the phone, so every record carries the account that wrote it:
/// a late write from the old account during logout (profile reload, push,
/// submitted watch) must never show as the next account's "Hey, lets talk".
class MmkvEvolutionPendingStore implements EvolutionPendingStore {
  MmkvEvolutionPendingStore(this._currentUserId);

  static const String _key = 'evolution_pending_question';
  static const String _ownerKey = evolutionRecordOwnerKey;

  final String? Function() _currentUserId;

  static AppStorage get _storage => AppStorage.instance;

  @override
  EvolutionPendingRecord? read() {
    return evolutionRecordForUser(_storage.getJson(_key), _currentUserId());
  }

  @override
  Future<void> write(EvolutionPendingRecord record) async {
    final uid = _currentUserId();
    if (uid == null || uid.isEmpty) {
      // Signed out: nothing of this account may be kept.
      return;
    }
    await _storage.setJson(_key, {...record.toJson(), _ownerKey: uid});
  }

  @override
  Future<void> clear() {
    return _storage.delete(_key);
  }
}

final evolutionPendingStoreProvider = Provider<EvolutionPendingStore>((ref) {
  return MmkvEvolutionPendingStore(
    () => ref.read(appStateManagerProvider.select((s) => s.userId)),
  );
});
