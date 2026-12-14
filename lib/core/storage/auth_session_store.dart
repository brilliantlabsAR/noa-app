import 'package:logging/logging.dart';
import 'package:flutter/foundation.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/unique_id.dart';

final _log = Logger('AuthSessionStore');

/// MMKV session flag for cold start (sync read after [AppStorage.init]).
///
/// JWT remains in [SecureTokenStorage]; [isLoggedIn] is the fast MMKV gate for
/// pref/notification providers so they never watch [AppStateManager] during bootstrap.
abstract final class AuthSessionStore {
  static AppStorage get _storage => AppStorage.instance;

  /// When set (unit tests only), bypasses MMKV for session flag writes.
  @visibleForTesting
  static Future<void> Function(String userId)? debugMarkLoggedIn;

  /// When set (unit tests only), bypasses MMKV for session flag clears.
  @visibleForTesting
  static Future<void> Function()? debugMarkLoggedOut;

  static bool get isLoggedIn =>
      _storage.getBoolOrDefault(StorageKeys.sessionLoggedIn, fallback: false);

  static String? get cachedUserId =>
      _storage.getString(StorageKeys.cachedUserId);

  static Future<void> markLoggedIn(String userId) async {
    if (debugMarkLoggedIn != null) {
      await debugMarkLoggedIn!(userId);
      return;
    }
    await ensureInstallMarker();
    await _storage.setBool(StorageKeys.sessionLoggedIn, true);
    await _storage.setString(StorageKeys.cachedUserId, userId);
  }

  static Future<void> markLoggedOut() async {
    if (debugMarkLoggedOut != null) {
      await debugMarkLoggedOut!();
      return;
    }
    await _storage.setBool(StorageKeys.sessionLoggedIn, false);
    if (_storage.containsKey(StorageKeys.cachedUserId)) {
      await _storage.delete(StorageKeys.cachedUserId);
    }
  }

  /// Ensures MMKV and Keychain agree. Call once after [AppStorage.init].
  ///
  /// iOS Keychain can survive app uninstall while MMKV is wiped — without this,
  /// reinstall looks like an auto-login. When MMKV has no install marker but
  /// Keychain still has tokens (and no other MMKV user data), tokens are cleared.
  ///
  /// Keychain locked (background launch before first unlock): skip — nothing
  /// is cleared, and startup must still reach `runApp`.
  static Future<void> reconcileWithSecureStorage(
    SecureTokenStorage tokenStorage,
  ) async {
    try {
      await _reconcileWithSecureStorage(tokenStorage);
    } catch (e) {
      if (!SecureTokenStorage.isKeychainUnavailable(e)) {
        rethrow;
      }
      _log.warning('Keychain locked at launch — session reconcile skipped');
    }
  }

  static Future<void> _reconcileWithSecureStorage(
    SecureTokenStorage tokenStorage,
  ) async {
    final hasMarker = _storage.containsKey(StorageKeys.appInstallMarker);

    if (!hasMarker) {
      final hasTokens = await tokenStorage.hasSession();
      final mmkvHasUserData = _mmkvIndicatesPriorInstall();

      if (hasTokens && !mmkvHasUserData) {
        _log.warning(
          'Fresh install with orphaned secure tokens — clearing Keychain session',
        );
        await tokenStorage.clearTokens();
        await CachedUserProfileStore.clear();
        await markLoggedOut();
      } else if (!hasTokens) {
        await CachedUserProfileStore.clear();
        await markLoggedOut();
      }

      await ensureInstallMarker();
      return;
    }

    final hasTokens = await tokenStorage.hasSession();
    if (!isLoggedIn && hasTokens) {
      _log.warning('Secure tokens without MMKV session flag — clearing tokens');
      await tokenStorage.clearTokens();
      await CachedUserProfileStore.clear();
      await markLoggedOut();
      return;
    }

    if (isLoggedIn && !hasTokens) {
      _log.info('MMKV session flag without tokens — clearing session flag');
      await CachedUserProfileStore.clear();
      await markLoggedOut();
    }
  }

  static Future<void> ensureInstallMarker() async {
    if (!_storage.containsKey(StorageKeys.appInstallMarker)) {
      await _storage.setString(
        StorageKeys.appInstallMarker,
        generateUniqueId(),
      );
    }
  }

  static bool _mmkvIndicatesPriorInstall() {
    if (isLoggedIn) {
      return true;
    }
    if (_storage.containsKey(StorageKeys.cachedUserId)) {
      return true;
    }
    if (_storage.containsKey(StorageKeys.userAcceptedTerms)) {
      return true;
    }
    if (_storage.containsKey(StorageKeys.hasCompletedOnboarding)) {
      return true;
    }
    if (_storage.containsKey(StorageKeys.userPrefsBlob)) {
      return true;
    }
    return false;
  }
}
