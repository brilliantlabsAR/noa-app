import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/services/realtime/game_realtime_query_service.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/core/state/user_info_provider.dart';
export 'package:noa/core/state/user_info_provider.dart'
    show
        userInfoProvider,
        currentUserIdProvider,
        currentUserDisplayNameProvider,
        currentUserEmailProvider,
        currentUserAvatarUrlProvider;
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_provider.g.dart';

final _profilePersistLog = Logger('ProfilePersist');

/// Authenticated user id — central [userInfoProvider], then session fallback.
///
/// Prefer watching [currentUserIdProvider] / [userInfoProvider] for new code.
@Riverpod(keepAlive: true)
String? userId(Ref ref) {
  final fromInfo = ref.watch(userInfoProvider.select((u) => u?.userId));
  if (fromInfo != null && fromInfo.isNotEmpty) {
    return fromInfo;
  }

  final profileUserId = ref.watch(profileProvider).value?.userId;
  if (profileUserId != null && profileUserId.isNotEmpty) {
    return profileUserId;
  }

  final sessionUserId = ref.watch(
    appStateManagerProvider.select((s) => s.userId),
  );
  if (sessionUserId == null || sessionUserId.isEmpty) {
    return null;
  }
  return sessionUserId;
}

/// Re-export: display name lives on [currentUserDisplayNameProvider] in
/// `user_info_provider.dart` (MMKV-backed, equality-gated).

/// Single source of truth for `GET /api/users/me/` ([UserProfileDetail]).
///
/// Cold start: hydrates **full** profile from [CachedUserProfileStore] (MMKV).
/// Write: [ProfileManager] (PATCH) or [Profile.setProfile] after login / restore
/// — MMKV updated only when the payload actually changes.
@Riverpod(keepAlive: true)
class Profile extends _$Profile {
  Future<UserProfileDetail>? _reloadInFlight;

  @override
  Future<UserProfileDetail?> build() async {
    // Allow [UserInfo.ensureLoaded] to sync full profile without import cycles.
    userInfoProfileSyncHook = setProfile;
    ref.onDispose(() {
      userInfoProfileSyncHook = null;
    });

    if (!AuthSessionStore.isLoggedIn) {
      return null;
    }
    final cached = CachedUserProfileStore.read();
    if (cached == null) {
      return null;
    }
    // Keep chrome selectors hydrated (equality-gated).
    ref.read(userInfoProvider.notifier).applyFromProfile(cached);
    return cached;
  }

  /// Applies API / login / PATCH profile.
  ///
  /// Persists the **full** profile to MMKV when changed. Updates lean
  /// [userInfoProvider] only when identity fields change (no extra rebuilds).
  ///
  /// Replaces (no merge) when previous is null or [userId] differs so account
  /// switches never bleed User A fields into User B.
  void setProfile(UserProfileDetail profile) {
    final previous = state.value;
    final UserProfileDetail next;
    if (previous == null ||
        previous.userId.isEmpty ||
        (profile.userId.isNotEmpty && previous.userId != profile.userId)) {
      next = profile;
    } else {
      next = mergeProfileDetail(previous, profile);
    }

    // Chrome identity (email/name/avatar) — no-op when unchanged.
    ref.read(userInfoProvider.notifier).applyFromProfile(next);

    if (previous == next) {
      return;
    }

    state = AsyncData(next);
    unawaited(_persistFullProfile(next));
  }

  Future<void> _persistFullProfile(UserProfileDetail profile) async {
    try {
      await CachedUserProfileStore.writeIfChanged(profile);
    } catch (e) {
      _profilePersistLog.warning('Failed to persist full user profile: $e');
    }
  }

