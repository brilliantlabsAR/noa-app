import 'dart:async';
import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/mappers/noa_user_from_profile.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/api/repositories/devices_repository.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/user_scope_registry.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/cached_user_profile_store.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/session_image_cache.dart';
import 'package:noa/core/utils/timezone_service.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/features/avatar/avatar.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/providers/notifications_session_host.dart';
import 'package:noa/features/notifications/services/fcm_service.dart';
import 'package:noa/features/notifications/services/push_token_service.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_local_store.dart';
import 'package:noa/features/onboarding/services/permission_checker.dart';
import 'package:noa/features/onboarding/utils/onboarding_tutorial_api_sync.dart';
import 'package:noa/features/overlay/providers/overlay_controllers_provider.dart';
import 'package:noa/features/prefs/providers/pref_catalog_provider.dart';
import 'package:noa/features/prefs/providers/pref_catalog_warmup.dart';
import 'package:noa/features/profile/providers/halo_volume_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/profile/providers/tts_speed_provider.dart';
import 'package:noa/features/programs/notifications/program_node_execution_handler.dart';
import 'package:noa/features/programs/services/program_storage.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/services/friend_relationship_store.dart';
import 'package:noa/features/world/services/map_presence_store.dart';
import 'package:noa/features/world/services/profile_detail_cache.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/device_history.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/location_update_coordinator.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/noa_api.dart';
import 'package:noa/services/profile/profile_prefs_sync.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/services/session_teardown_coordinator.dart';
import 'package:noa/services/voice/captured_speech_publisher.dart';
import 'package:noa/services/voice/notes/glinerel_conversing_probe.dart';
import 'package:noa/services/voice/notes/note_nlp_later_queue.dart';
import 'package:noa/services/user_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'app_state.dart';

part 'app_state_manager.g.dart';

/// Provider for the AppStateManager that serves as the single source of truth
/// for all global application state management.
///
/// This manager coordinates API authentication and user profile services.
/// It handles all state management and is the single entry point for UI operations.
@riverpod
class AppStateManager extends _$AppStateManager {
  final _logger = Logger('AppStateManager');
  late final UserService _userService;
  late final UserPrefs _userPrefs;

  /// Cooldown guard for [refreshUser] — prevents hammering the API when
  /// connectivity flickers rapidly.
  DateTime? _lastRefresh;

  /// Avoids overlapping cold-start [restoreSession] retries.
  bool _restoreSessionInFlight = false;

  static const _refreshCooldown = Duration(seconds: 10);

  /// Post-splash profile side-effects (timezone PATCH, device prefs) must not
  /// block [AppServiceStatus.ready] — a slow PATCH leaves the app on splash.
  static const _postRestoreTimeout = Duration(seconds: 15);

  /// Cap on the background capability probe (does not block splash).
  static const _startupProbeTimeout = Duration(seconds: 8);

  /// Delay model disk prefetch until after splash/login first paint.
  static const _splashPrefetchDelay = Duration(seconds: 2);

  /// Delay pref/avatar warm-up so it does not compete with BLE reconnect.
  static const _sessionCacheWarmDelay = Duration(seconds: 3);

  @override
  AppState build() {
    _logger.info('Initializing AppStateManager with default state');

    _userService = UserService();
    _userPrefs = UserPrefs();

    // Keep this provider alive across app lifetime to avoid disposal
    // while async startup analysis is in-flight.
    // ignore: unused_local_variable
    final keepAliveLink = ref.keepAlive();

    ref.onDispose(() {
      _logger.info('AppStateManager disposed');
    });

    // Listen for connectivity changes to retry validation when internet returns.
    ref.listen<bool>(isConnectedProvider, (previous, next) {
      if (previous != false || !next) {
        return;
      }
      if (state.isLoggedIn) {
        _logger.info('Connectivity restored, refreshing profile...');
        unawaited(refreshUser());
        return;
      }
      if (state.serviceStatus != AppServiceStatus.ready) {
        unawaited(_retryRestoreSessionIfTokensPresent());
      }
    });

    return const AppState();
  }

  // ==================== AUTHENTICATION METHODS ====================

  /// Cold-start session restore (splash only).
  ///
  /// 1. Gate on MMKV [AuthSessionStore.isLoggedIn], then secure refresh token
  /// 2. Hydrate lean identity from MMKV, then `GET /api/users/me/`
  /// 3. Router leaves splash when [AppServiceStatus.ready]
  ///
  /// Does not set [AppAuthStatus.authenticated] until profile is applied.
  Future<void> restoreSession() async {
    if (_restoreSessionInFlight) {
      _logger.fine('restoreSession already in flight — skipping');
      return;
    }
    _restoreSessionInFlight = true;
    _logger.info('Restoring session...');

    UserProfileDetail? cachedSeed;
    String? restoredUserId;

    try {
      // Probe runs in background; splash uses sync cache when available.
      // Awaiting it previously stalled splash up to ~8s on Android.
      unawaited(_runStartupCapabilityProbeInBackground());

      final connectivity = ref.read(connectivityMonitoringServiceProvider);
      await connectivity.whenInitialized;
      await connectivity.forceCheck();

      final tokenStorage = ref.read(secureTokenStorageProvider);

      // Explicit logout sets MMKV false before Keychain clear; never auto-restore
      // from orphan tokens when the session flag says logged out.
      if (!AuthSessionStore.isLoggedIn) {
        if (await tokenStorage.hasSession()) {
          _logger.warning(
            'Restore gated by MMKV logged-out flag — clearing orphan tokens',
          );
          await tokenStorage.clearTokens();
        }
        await CachedUserProfileStore.clear();
        await AuthSessionStore.markLoggedOut();
        _afterMmkvSessionLoggedOut();
        _scheduleDeferredModelPrefetch();
        _logger.info('No MMKV session — login required');
        state = state.copyWith(
          authStatus: AppAuthStatus.unauthenticated,
          userId: null,
          currentUser: null,
          serviceStatus: AppServiceStatus.ready,
        );
        return;
      }

      final hasToken = await tokenStorage.hasSession();
      if (!hasToken) {
        await CachedUserProfileStore.clear();
        await AuthSessionStore.markLoggedOut();
        _afterMmkvSessionLoggedOut();
        _scheduleDeferredModelPrefetch();
        _logger.info('No stored session — login required');
        state = state.copyWith(
          authStatus: AppAuthStatus.unauthenticated,
          userId: null,
          currentUser: null,
          serviceStatus: AppServiceStatus.ready,
        );
        return;
      }

      final userId = await tokenStorage.getUserId();
      if (userId == null || userId.isEmpty) {
        throw StateError('Session missing user id');
      }
      restoredUserId = userId;

      // Instant full profile from MMKV before network.
      final cachedProfile = CachedUserProfileStore.read();
      if (cachedProfile != null &&
          (cachedProfile.userId.isEmpty || cachedProfile.userId == userId)) {
        cachedSeed = cachedProfile.userId.isEmpty
            ? cachedProfile.copyWith(userId: userId)
            : cachedProfile;
        ref.read(profileProvider.notifier).setProfile(cachedSeed);
        if (ref.mounted) {
          state = state.copyWith(
            currentUser: noaUserFromProfile(cachedSeed, userId: userId),
            userId: userId,
          );
        }
        cachedSeed = await _withLocalOnboardingIfCompleted(cachedSeed, userId);
      }

      // Completed users must not wait on a slow GET — empty/default payloads
      // rewind the tutorial.
      if (cachedSeed != null && cachedSeed.isUserOnboarded) {
        await _completeSessionRestore(cachedSeed, userId);
        unawaited(_mergeNetworkProfileAfterCachedRestore(userId));
        return;
      }

      final detail = await ref
          .read(profileRepositoryProvider)
          .fetchCurrentUser(mergeWith: cachedSeed);
      final resolved =
          !userProfileDetailHasIdentity(detail) && cachedSeed != null
          ? cachedSeed
          : detail;
      await _completeSessionRestore(resolved, userId);
    } catch (e) {
      if (cachedSeed != null &&
          restoredUserId != null &&
          !_isSessionKillingRestoreFailure(e)) {
        _logger.warning(
          'Session restore using cached profile after failure: $e',
        );
        await _completeSessionRestore(cachedSeed, restoredUserId);
        return;
      }
      if (_isTransientRestoreFailure(e)) {
        _logger.warning('Session restore deferred (offline/transient): $e');
        // Keep MMKV-hydrated identity if present so settings can still show email.
        state = state.copyWith(serviceStatus: AppServiceStatus.notInitialized);
        return;
      }
      _logger.warning('Session restore failed: $e');
      await ref.read(secureTokenStorageProvider).clearTokens();
      await CachedUserProfileStore.clear();
      await AuthSessionStore.markLoggedOut();
      _afterMmkvSessionLoggedOut();
      state = state.copyWith(
        authStatus: AppAuthStatus.unauthenticated,
        userId: null,
        currentUser: null,
        serviceStatus: AppServiceStatus.ready,
      );
      return;
    } finally {
      _restoreSessionInFlight = false;
    }
  }

