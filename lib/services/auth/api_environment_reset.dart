import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/session_image_cache.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';
import 'package:noa/features/programs/services/program_storage.dart';
import 'package:noa/features/world/services/friend_relationship_store.dart';
import 'package:noa/features/world/services/map_presence_store.dart';

/// Fresh start when this install moves to another server.
///
/// The dev and prod flavours share one bundle ID, so updating a phone from a
/// dev build to a prod build (or back) keeps the old build's login, caches
/// and FCM token. Accounts and tokens from one server mean nothing on the
/// other, and the old server could keep pushing to this phone.
///
/// Runs once at startup, before any provider reads session state: clears
/// what logout clears locally (no server call — the old server's tokens are
/// useless to the new one) and deletes the FCM token so a new one is issued
/// and registered with the new server at the next login.
abstract final class ApiEnvironmentReset {
  static final _log = Logger('ApiEnvironmentReset');

  /// Installs from before flavours never stored the key; they all ran as
  /// `dev`.
  static const String _environmentBeforeFlavours = 'dev';

  static Future<void> runIfEnvironmentChanged() async {
    final storage = AppStorage.instance;
    final current = NoaEnvConstants.apiTarget.name;
    final stored = storage.getString(StorageKeys.apiEnvironment);
    final previous = stored ?? _environmentBeforeFlavours;
    if (previous == current) {
      if (stored == null) {
        await storage.setString(StorageKeys.apiEnvironment, current);
      }
      return;
    }

    _log.warning(
      '[ENV] Server changed $previous → $current — signing out and clearing '
      'local account data and the push token',
    );
    await _step('session flag', AuthSessionStore.markLoggedOut);
    await _step('tokens', SecureTokenStorage().clearTokens);
    await _step('profile cache', CachedUserProfileStore.clear);
    await _step('user prefs', UserPrefs().clear);
    await _step(
      'friend request index',
      () => storage.delete(StorageKeys.friendRequestIdIndex),
    );
    await _step(
      'evolution pending',
      MmkvEvolutionPendingStore(() => null).clear,
    );
    await _step('map presence', MapPresenceStore.clearAll);
    await _step('friend states', FriendRelationshipStore.clearAll);
    await _step('avatar cache', CachedAvatarBytes.clearDiskCache);
    await _step(
      'happy avatar cache',
      CachedHappyBurstAvatarBytes.clearDiskCache,
    );
    await _step('program cache', ProgramStorage.clearDiskCache);
    await _step('image caches', clearSessionImageCaches);
    await _step('FCM token', FirebaseMessaging.instance.deleteToken);

    // Written last: an interrupted reset runs again on the next launch.
    await storage.setString(StorageKeys.apiEnvironment, current);
  }

  static Future<void> _step(String label, Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      _log.warning('[ENV] Reset step "$label" failed: $e');
    }
  }
}