  Future<UserProfileDetail> reload() async {
    final inFlight = _reloadInFlight;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _reload();
    _reloadInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_reloadInFlight, future)) {
        _reloadInFlight = null;
      }
    }
  }

  Future<UserProfileDetail> _reload() async {
    final previous = state.value;
    try {
      final data = await ref
          .read(profileRepositoryProvider)
          .fetchCurrentUserMap();
      final detail = userProfileDetailFromApiJson(data, mergeWith: previous);
      setProfile(detail);
      return state.value ?? detail;
    } catch (e, st) {
      _profilePersistLog.fine(
        'GET /users/me failed — trying WS user.me.get',
        e,
        st,
      );
      final detail = await ref
          .read(gameRealtimeQueryServiceProvider)
          .fetchUserMe(mergeWith: previous);
      setProfile(detail);
      return state.value ?? detail;
    }
  }
}

/// Profile PATCH / onboarding / delete — updates [profileProvider] after each call.
@Riverpod(keepAlive: true)
class ProfileManager extends _$ProfileManager {
  static final _log = Logger('ProfileManager');

  @override
  void build() {}

  ProfileRepository get _repository => ref.read(profileRepositoryProvider);

  Future<UserProfileDetail> ensureProfile(String userId, String email) async {
    _log.info('Ensuring profile exists for $userId');
    try {
      final cached = ref.read(profileProvider).value;
      if (cached != null) {
        return cached;
      }
      return await ref.read(profileProvider.notifier).reload();
    } catch (e) {
      _log.warning('Profile fetch failed, patching email: $e');
      final detail = await _repository.patchProfile({'email': email});
      ref.read(profileProvider.notifier).setProfile(detail);
      await ref
          .read(appStateManagerProvider.notifier)
          .syncUserFromProfile(detail, userId);
      return detail;
    }
  }

  Future<UserProfileDetail> updateProfile(
    String userId,
    Map<String, dynamic> updates,
  ) async {
    _log.info('Updating profile for $userId');
    final detail = await _repository.patchProfile(updates);
    ref.read(profileProvider.notifier).setProfile(detail);
    await ref
        .read(appStateManagerProvider.notifier)
        .syncUserFromProfile(detail, userId);
    return detail;
  }

  Future<void> registerDevice(String userId, String deviceId) async {
    _log.fine(
      'Device $deviceId paired locally (deviceIds not on profile API yet)',
    );
  }

  Future<void> unregisterDevice(String userId, String deviceId) async {
    _log.fine(
      'Device $deviceId unregistered locally (deviceIds not on profile API yet)',
    );
  }

  Future<UserProfileDetail> recordOnboardingStep(
    String userId,
    int userOnboardingStep,
  ) async {
    final current = ref.read(profileProvider).value;
    if (current != null) {
      if (current.isUserOnboarded) {
        _log.info(
          'Skip onboarding PATCH $userOnboardingStep — already onboarded',
        );
        return current;
      }
      final currentStep = int.tryParse(current.userOnboardingStep.trim()) ?? 0;
      if (userOnboardingStep <= currentStep) {
        _log.info(
          'Skip onboarding PATCH $userOnboardingStep — server at $currentStep',
        );
        return current;
      }
    }
    final detail = await _repository.patchOnboardingStep(userOnboardingStep);
    ref.read(profileProvider.notifier).setProfile(detail);
    await ref
        .read(appStateManagerProvider.notifier)
        .syncUserFromProfile(detail, userId);
    return detail;
  }

  Future<void> completeOnboarding(String userId) async {
    final detail = await recordOnboardingStep(
      userId,
      kMaxUserOnboardingApiStep,
    );
    if (!detail.isUserOnboarded) {
      final patched = await _repository.patchProfile({'isUserOnboarded': true});
      ref.read(profileProvider.notifier).setProfile(patched);
      await ref
          .read(appStateManagerProvider.notifier)
          .syncUserFromProfile(patched, userId);
    }
    _log.info('Completed onboarding for $userId');
  }

  Future<void> deleteProfile(String userId) async {
    await _repository.deleteAccount();
    ref.invalidate(profileProvider);
    _log.info('Deleted account for $userId');
  }
}