  /// Runs the Android capability probe without blocking splash.
  Future<void> _runStartupCapabilityProbeInBackground() async {
    try {
      await OnDeviceAiCapability.startupProbe().timeout(_startupProbeTimeout);
    } on TimeoutException {
      _logger.warning(
        'Startup capability probe still running after '
        '${_startupProbeTimeout.inSeconds}s — continuing without it',
      );
    } catch (e) {
      _logger.warning('Startup capability probe failed (non-fatal): $e');
    }
  }

  /// Starts model disk prefetch after first paint so splash/login stay snappy.
  void _scheduleDeferredModelPrefetch() {
    if (!ref.mounted) {
      return;
    }
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    unawaited(() async {
      await Future<void>.delayed(_splashPrefetchDelay);
      if (!ref.mounted) {
        return;
      }
      ref.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
    }());
  }

  /// Timezone PATCH, LiveKit/photo prefs, and cache warm-up after splash exits.
  Future<void> _runPostRestoreTasks(
    UserProfileDetail detail,
    String userId,
  ) async {
    try {
      await Future.wait([
        _applyDevicePrefsFromProfile(detail),
        TimezoneService.sync(ref.read, userId, profile: detail),
      ]).timeout(_postRestoreTimeout);
    } on TimeoutException {
      _logger.warning('Post-restore tasks timed out (non-fatal)');
    } catch (e) {
      _logger.warning('Post-restore tasks failed (non-fatal): $e');
    }
    await _warmSessionCachesNonFatal();
  }

  Future<void> _retryRestoreSessionIfTokensPresent() async {
    if (_restoreSessionInFlight) {
      return;
    }
    final hasToken = await ref.read(secureTokenStorageProvider).hasSession();
    if (!hasToken || state.isLoggedIn) {
      return;
    }
    _logger.info('Connectivity restored — retrying session restore');
    await restoreSession();
  }

  bool _isTransientRestoreFailure(Object error) {
    // Locked Keychain is not a logout — the splash watchdog retries.
    if (SecureTokenStorage.isKeychainUnavailable(error)) {
      return true;
    }
    if (error is ApiException) {
      if (error.type == ApiExceptionType.network ||
          error.type == ApiExceptionType.timeout) {
        return true;
      }
      if (error.type == ApiExceptionType.server &&
          error.message.contains('Incomplete user profile')) {
        return true;
      }
    }
    return false;
  }

  bool _isSessionKillingRestoreFailure(Object error) {
    if (error is ApiException) {
      return error.type == ApiExceptionType.auth ||
          error.type == ApiExceptionType.forbidden;
    }
    return error is StateError;
  }

  /// Treat locally completed tutorial as onboarded when the server PATCH lagged.
  Future<UserProfileDetail> _withLocalOnboardingIfCompleted(
    UserProfileDetail seed,
    String userId,
  ) async {
    if (seed.isUserOnboarded) {
      return seed;
    }
    final bundle = await OnboardingProgressLocalStore.loadBundle(userId);
    final local = tutorialStateFromLocalSlice(
      bundle.noaTutorial,
      hydrated: true,
      phase2ModelsEverReady: false,
    );
    if (local == null || !local.isFullyDone) {
      return seed;
    }
    final promoted = seed.copyWith(isUserOnboarded: true);
    if (ref.mounted) {
      ref.read(profileProvider.notifier).setProfile(promoted);
    }
    _logger.info(
      'Local tutorial already complete — not rewinding onboarding for $userId',
    );
    return promoted;
  }

  Future<void> _completeSessionRestore(
    UserProfileDetail detail,
    String userId,
  ) async {
    ref.read(profileProvider.notifier).setProfile(detail);
    ref.read(chatOverlayNotifierProvider.notifier).resetVisibility();
    ref
        .read(chatOverlayNotifierProvider.notifier)
        .applyGenesisStatusFromProfile(detail);

    await ProfilePrefsSync.applyProfileToUserPrefs(_userPrefs, detail);
    final user = noaUserFromProfile(detail, userId: userId);
    final hasAcceptedTerms = await _userPrefs.getUserAcceptedTerms();

    _scheduleDeferredModelPrefetch();

    if (!ref.mounted) {
      return;
    }

    state = state.copyWith(
      currentUser: user,
      userId: userId,
      hasAcceptedTerms: hasAcceptedTerms,
      notificationsEnabled: detail.notificationsEnabled,
      locationEnabled: detail.locationEnabled,
      gameMode: detail.gameMode,
      languageCode: _languageCodeFromProfile(detail),
      authStatus: detail.isUserOnboarded
          ? AppAuthStatus.authenticated
          : AppAuthStatus.onboarding,
      serviceStatus: AppServiceStatus.ready,
    );

    await AuthSessionStore.markLoggedIn(userId);
    _afterMmkvSessionLoggedIn();
    scheduleModelPrefetchIfNeeded(ref);
    if (ref.mounted) {
      unawaited(ref.read(pushTokenServiceProvider.notifier).syncPendingToken());
    }
    _logger.info('Session restored for $userId');

    unawaited(_runPostRestoreTasks(detail, userId));
  }

  Future<void> _mergeNetworkProfileAfterCachedRestore(String userId) async {
    if (!ref.mounted) {
      return;
    }
    try {
      final previous = ref.read(profileProvider).value;
      final detail = await ref
          .read(profileRepositoryProvider)
          .fetchCurrentUser(mergeWith: previous);
      if (!ref.mounted || !userProfileDetailHasIdentity(detail)) {
        return;
      }
      ref.read(profileProvider.notifier).setProfile(detail);
      await ProfilePrefsSync.applyProfileToUserPrefs(_userPrefs, detail);
      if (!ref.mounted) {
        return;
      }
      final merged = ref.read(profileProvider).value ?? detail;
      state = state.copyWith(
        currentUser: noaUserFromProfile(merged, userId: userId),
        notificationsEnabled: merged.notificationsEnabled,
        locationEnabled: merged.locationEnabled,
        gameMode: merged.gameMode,
        languageCode: _languageCodeFromProfile(merged),
        authStatus: merged.isUserOnboarded
            ? AppAuthStatus.authenticated
            : state.authStatus,
      );
    } catch (e) {
      _logger.warning(
        'Background profile merge after cached restore failed: $e',
      );
    }
  }

