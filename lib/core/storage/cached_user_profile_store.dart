import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/models/api/user_profile_detail.dart';

final _log = Logger('CachedUserProfileStore');

/// Full current-user profile persisted in MMKV.
///
/// Source of truth for cold start. API / login / PATCH keep calling
/// [writeIfChanged] — identical payloads are skipped (no write, no churn).
/// JWTs stay in [SecureTokenStorage], never here.
abstract final class CachedUserProfileStore {
  static AppStorage get _storage => AppStorage.instance;

  /// Reads full profile. Migrates legacy lean identity blob once if needed.
  static UserProfileDetail? read() {
    final json = _storage.getJson(StorageKeys.cachedUserProfile);
    if (json != null) {
      try {
        final profile = UserProfileDetail.fromJson(json);
        if (profile.userId.trim().isEmpty) {
          return null;
        }
        return profile;
      } catch (e) {
        _log.warning('Failed to decode cached user profile: $e');
      }
    }

    // One-shot migrate from lean identity cache.
    final lean = CachedUserIdentityStore.read();
    if (lean == null) {
      return null;
    }
    final migrated = lean.toMinimalProfile();
    // Best-effort upgrade write (ignore failures).
    writeIfChanged(migrated).catchError((Object e) {
      _log.fine('Lean→full profile migrate write failed: $e');
      return false;
    });
    return migrated;
  }

  /// Persists when [profile] differs from the current blob. Returns `true` if written.
  static Future<bool> writeIfChanged(UserProfileDetail profile) async {
    final userId = profile.userId.trim();
    if (userId.isEmpty) {
      return false;
    }
    final current = _readRaw();
    if (current == profile) {
      return false;
    }
    await _storage.setJson(StorageKeys.cachedUserProfile, profile.toJson());
    // Drop legacy lean key once full profile is authoritative.
    await CachedUserIdentityStore.clear();
    _log.fine('Cached user profile updated for $userId');
    return true;
  }

  static UserProfileDetail? _readRaw() {
    final json = _storage.getJson(StorageKeys.cachedUserProfile);
    if (json == null) {
      return null;
    }
    try {
      return UserProfileDetail.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// Clears full profile + legacy lean identity.
  static Future<void> clear() async {
    if (_storage.containsKey(StorageKeys.cachedUserProfile)) {
      await _storage.delete(StorageKeys.cachedUserProfile);
    }
    await CachedUserIdentityStore.clear();
    _log.fine('Cached user profile cleared');
  }
}
