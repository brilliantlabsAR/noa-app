import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'user_info_provider.g.dart';

final _log = Logger('UserInfo');

/// Optional hook so [UserInfo.ensureLoaded] can sync full profile without a
/// circular import on [profileProvider]. Wired from [Profile.build].
void Function(UserProfileDetail detail)? userInfoProfileSyncHook;

/// Central current-user **identity chrome** (email / name / avatar / id).
///
/// Durable full profile lives in [CachedUserProfileStore] (MMKV). This notifier
/// holds a lean in-memory slice so XP/stats updates do not rebuild settings HUD.
///
/// **Reads:** watch [userInfoProvider] (or the thin selectors below).
/// **Writes:** existing login / restore / `profile.setProfile` / PATCH paths
/// call [UserInfo.applyFromProfile] — do not remove those API calls.
@Riverpod(keepAlive: true)
class UserInfo extends _$UserInfo {
  bool _ensureInFlight = false;

  @override
  CachedUserIdentity? build() {
    if (!AuthSessionStore.isLoggedIn) {
      return null;
    }
    final full = CachedUserProfileStore.read();
    if (full != null) {
      return CachedUserIdentity.fromProfile(full);
    }
    return CachedUserIdentityStore.read();
  }

  /// Apply identity from a full/partial profile (API / login / restore).
  ///
  /// No-op when identity fields are unchanged — avoids UI rebuilds.
  /// Full-profile MMKV persistence is owned by [Profile.setProfile].
  void applyFromProfile(UserProfileDetail profile) {
    final next = CachedUserIdentity.fromProfile(profile);
    if (next.userId.isEmpty) {
      return;
    }
    _apply(next);
  }

  /// Apply a lean identity snapshot directly.
  void apply(CachedUserIdentity next) {
    if (next.userId.isEmpty) {
      return;
    }
    _apply(next);
  }

  void _apply(CachedUserIdentity next) {
    if (state == next) {
      return;
    }
    state = next;
  }

  /// Clears in-memory identity (MMKV clear is owned by logout / reconcile).
  void clear() {
    if (state == null) {
      return;
    }
    state = null;
  }

  /// MMKV miss while session is logged in → one `GET /users/me/` then apply.
  ///
  /// Does not remove or replace other API call sites; it only fills a hole.
  Future<void> ensureLoaded() async {
    if (state != null || _ensureInFlight) {
      return;
    }
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }

    final full = CachedUserProfileStore.read();
    if (full != null) {
      applyFromProfile(full);
      return;
    }
    final lean = CachedUserIdentityStore.read();
    if (lean != null) {
      if (state != lean) {
        state = lean;
      }
      return;
    }

    _ensureInFlight = true;
    try {
      final detail = await ref
          .read(profileRepositoryProvider)
          .fetchCurrentUser();
      applyFromProfile(detail);
      userInfoProfileSyncHook?.call(detail);
    } catch (e, st) {
      _log.warning('ensureLoaded failed: $e', e, st);
    } finally {
      _ensureInFlight = false;
    }
  }
}

/// Current user id from [userInfoProvider], else null.
@Riverpod(keepAlive: true)
String? currentUserId(Ref ref) {
  final id = ref.watch(userInfoProvider.select((u) => u?.userId));
  if (id == null || id.isEmpty) {
    return null;
  }
  return id;
}

/// Display name for chrome (`Player` when empty).
@Riverpod(keepAlive: true)
String currentUserDisplayName(Ref ref) {
  final name = ref.watch(userInfoProvider.select((u) => u?.name));
  final trimmed = name?.trim() ?? '';
  return trimmed.isNotEmpty ? trimmed : UserProfileDetail.defaultDisplayName;
}

/// Email for settings / account chrome (may be empty while logged in).
@Riverpod(keepAlive: true)
String currentUserEmail(Ref ref) {
  return ref.watch(userInfoProvider.select((u) => u?.email)) ?? '';
}

/// Avatar URL for HUD / Halo (null when unset).
@Riverpod(keepAlive: true)
String? currentUserAvatarUrl(Ref ref) {
  final url = ref.watch(userInfoProvider.select((u) => u?.avatarUrl));
  if (url == null || url.isEmpty) {
    return null;
  }
  return url;
}

/// Stable `avatarId@version` for [NoaAvatar] cache (null when unset).
final currentUserAvatarCacheKeyProvider = Provider<String?>((ref) {
  final key = ref.watch(userInfoProvider.select((u) => u?.avatarCacheKey));
  final trimmed = key?.trim() ?? '';
  if (trimmed.isEmpty) {
    return null;
  }
  return trimmed;
});