  /// MMKV session flag changed to logged-in — reset the session inbox rows.
  void _afterMmkvSessionLoggedIn() {
    ref.invalidate(notificationsListProvider);
    ref.invalidate(notificationsSessionHostProvider);
  }

  /// MMKV session flag cleared — drop pref/notification caches.
  void _afterMmkvSessionLoggedOut() {
    ref.read(prefCatalogProvider.notifier).clear();
    ref.invalidate(notificationsListProvider);
    ref.invalidate(notificationsSessionHostProvider);
  }

  void _deferAfterFrame(void Function() action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.mounted) {
        return;
      }
      action();
    });
  }

  Future<void> _waitForNextFrame() {
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      return Future<void>.value();
    }
    final completer = Completer<void>();
    binding.scheduleFrameCallback((_) => completer.complete());
    return completer.future;
  }

  /// Pref/avatar warm-up after auth succeeds — failures must not log the user out.
  Future<void> _warmSessionCachesNonFatal() async {
    if (!ref.mounted || !AuthSessionStore.isLoggedIn) {
      return;
    }
    scheduleModelPrefetchIfNeeded(ref);
    // Defer network warm-up so it does not race BLE reconnect / first home frame.
    await Future<void>.delayed(_sessionCacheWarmDelay);
    if (!ref.mounted || !AuthSessionStore.isLoggedIn) {
      return;
    }
    try {
      await warmPrefCatalog(ref);
      if (ref.mounted) {
        ref.read(cachedAvatarBytesProvider);
      }
    } catch (e) {
      _logger.warning('Session cache warm-up failed (non-fatal): $e');
    }
  }

  /// Sets the authentication loading state.
  void setAuthLoading(bool loading) {
    if (state.isAuthLoading == loading) return;
    _logger.info('Setting auth loading: $loading');
    state = state.copyWith(isAuthLoading: loading);
  }

  /// Sets or clears the current authentication error.
  void setAuthError(String? error) {
    if (state.authError == error) return;
    if (error != null) {
      _logger.warning('Setting auth error: $error');
    } else {
      _logger.info('Clearing auth error');
    }
    state = state.copyWith(authError: error);
  }

  /// Updates the authentication status with coordinated state changes.
  void updateAuthStatus({
    required AppAuthStatus status,
    String? userId,
    bool? hasAcceptedTerms,
  }) {
    if (state.authStatus == status &&
        (userId == null || state.userId == userId) &&
        (hasAcceptedTerms == null ||
            state.hasAcceptedTerms == hasAcceptedTerms)) {
      return;
    }

    _logger.info(
      'Updating auth status: $status'
      '${userId != null ? ', userId: $userId' : ''}'
      '${hasAcceptedTerms != null ? ', terms: $hasAcceptedTerms' : ''}',
    );

    state = state.copyWith(
      authStatus: status,
      userId: userId ?? state.userId,
      hasAcceptedTerms: hasAcceptedTerms ?? state.hasAcceptedTerms,
      authError: status == AppAuthStatus.authenticated ? null : state.authError,
    );
  }

  /// Login by loading user data.
  ///
  /// Called from the login screen AFTER successful authentication.
  Future<void> login({AuthResult? authResult}) async {
    _logger.info('Processing login after authentication');

    try {
      setAuthLoading(true);

      if (authResult == null) {
        throw StateError('login() requires AuthResult from API auth');
      }
      await _loginFromApiProfile(authResult);

      setAuthLoading(false);
      _logger.info('Login completed successfully');
    } catch (e, stackTrace) {
      _logger.severe('Login failed: $e', e, stackTrace);
      setAuthError('Login failed: $e');
      updateAuthStatus(status: AppAuthStatus.unauthenticated);
      state = state.copyWith(serviceStatus: AppServiceStatus.ready);
      setAuthLoading(false);
      rethrow;
    }
  }

  /// Maps an [AuthResult] profile map to [NoaUser] and sets app state.
  Future<void> _loginFromApiProfile(AuthResult authResult) async {
    var profile = authResult.user;
    final userId = authResult.userId;

    _logger.info('Loading user data from API auth result...');

    // Account switch belt-and-suspenders: drop prior user's image bytes.
    final previousUserId = state.userId;
    if (previousUserId != null &&
        previousUserId.isNotEmpty &&
        previousUserId != userId) {
      unawaited(CachedAvatarBytes.clearDiskCache());
      unawaited(CachedHappyBurstAvatarBytes.clearDiskCache());
      unawaited(clearSessionImageCaches());
    }

    ref.read(profileProvider.notifier).setProfile(profile);

    _logger.info('Refreshing profile from /users/me/ after login...');
    try {
      profile = await ref.read(profileProvider.notifier).reload();
    } catch (e) {
      _logger.warning('Profile fetch failed, using login response: $e');
    }

    final onboardingCompleted = profile.isUserOnboarded;

    // Run independent local-persistence tasks in parallel.
    await Future.wait([
      if (onboardingCompleted) _userPrefs.saveHasCompletedOnboarding(true),
      _userPrefs.saveCachedUserId(userId),
      ProfilePrefsSync.applyProfileToUserPrefs(_userPrefs, profile),
    ]);

    final user = noaUserFromProfile(profile, userId: userId);
    final hasAcceptedTerms = await _userPrefs.getUserAcceptedTerms();

    final finalAuthStatus = onboardingCompleted
        ? AppAuthStatus.authenticated
        : AppAuthStatus.onboarding;

    if (!ref.mounted) return;

    state = state.copyWith(
      authStatus: finalAuthStatus,
      currentUser: user,
      userId: userId,
      hasAcceptedTerms: hasAcceptedTerms,
      notificationsEnabled: profile.notificationsEnabled,
      locationEnabled: profile.locationEnabled,
      gameMode: profile.gameMode,
      languageCode: _languageCodeFromProfile(profile),
      serviceStatus: AppServiceStatus.ready,
    );

    await AuthSessionStore.markLoggedIn(userId);
    _afterMmkvSessionLoggedIn();
    scheduleModelPrefetchIfNeeded(ref);

    await syncUserFromProfile(profile, userId);

    // Best-effort; must not abort an otherwise successful login.
    try {
      await TimezoneService.sync(ref.read, userId, profile: profile);
    } catch (e) {
      _logger.warning('Post-login timezone sync failed (non-fatal): $e');
    }

    _logger.info('API profile loaded, authStatus=$finalAuthStatus');

    unawaited(_warmSessionCachesNonFatal());
  }

  /// Logs out the current user immediately and runs cleanup in the background.
  ///
  /// Local session kill (MMKV + Keychain + identity cache) is awaited before
  /// redirect so logout is not network-dependent. Remote teardown runs in
  /// [_runLogoutCleanup].
  Future<void> logout() async {
    _logger.info('Logging out user: ${state.userId}');
    // Before any await: the next account can be in (and open a profile
    // card) before the background cleanup below gets this far.
    ProfileDetailCache.clear();

    // Allow a future login / replace cycle to force-logout again.
    try {
      ref.read(accessTokenRefresherProvider).clearAuthExpiredLatch();
    } catch (e) {
      _logger.fine('Auth expiry latch clear on logout failed: $e');
    }

    // Snapshot before clearing state — used by _runLogoutCleanup race guard.
    final loggedOutUserId = state.userId;
    // The server logout drops this token for this account; the next login
    // must register it again (see releaseTokenForLogout).
    final fcmToken = _releaseFcmTokenForLogout();

    // Snapshot both tokens before Keychain clear: the server logout runs in
    // the background with this account's own tokens, never whatever session
    // is stored by then (the next account may already be signed in).
    String? refreshToken;
    String? accessToken;
    try {
      final storage = ref.read(secureTokenStorageProvider);
      refreshToken = await storage.getRefreshToken();
      accessToken = await storage.getAccessToken();
    } catch (e) {
      _logger.fine('Token snapshot on logout failed: $e');
    }

    // Local session kill — network-independent, awaited before redirect.
    await AuthSessionStore.markLoggedOut();
    try {
      await ref.read(secureTokenStorageProvider).clearTokens();
    } catch (e, st) {
      _logger.warning('Secure token clear failed on logout: $e', e, st);
    }
    try {
      await CachedUserProfileStore.clear();
    } catch (e, st) {
      _logger.warning('User profile cache clear failed on logout: $e', e, st);
    }
    // Per-user MMKV (consent, onboarding flags, prefs) must die before the
    // redirect: a fast User B login during background cleanup would otherwise
    // inherit User A's consent state.
    try {
      await _userPrefs.clear();
    } catch (e, st) {
      _logger.warning('UserPrefs clear failed on logout: $e', e, st);
    }
    // Friend request-id → user-id index is global storage, not a UserPrefs
    // key: a stale hit on the next account would write a relationship
    // override for the previous account's friend.
    unawaited(AppStorage.instance.delete(StorageKeys.friendRequestIdIndex));
    // The pending evolution question is one global record, not per user:
    // left behind, User B would see User A's "Hey, lets talk" / "Evolving…".
    try {
      await ref.read(evolutionPendingStoreProvider).clear();
    } catch (e, st) {
      _logger.warning('Evolution pending clear failed on logout: $e', e, st);
    }
    // Mini-app API keys and tokens are keyed by program, not by account:
    // they must not stay on a phone the next account uses.
    await MiniAppNodeSecrets.deleteAll();
    if (ref.mounted) {
      ref.read(userInfoProvider.notifier).clear();
    }

    if (ref.mounted) {
      _deferAfterFrame(_afterMmkvSessionLoggedOut);
    }

    // Logout is tapped inside the Settings sheet, and its open flag outlives
    // the shell: User B landed with Settings already open (and the "Open
    // Settings" lesson counted as done). Drop it without the close animation.
    if (ref.mounted) {
      ref.read(settingsOverlayOpenProvider.notifier).set(false);
    }

    // STEP 1: Redirect immediately after local session is dead.
    state = state.copyWith(
      authStatus: AppAuthStatus.unauthenticated,
      userId: null,
      currentUser: null,
      hasAcceptedTerms: false,
      isAuthLoading: false,
      authError: null,
    );

    unawaited(
      _runLogoutCleanup(
        loggedOutUserId,
        fcmToken: fcmToken,
        refreshToken: refreshToken,
        accessToken: accessToken,
      ),
    );
  }

  String? _releaseFcmTokenForLogout() {
    if (!ref.mounted) {
      return null;
    }
    try {
      return ref.read(fcmServiceProvider.notifier).releaseTokenForLogout();
    } catch (e) {
      _logger.fine('FCM token release on logout failed: $e');
      return null;
    }
  }

  /// Performs all post-logout cleanup in the correct order.
  /// Runs entirely in the background after the UI has already redirected.
  ///
  /// [loggedOutUserId] — snapshot of the userId that was logged out.
  /// User A disk/image caches always clear; provider invalidation is skipped
  /// only if User B already logged in.
  Future<void> _runLogoutCleanup(
    String? loggedOutUserId, {
    String? fcmToken,
    String? refreshToken,
    String? accessToken,
  }) async {
    Future<void> safeRun(String label, Future<void> Function() task) async {
      try {
        await task();
        _logger.fine('$label completed');
      } catch (e, st) {
        _logger.fine('$label failed: $e', e, st);
      }
    }

    // STEP 2: Hide overlays + stop LiveKit before provider invalidation.
    await safeRun('Overlay cleanup', () async {
      if (!ref.mounted) return;
      final controllers = ref.read(overlayControllersProvider);
      if (controllers.overlayController.isShowing) {
        controllers.overlayController.hide();
      }
      if (controllers.modalController.isShowing) {
        controllers.modalController.hide();
      }
    });

    await safeRun('Session teardown', () async {
      if (!ref.mounted) {
        _logger.info('Session teardown skipped — provider unmounted');
        return;
      }
      _logger.info('Session teardown: stopping LiveKit and releasing BLE');
      await ref
          .read(bluetoothControllerProvider.notifier)
          .releaseSessionOnLogout();
    });

    await safeRun('Session teardown UI', () async {
      if (!ref.mounted) {
        return;
      }
      sessionTeardownUiOnLogout(ref);
      ref.invalidate(glasslessModeNotifierProvider);
      // Their prefs are cleared on logout; drop the cached slider values so
      // the next account does not see (or send) the previous one's.
      ref.invalidate(ttsSpeedProvider);
      ref.invalidate(haloVolumeProvider);
    });

    // STEP 3: Disconnect realtime before invalidation. The FCM token is
    // dropped server-side by the logout call in STEP 4.
    await safeRun('Realtime disconnect', () async {
      if (!ref.mounted) {
        return;
      }
      await ref.read(realtimeConnectionServiceProvider.notifier).disconnect();
      ref.read(appMessageDeduperProvider).reset();
      ref.read(gameAsyncCoordinatorProvider.notifier).cancelAll();
      ref.read(programNodeExecutionCoordinatorProvider).cancelAll();
    });

    final userBAlreadyIn =
        state.userId != null && state.userId != loggedOutUserId;

    if (userBAlreadyIn) {
      _logger.warning(
        'User B (${state.userId}) logged in before cleanup for '
        '$loggedOutUserId completed — still invalidating user scope so B '
        'cannot inherit A providers (they rebuild from B-scoped sources).',
      );
    }

    // Invalidate providers — always, including on A→B switch. Runs before
    // the server logout (no timeout, snapshotted tokens, needs none of these
    // providers): until it runs, a fast User B login read A's consent,
    // enrolled latch and Genesis chat.
    // Every registered provider rebuilds from current-session sources
    // (auth token / MMKV identity), so this is safe when User B is already in.
    await safeRun('User scope invalidation', () async {
      if (!ref.mounted) {
        return;
      }
      // Saved profile-card reads describe players as User A saw them. First,
      // so a store clear that throws below cannot skip it.
      ProfileDetailCache.clear();
      // Map presence must be empty BEFORE mapPresenceProvider rebuilds below:
      // it re-reads this cache on build, so clearing it later left User A's
      // nearby users, NPCs and challenge (!) bubbles on User B's map.
      await MapPresenceStore.clearAll();
      // Same for saved friend states: friendRelationshipOverridesProvider
      // re-reads them on rebuild, so they must go before invalidation.
      await FriendRelationshipStore.clearAll();
      // GLiNEREL Later mode holds note text on disk: User B must never send
      // User A's lines.
      await NoteNlpLaterQueue.clearAll();
      if (ref.mounted) {
        if (ref.exists(capturedSpeechPublisherProvider)) {
          ref.read(capturedSpeechPublisherProvider).clearPendingForLogout();
        }
        if (ref.exists(glinerelConversingProbeProvider)) {
          ref.read(glinerelConversingProbeProvider).clearForLogout();
        }
      }
      await _waitForNextFrame();
      if (!ref.mounted) {
        return;
      }
      invalidateUserScope(ref);
      ref.invalidate(chatOverlayNotifierProvider);
      ref.invalidate(cachedAvatarBytesProvider);
      ref.invalidate(cachedHappyBurstAvatarBytesProvider);
      ref.invalidate(currentUserAvatarNotifierProvider);
      ref.read(hatchingStateProvider.notifier).reset();
    });

    // STEP 4: Best-effort server logout with the snapshotted tokens (local
    // tokens are already cleared). Also removes this phone's FCM token and
    // device from the logged-out account.
    await safeRun('JWT logout', () async {
      await _revokeServerSession(
        fcmToken: fcmToken,
        refreshToken: refreshToken,
        accessToken: accessToken,
      );
    });

    // Always wipe User A disk / image caches (never leave avatar for User B).
    await Future.wait([
      safeRun(
        'Avatar disk cache clear',
        () => CachedAvatarBytes.clearDiskCache(),
      ),
      safeRun(
        'Happy-burst avatar disk cache clear',
        () => CachedHappyBurstAvatarBytes.clearDiskCache(),
      ),
      safeRun('Program disk cache clear', ProgramStorage.clearDiskCache),
      safeRun('Session image caches clear', clearSessionImageCaches),
      if (loggedOutUserId != null && loggedOutUserId.isNotEmpty)
        safeRun(
          'Onboarding progress clear',
          () => OnboardingProgressLocalStore.clearForUser(loggedOutUserId),
        ),
      // Per-user MMKV (UserPrefs, profile cache) is cleared synchronously in
      // logout() before the redirect — never here, where a fast User B login
      // would race and get their fresh data wiped.
    ]);

    _logger.info('Background logout cleanup completed');
  }

  /// Delete account permanently.
  Future<void> deleteAccount() async {
    if (state.userId == null) {
      _logger.warning('Cannot delete account: no user ID');
      return;
    }

    _logger.info('Deleting account for user: ${state.userId}');
    final deletedUserId = state.userId!;

    final profileRepo = ref.read(profileRepositoryProvider);
    await profileRepo.deleteAccount();
    // Server drops the account's devices; the next login must re-register.
    _releaseFcmTokenForLogout();

    await AuthSessionStore.markLoggedOut();
    try {
      await ref.read(secureTokenStorageProvider).clearTokens();
    } catch (e, st) {
      _logger.warning('Secure token clear failed on delete: $e', e, st);
    }
    try {
      await CachedUserProfileStore.clear();
    } catch (e, st) {
      _logger.warning('User profile cache clear failed on delete: $e', e, st);
    }
    try {
      await _userPrefs.clear();
    } catch (e, st) {
      _logger.warning('UserPrefs clear failed on delete: $e', e, st);
    }
    try {
      await ref.read(evolutionPendingStoreProvider).clear();
    } catch (e, st) {
      _logger.warning('Evolution pending clear failed on delete: $e', e, st);
    }
    await MiniAppNodeSecrets.deleteAll();
    // Voiceprints are kept across logout (per user) but not past deletion.
    try {
      await SpeakerIdService(userId: deletedUserId)
          .clearEnrollment(allRoutes: true);
    } catch (e, st) {
      _logger.warning('Voice profile clear failed on delete: $e', e, st);
    }

    state = state.copyWith(
      authStatus: AppAuthStatus.unauthenticated,
      userId: null,
      currentUser: null,
      hasAcceptedTerms: false,
      isAuthLoading: false,
      authError: null,
    );
    // Account is deleted server-side so no re-login race is possible.
    unawaited(_runLogoutCleanup(null));
  }

  /// Refresh user data from `GET /api/users/me/` and sync local prefs.
  ///
  /// Skips the call if invoked within [_refreshCooldown] of the last refresh,
  /// preventing API hammering on rapid connectivity changes.
  Future<void> refreshUser({String? userId}) async {
    final targetUserId = userId ?? state.userId;
    if (targetUserId == null) {
      _logger.warning('Cannot refresh user: no user ID');
      return;
    }

    final now = DateTime.now();
    if (_lastRefresh != null &&
        now.difference(_lastRefresh!) < _refreshCooldown) {
      _logger.fine('refreshUser skipped — within cooldown window');
      return;
    }
    _lastRefresh = now;

    _logger.info('Refreshing user data from profile API...');

    try {
      final detail = await ref.read(profileProvider.notifier).reload();

      await ProfilePrefsSync.applyProfileToUserPrefs(_userPrefs, detail);

      final user = noaUserFromProfile(detail, userId: targetUserId);
      final hasAcceptedTerms = await _userPrefs.getUserAcceptedTerms();

      state = state.copyWith(
        currentUser: user,
        userId: targetUserId,
        hasAcceptedTerms: hasAcceptedTerms,
        authStatus:
            detail.isUserOnboarded ||
                state.authStatus == AppAuthStatus.authenticated
            ? AppAuthStatus.authenticated
            : AppAuthStatus.onboarding,
      );

      _logger.info('User data refreshed successfully');
    } catch (e) {
      _logger.severe('Failed to refresh user data: $e');
      state = state.copyWith(globalError: 'Failed to refresh user data: $e');
    }
  }

  // ==================== NAVIGATION METHODS ====================

  void navigateToTab(int index) {
    if (state.navigationIndex == index) return;
    _logger.info('Navigating to tab: $index');
    state = state.copyWith(navigationIndex: index, isNavigating: false);
  }

  void updateRoute(String route) {
    if (state.currentRoute == route) return;
    _logger.info('Updating route: $route');
    state = state.copyWith(currentRoute: route, isNavigating: false);
  }

  void setNavigationLoading(bool loading) {
    if (state.isNavigating == loading) return;
    state = state.copyWith(isNavigating: loading);
  }

  // ==================== BLUETOOTH METHODS ====================

  void updateBluetoothStatus({
    required AppBluetoothStatus status,
    String? deviceName,
    double? uploadProgress,
  }) {
    if (state.bluetoothStatus == status &&
        (deviceName == null || state.connectedDeviceName == deviceName) &&
        (uploadProgress == null || state.uploadProgress == uploadProgress)) {
      return;
    }

    _logger.info(
      'Updating Bluetooth status: $status'
      '${deviceName != null ? ', device: $deviceName' : ''}'
      '${uploadProgress != null ? ', progress: ${(uploadProgress * 100).toInt()}%' : ''}',
    );

    state = state.copyWith(
      bluetoothStatus: status,
      connectedDeviceName: deviceName,
      uploadProgress: uploadProgress ?? 0.0,
    );
  }

  void setBluetoothAvailable(bool available) {
    if (state.isBluetoothAvailable == available) return;
    _logger.info('Setting Bluetooth available: $available');
    state = state.copyWith(isBluetoothAvailable: available);
  }

  // ==================== SERVICE MANAGEMENT METHODS ====================

  void startServiceInitialization() {
    if (state.serviceStatus == AppServiceStatus.initializing) return;
    _logger.info('Starting service initialization');
    state = state.copyWith(
      serviceStatus: AppServiceStatus.initializing,
      initializedServices: const [],
      pendingServices: const [],
    );
  }

  void markServiceInitialized(String serviceName) {
    if (state.initializedServices.contains(serviceName)) return;
    _logger.info('Marking service as initialized: $serviceName');
    state = state.copyWith(
      initializedServices: [...state.initializedServices, serviceName],
      pendingServices: state.pendingServices
          .where((s) => s != serviceName)
          .toList(),
    );
  }

  void markServicePending(String serviceName) {
    if (state.pendingServices.contains(serviceName)) return;
    _logger.info('Marking service as pending: $serviceName');
    state = state.copyWith(
      pendingServices: [...state.pendingServices, serviceName],
    );
  }

  void completeServiceInitialization() {
    if (state.serviceStatus == AppServiceStatus.ready) return;
    final pendingCount = state.pendingServices.length;
    if (pendingCount > 0) {
      _logger.warning(
        'Completing initialization with $pendingCount pending services',
      );
    } else {
      _logger.info('Completing service initialization');
    }
    state = state.copyWith(
      serviceStatus: AppServiceStatus.ready,
      pendingServices: const [],
    );
  }

  // ==================== CONFIGURATION METHODS ====================

  Future<void> setNotificationsEnabled(bool enabled) async {
    if (state.notificationsEnabled == enabled) return;
    _logger.info('Setting notifications enabled: $enabled');
    state = state.copyWith(notificationsEnabled: enabled);
    await _updateProfileField({'notificationsEnabled': enabled});
  }

  Future<void> setLocationEnabled(bool enabled) async {
    if (state.locationEnabled == enabled) {
      return;
    }
    _logger.info('Setting friend location visibility: $enabled');
    state = state.copyWith(locationEnabled: enabled);
    await _updateProfileField({'locationEnabled': enabled});
  }

  Future<void> setGameMode(bool enabled) async {
    if (state.gameMode == enabled) {
      return;
    }
    _logger.info('Setting game mode: $enabled');
    state = state.copyWith(gameMode: enabled);
    await _updateProfileField({'gameMode': enabled});
  }

  Future<void> syncAudioOutputRouteToProfile(String route) async {
    await _updateProfileField({'audioOutputRoute': route});
  }

  Future<void> patchProfileFields(Map<String, dynamic> updates) async {
    await _updateProfileField(updates);
  }

  void updateLanguage(String languageCode) {
    if (state.languageCode == languageCode) return;
    _logger.info('Updating language: $languageCode');
    state = state.copyWith(languageCode: languageCode);
  }

  // ==================== PREFERENCE SYNC METHODS ====================

  Future<void> updateLanguageCode(String languageCode) async {
    if (state.currentUser == null || state.userId == null) {
      _logger.warning('Cannot update language: no current user');
      return;
    }

    _logger.info('Updating language code to: $languageCode');

    // Optimistic local update.
    state = state.copyWith(
      currentUser: state.currentUser!.copyWith(
        languageCode: languageCode,
        hasPendingChanges: true,
      ),
    );

    // Persist locally and remotely in parallel.
    await Future.wait([
      _userService.saveLanguageCode(languageCode),
      _updateProfileField({'languageCode': languageCode}),
    ]);

    // A live classic session switches in place. Otherwise (no session,
    // realtime assistant, older agent, or a language the cloud rejects)
    // reconnect so the session starts from the saved language.
    final result = await ref
        .read(agentRpcClientProvider.notifier)
        .setLanguage(languageCode);
    if (AgentRpcClient.isSetLanguageOk(result)) {
      _logger.info('Language switched in session: $result');
      return;
    }
    await ref
        .read(liveKitControllerProvider.notifier)
        .reconnectForProfilePrefsChange();
  }

  Future<void> updateVoice(String voice) async {
    if (state.currentUser == null || state.userId == null) {
      _logger.warning('Cannot update voice: no current user');
      return;
    }

    _logger.info('Updating voice to: $voice');

    // Optimistic local update.
    state = state.copyWith(
      currentUser: state.currentUser!.copyWith(
        voice: voice,
        hasPendingChanges: true,
      ),
    );

    // Persist locally and remotely in parallel.
    await Future.wait([
      _userService.saveVoice(voice),
      _updateProfileField({'voice': voice}),
    ]);

    await ref
        .read(liveKitControllerProvider.notifier)
        .reconnectForProfilePrefsChange();
  }

  Future<void> updateTermsAcceptance(bool accepted) async {
    _logger.info('Updating terms acceptance to: $accepted');

    state = state.copyWith(
      hasAcceptedTerms: accepted,
      currentUser: state.currentUser?.copyWith(hasPendingChanges: true),
    );
    await _userPrefs.saveUserAcceptedTerms(accepted);
  }

  Future<void> updateUserPreferences({
    String? tunePrompt,
    int? tuneTemperature,
    int? tuneLength,
    bool? textToSpeech,
    bool? promptless,
    bool? customServer,
    String? apiEndpoint,
    String? apiHeader,
    String? apiToken,
  }) async {
    if (state.currentUser == null || state.userId == null) return;

    _logger.info('Updating user preferences');

    final updates = <String, dynamic>{
      'tunePrompt': ?tunePrompt,
      'tuneTemperature': ?tuneTemperature,
      'tuneLength': ?tuneLength,
      'textToSpeech': ?textToSpeech,
      'promptless': ?promptless,
      'customServer': ?customServer,
      'apiEndpoint': ?apiEndpoint,
      'apiHeader': ?apiHeader,
      'apiToken': ?apiToken,
    };

    state = state.copyWith(
      currentUser: state.currentUser!.copyWith(
        tunePrompt: tunePrompt ?? state.currentUser!.tunePrompt,
        tuneTemperature: tuneTemperature ?? state.currentUser!.tuneTemperature,
        tuneLength: tuneLength ?? state.currentUser!.tuneLength,
        textToSpeech: textToSpeech ?? state.currentUser!.textToSpeech,
        promptless: promptless ?? state.currentUser!.promptless,
        customServer: customServer ?? state.currentUser!.customServer,
        apiEndpoint: apiEndpoint ?? state.currentUser!.apiEndpoint,
        apiHeader: apiHeader ?? state.currentUser!.apiHeader,
        apiToken: apiToken ?? state.currentUser!.apiToken,
        hasPendingChanges: true,
      ),
    );

    // Persist locally and remotely in parallel.
    await Future.wait([
      _userService.saveLocalPreferences(updates),
      _updateProfileField(updates),
    ]);
  }

  Future<void> setPairedDevice(String deviceId) async {
    _logger.info('Setting paired device: $deviceId');
    await _userService.setPairedDevice(deviceId);

    if (state.userId != null) {
      final profileManager = ref.read(profileManagerProvider.notifier);
      await profileManager.registerDevice(state.userId!, deviceId);
    }
  }

  Future<List<DeviceHistory>> getDeviceHistory() async {
    return await _userService.getDeviceHistory();
  }

  Future<void> unregisterDeviceId(String deviceId) async {
    if (state.userId == null) {
      _logger.warning('Cannot unregister device: no user ID');
      return;
    }
    _logger.info('Unregistering device: $deviceId');
    final profileManager = ref.read(profileManagerProvider.notifier);
    await profileManager.unregisterDevice(state.userId!, deviceId);
  }

  /// PATCH `/api/users/me/` and refresh cached profile.
  Future<void> _updateProfileField(Map<String, dynamic> updates) async {
    if (state.userId == null) return;
    try {
      final profileManager = ref.read(profileManagerProvider.notifier);
      await profileManager.updateProfile(state.userId!, updates);
      _logger.fine('Updated profile fields: ${updates.keys.join(", ")}');
    } catch (e) {
      _logger.warning('Failed to update profile: $e');
    }
  }

  /// Applies `GET /api/users/me/` to [AppState.currentUser] and local prefs.
  Future<void> syncUserFromProfile(
    UserProfileDetail detail,
    String? userId,
  ) async {
    if (userId == null || userId.isEmpty || !ref.mounted) return;

    try {
      await ProfilePrefsSync.applyProfileToUserPrefs(_userPrefs, detail);

      final user = noaUserFromProfile(detail, userId: userId);
      final hasAcceptedTerms = await _userPrefs.getUserAcceptedTerms();

      if (!ref.mounted) return;

      state = state.copyWith(
        currentUser: user,
        userId: userId,
        hasAcceptedTerms: hasAcceptedTerms,
        notificationsEnabled: detail.notificationsEnabled,
        locationEnabled: detail.locationEnabled,
        gameMode: detail.gameMode,
        languageCode: _languageCodeFromProfile(detail),
        authStatus:
            detail.isUserOnboarded ||
                state.authStatus == AppAuthStatus.authenticated
            ? AppAuthStatus.authenticated
            : AppAuthStatus.onboarding,
      );

      await _applyDevicePrefsFromProfile(detail);
    } catch (e) {
      _logger.warning('Failed to hydrate profile from API: $e');
    }
  }

  String _languageCodeFromProfile(UserProfileDetail profile) {
    final code = profile.resolvedLanguageCode;
    if (code.isEmpty) return state.languageCode;
    return code.length >= 2 ? code.substring(0, 2) : code;
  }

  Future<void> _applyDevicePrefsFromProfile(UserProfileDetail profile) async {
    if (!ref.mounted) return;

    ref.invalidate(audioOutputProvider);

    ref
        .read(liveKitControllerProvider.notifier)
        .updatePhotoSettings(
          enabled: profile.photoCapture,
          persistToServer: false,
        );
  }

  // ==================== SYSTEM METHODS ====================

  void setNetworkConnection(bool connected) {
    if (state.hasNetworkConnection == connected) return;
    _logger.info('Setting network connection: $connected');
    state = state.copyWith(hasNetworkConnection: connected);
  }

  void setForegroundStatus(bool isForeground) {
    if (state.isForeground == isForeground) return;
    _logger.info('Setting foreground status: $isForeground');
    state = state.copyWith(isForeground: isForeground);
  }

  void setGlobalError(String? error) {
    if (state.globalError == error) return;
    if (error != null) {
      _logger.warning('Setting global error: $error');
    } else {
      _logger.info('Clearing global error');
    }
    state = state.copyWith(globalError: error);
  }

  void setFieldErrors(Map<String, String> errors) {
    _logger.info('Setting field errors: ${errors.keys.toList()}');
    state = state.copyWith(fieldErrors: errors);
  }

  void resetToDefaults() {
    _logger.info('Resetting app state to defaults');
    state = const AppState();
  }

  // ==================== DEBUG AND UTILITY METHODS ====================

  String getDebugSummary() => state.debugSummary;

  void validateState() {
    final issues = <String>[];

    if (state.authStatus == AppAuthStatus.authenticated &&
        state.userId == null) {
      issues.add('Authenticated state without user ID');
    }
    if (state.bluetoothStatus == AppBluetoothStatus.connected &&
        state.connectedDeviceName == null) {
      issues.add('Connected Bluetooth state without device name');
    }
    if (state.serviceStatus == AppServiceStatus.ready &&
        state.initializedServices.isEmpty) {
      issues.add('Ready service status without any initialized services');
    }
    if (state.uploadProgress > 0 &&
        state.uploadProgress < 1.0 &&
        state.bluetoothStatus != AppBluetoothStatus.uploading) {
      issues.add('Upload progress set without uploading status');
    }

    if (issues.isNotEmpty) {
      _logger.warning('State validation issues: ${issues.join(', ')}');
    } else {
      _logger.fine('State validation passed');
    }
  }

  void logState({Level level = Level.INFO}) {
    _logger.log(level, 'Current state: ${getDebugSummary()}');
  }

  // ==================== ONBOARDING & PERMISSION METHODS ====================

  // ignore: unused_element
  Future<bool> _hasRequiredPermissions() async {
    try {
      final permissionChecker = PermissionChecker();
      final results = await permissionChecker.checkAllPermissions();
      final allGranted = results.values.every(
        (result) => !result.isRequired || result.isFullyEnabled,
      );
      _logger.fine(
        'Required permissions check: ${allGranted ? "all granted" : "some missing"}',
      );
      return allGranted;
    } catch (e) {
      _logger.warning('Failed to check permissions: $e');
      return false;
    }
  }

  // ==================== STARTUP ANALYSIS METHODS ====================

  /// Check Bluetooth permissions across platforms.
  /// Uses [DeviceInfoPlugin] for accurate Android SDK detection.
  Future<bool> checkBluetoothPermissions() async {
    try {
      if (Platform.isIOS) {
        return (await Permission.bluetooth.status).isGranted;
      }

      final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;

      // Android 12 = SDK 31
      if (sdkInt >= 31) {
        final results = await Future.wait([
          Permission.bluetoothConnect.status,
          Permission.bluetoothScan.status,
        ]);
        return results.every((s) => s.isGranted);
      } else {
        return (await Permission.locationWhenInUse.status).isGranted;
      }
    } catch (error) {
      _logger.warning('Error checking Bluetooth permissions: $error');
      return false;
    }
  }

  Future<bool> checkNotificationPermissions() async {
    try {
      return (await Permission.notification.status).isGranted;
    } catch (error) {
      _logger.warning('Error checking notification permissions: $error');
      return false;
    }
  }

  Future<bool> checkLocationPermissions() async {
    try {
      return (await Permission.locationWhenInUse.status).isGranted;
    } catch (error) {
      _logger.warning('Error checking location permissions: $error');
      return false;
    }
  }

  /// Initialize services based on calculated strategy.
  Future<void> initializeServices({
    ServiceInitializationStrategy? strategy,
  }) async {
    final log = Logger('AppStateManager.Startup');
    strategy ??= _calculateCurrentStrategy();

    log.info(
      'Initializing services with strategy: $strategy — ${_getStrategyReason(strategy)}',
    );

    state = state.copyWith(
      startupInitializedServices: [],
      startupDeferredServices: [],
      startupFailedServices: [],
      startupServiceErrors: {},
    );

    try {
      switch (strategy) {
        case ServiceInitializationStrategy.minimalInitialization:
          log.info('Minimal initialization - no services started');
          break;

        case ServiceInitializationStrategy.bluetoothOnly:
          await _initializeBluetoothServices();
          await _initializeRestorationServices();
          break;

        case ServiceInitializationStrategy.authenticatedUser:
          await _initializeBluetoothServices();
          if (state.notificationsEnabled) {
            await _initializeForegroundService();
          }
          await _initializeRestorationServices();
          break;

        case ServiceInitializationStrategy.fullInitialization:
          // Bluetooth, location, and foreground are independent — run together.
          await Future.wait([
            _initializeBluetoothServices(),
            _initializeLocationServices(),
            if (state.notificationsEnabled) _initializeForegroundService(),
          ]);
          // Restoration must run after the above.
          await _initializeRestorationServices();
          break;
      }

      state = state.copyWith(
        serviceStatus: AppServiceStatus.ready,
        startupServicesReady: true,
        hasCompletedStartup: true,
        startupFailedServices: const [],
      );

      log.info('Service initialization completed');
    } catch (error) {
      log.severe('Critical error during service initialization: $error');
      state = state.copyWith(
        serviceStatus: AppServiceStatus.error,
        globalError: 'Service initialization failed: $error',
        startupFailedServices: ['initialization'],
        startupServiceErrors: {'initialization': error.toString()},
      );
      rethrow;
    }
  }

  // ==================== PRIVATE HELPER METHODS ====================

  ServiceInitializationStrategy _calculateServiceStrategy({
    required bool isAuthenticated,
    required bool hasPairedDevice,
    required bool hasAcceptedTerms,
    required bool hasPermissions,
    required bool hasSavedDeviceState,
  }) {
    if (isAuthenticated &&
        hasPairedDevice &&
        hasAcceptedTerms &&
        hasPermissions) {
      return ServiceInitializationStrategy.fullInitialization;
    }
    if (isAuthenticated && hasAcceptedTerms && hasPermissions) {
      return ServiceInitializationStrategy.authenticatedUser;
    }
    if (hasPairedDevice && (hasSavedDeviceState || hasPermissions)) {
      return ServiceInitializationStrategy.bluetoothOnly;
    }
    return ServiceInitializationStrategy.minimalInitialization;
  }

  String _getStrategyReason(ServiceInitializationStrategy strategy) {
    switch (strategy) {
      case ServiceInitializationStrategy.fullInitialization:
        return 'Fully set up user - all services initialized';
      case ServiceInitializationStrategy.bluetoothOnly:
        return 'Previously paired device - Bluetooth and restoration only';
      case ServiceInitializationStrategy.authenticatedUser:
        return 'Authenticated without device - Bluetooth and conditional services';
      case ServiceInitializationStrategy.minimalInitialization:
        return 'New or logged out user - minimal startup';
    }
  }

  ServiceInitializationStrategy _calculateCurrentStrategy() {
    // TODO: Replace userId-presence check with real paired-device storage lookup.
    // TODO: Add hasSavedDeviceState to AppState.
    // TODO: Add location permission to hasPermissions check.
    return _calculateServiceStrategy(
      isAuthenticated: state.isLoggedIn,
      hasPairedDevice: state.userId != null,
      hasAcceptedTerms: state.hasAcceptedTerms,
      hasPermissions: state.isBluetoothAvailable && state.notificationsEnabled,
      hasSavedDeviceState: false,
    );
  }

  /// Initializes Bluetooth services and updates both pending and startup state
  /// in a single [copyWith] to avoid redundant rebuilds.
  Future<void> _initializeBluetoothServices() async {
    final log = Logger('AppStateManager.Startup');
    try {
      log.info('Initializing Bluetooth services...');
      state = state.copyWith(
        pendingServices: [...state.pendingServices, 'bluetooth'],
        initializedServices: [...state.initializedServices, 'bluetooth'],
        startupInitializedServices: [
          ...state.startupInitializedServices,
          'bluetooth',
        ],
      );
    } catch (error) {
      log.severe('Failed to initialize Bluetooth services: $error');
      handleServiceInitializationError('bluetooth', error);
    }
  }

  Future<void> _initializeLocationServices() async {
    final log = Logger('AppStateManager.Startup');
    try {
      log.info('Initializing location services...');
      ref.read(locationUpdateCoordinatorProvider);
      state = state.copyWith(
        initializedServices: [...state.initializedServices, 'location'],
        startupInitializedServices: [
          ...state.startupInitializedServices,
          'location',
        ],
      );
    } catch (error) {
      log.severe('Failed to initialize location services: $error');
      handleServiceInitializationError('location', error);
    }
  }

  Future<void> _initializeForegroundService() async {
    final log = Logger('AppStateManager.Startup');
    try {
      log.info('Initializing foreground service...');
      state = state.copyWith(
        initializedServices: [...state.initializedServices, 'foreground'],
        startupInitializedServices: [
          ...state.startupInitializedServices,
          'foreground',
        ],
      );
    } catch (error) {
      log.severe('Failed to initialize foreground service: $error');
      handleServiceInitializationError('foreground', error);
    }
  }

  Future<void> _initializeRestorationServices() async {
    final log = Logger('AppStateManager.Startup');
    try {
      log.info('Initializing restoration services...');
      state = state.copyWith(
        initializedServices: [...state.initializedServices, 'restoration'],
        startupInitializedServices: [
          ...state.startupInitializedServices,
          'restoration',
        ],
      );
    } catch (error) {
      log.severe('Failed to initialize restoration services: $error');
      handleServiceInitializationError('restoration', error);
    }
  }

  void handleServiceInitializationError(String serviceName, dynamic error) {
    _logger.severe('Service initialization error [$serviceName]: $error');
    state = state.copyWith(
      globalError: 'Service $serviceName initialization failed: $error',
      startupFailedServices: [...state.startupFailedServices, serviceName],
      startupServiceErrors: {
        ...state.startupServiceErrors,
        serviceName: error.toString(),
      },
    );
  }

  // ==================== ONBOARDING METHODS ====================

  void setCurrentOnboardingPage(int page) {
    state = state.copyWith(currentOnboardingPage: page);
  }

  void updatePermissionStatus(String permission, bool granted) {
    state = state.copyWith(
      grantedPermissions: {...state.grantedPermissions, permission: granted},
    );
  }

  /// Completes onboarding atomically, ensuring [isOnboardingLoading] is always
  /// reset via a [finally] block even if an unexpected error occurs.
  Future<void> completeOnboarding() async {
    try {
      state = state.copyWith(isOnboardingLoading: true);

      await _userPrefs.saveHasCompletedOnboarding(true);

      if (state.userId != null) {
        try {
          final profileManager = ref.read(profileManagerProvider.notifier);
          await profileManager.completeOnboarding(state.userId!);
          _logger.info('Onboarding completion synced to profile API');
        } catch (e) {
          _logger.warning(
            'Failed to sync onboarding to API profile (non-critical): $e',
          );
        }
      }

      state = state.copyWith(
        authStatus: AppAuthStatus.authenticated,
        isOnboardingLoading: false,
      );
    } catch (e) {
      _logger.severe('Failed to complete onboarding: $e');
      state = state.copyWith(authError: 'Failed to complete onboarding: $e');
    } finally {
      // Guarantee loading flag is cleared even on unexpected throws.
      if (state.isOnboardingLoading) {
        state = state.copyWith(isOnboardingLoading: false);
      }
    }
  }

  void skipOnboarding() {
    state = state.copyWith(authStatus: AppAuthStatus.authenticated);
  }

  Future<void> resetOnboarding() async {
    // Run independent local resets in parallel.
    await Future.wait([
      _userPrefs.saveHasCompletedOnboarding(false),
      _userPrefs.saveUserAcceptedTerms(false),
    ]);

    if (state.userId != null) {
      try {
        final profileManager = ref.read(profileManagerProvider.notifier);
        await profileManager.updateProfile(state.userId!, {
          'isUserOnboarded': false,
        });
      } catch (e) {
        _logger.warning('Failed to reset onboarding in profile API: $e');
      }
    }

    state = state.copyWith(
      authStatus: AppAuthStatus.onboarding,
      hasAcceptedTerms: false,
      currentOnboardingPage: 0,
      grantedPermissions: {},
      isOnboardingLoading: false,
    );
  }

  Future<void> _revokeServerSession({
    String? fcmToken,
    String? refreshToken,
    String? accessToken,
  }) async {
    if (refreshToken == null || refreshToken.isEmpty) {
      _logger.info('Server logout skipped — no refresh token snapshot');
      return;
    }
    final deviceId = await DevicesRepository.resolveDeviceId();
    await ref
        .read(authRepositoryProvider)
        .revokeSession(
          refreshToken: refreshToken,
          accessToken: accessToken,
          fcmToken: fcmToken,
          deviceId: deviceId,
        );
  }
}
