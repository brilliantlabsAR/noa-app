import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/advice/providers/advice_approval_provider.dart';
import 'package:noa/features/avatar/services/halo_avatar_greeting_scheduler.dart';
import 'package:noa/features/avatar/services/wear_xp_scheduler.dart';
import 'package:noa/features/avatar/services/xp_burst_background_relay.dart';
import 'package:noa/core/api/interceptors/app_check_interceptor.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/theme/app_theme.dart';
import 'package:noa/core/utils/app_lifecycle_foreground_gate.dart';
import 'package:noa/core/utils/app_log.dart';
import 'package:noa/core/utils/crashlytics_non_fatal.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';
import 'package:noa/core/utils/power_save_state.dart';
import 'package:noa/services/voice/low_power_voice_hint.dart';
import 'package:noa/core/utils/phone_call_audio_gate.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/tap_outside_unfocus.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/vas_session_load_bootstrap.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/app_update/widgets/app_update_overlay_host.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/notifications/services/fcm_service.dart'
    show
        attachFcmForegroundMessageListener,
        fcmServiceProvider,
        firebaseMessagingBackgroundHandler;
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/local_notification_service.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/services/auth/api_environment_reset.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/live_activity_service.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/daily_chapter/providers/world_chapter_provider.dart';
import 'package:noa/features/programs/providers/translation_languages_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/widgets/connectivity_toast_wrapper.dart';
import 'package:overlay_support/overlay_support.dart';

final globalPageStorageBucket = PageStorageBucket();

late final ProviderContainer globalContainer;

void main() {
  // Run everything in a single zone so that:
  //  (a) WidgetsFlutterBinding.ensureInitialized() and runApp() share the same
  //      zone — eliminating the "Zone mismatch" warning Flutter emits when
  //      ensureInitialized is called in the root zone but runApp is in a child.
  //  (b) Crashlytics captures async errors from the whole startup pipeline,
  //      not just the widget tree.
  runZonedGuarded(
    () async {
      if (!kDebugMode) {
        debugPrint = (String? message, {int? wrapWidth}) {};
      }
      AppLog.install();

      WidgetsFlutterBinding.ensureInitialized();

      // ── Flutter image cache limits ────────────────────────────────────────────
      // Default: 1,000 images / 100 MB decoded. On iOS with avatar images,
      // decoded ARGB bitmaps consume 3–5 MB each → easy to hit 50+ MB idle.
      // 50 images / 30 MB is plenty for Noa's UI without sacrificing UX.
      PaintingBinding.instance.imageCache.maximumSize = 32;
      PaintingBinding.instance.imageCache.maximumSizeBytes =
          24 * 1024 * 1024; // 24 MB decoded bitmap budget
      // ──────────────────────────────────────────────────────────────────────────

      // Firebase + env in parallel — neither depends on the other.
      await Future.wait<void>([
        Firebase.initializeApp(),
        NoaEnvConstants.load(),
      ]);
      // App Check: the API client awaits this before its first request.
      unawaited(AppCheckInterceptor.activate());
      FlutterError.onError = (details) {
        if (crashlyticsErrorIsNonFatal(details.exception)) {
          FirebaseCrashlytics.instance.recordFlutterError(details);
          return;
        }
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };

      // Which build and server a crash came from (each flavour has its own
      // Firebase project; the key also covers builds run without a flavour).
      unawaited(
        FirebaseCrashlytics.instance.setCustomKey(
          'flavor',
          NoaEnvConstants.flavor,
        ),
      );
      unawaited(
        FirebaseCrashlytics.instance.setCustomKey(
          'api_env',
          NoaEnvConstants.apiTarget.name,
        ),
      );

      // Register the top-level background message handler BEFORE runApp().
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Initialize port for communication between TaskHandler and UI
      FlutterForegroundTask.initCommunicationPort();

      // Initialize foreground service configuration (Android only)
      if (Platform.isAndroid) {
        initializeForegroundService();
      }

      // Initialize Riverpod container — declared as a global so the
      // local-notification tap handler (registered after first frame) can access it.
      globalContainer = ProviderContainer();
      // appLogProvider has void return; access it for its side-effect only.
      globalContainer.read(appLogProvider);
      attachFcmForegroundMessageListener(globalContainer);

      // Before the first secure storage read (the MMKV key in UserPrefs).
      unawaited(SecureTokenStorage.logUpgradeStatus());

      // Initialize UserPrefs (always needed for startup analysis)
      await UserPrefs().init();
      // Credentials older builds left in unencrypted MMKV.
      await UserPrefs().deleteLegacyTokenCopies();

      // A store build cannot open Dev Tools; an unlock saved by an older
      // build would otherwise keep its settings with no way to undo them.
      if (!developerModeAllowed && UserPrefs().developerModeUnlocked) {
        await UserPrefs().resetDeveloperToolsSettings();
      }

      // Dev Tools may have asked a release build to keep its logs, so a
      // tester run can be read back instead of arriving empty. Only while
      // Developer Mode is on; store builds never capture.
      AppLog.setReleaseCapture(
        developerModeActive && UserPrefs().releaseLogCaptureEnabled,
      );

      // Dev ↔ prod flavour switch on the same bundle ID: drop the other
      // server's session and push token before anything reads them.
      await ApiEnvironmentReset.runIfEnvironmentChanged();

      // MMKV is wiped on uninstall; iOS Keychain may not be — drop orphan JWTs.
      await AuthSessionStore.reconcileWithSecureStorage(SecureTokenStorage());

      // Developer Tools voice-pipeline override, debug builds only (inert
      // when VasCapability.devPipelineOverrideEnabled is false).
      if (VasCapability.devPipelineOverrideEnabled) {
        VasCapability.setModeOverride(
          VasModeOverride.fromName(UserPrefs().vasModeOverride),
        );
      }

      VlmCapability.setBlockedByPhoneMode(UserPrefs().glasslessModeEnabled);
      if (Platform.isAndroid) {
        unawaited(OnDeviceAiCapability.startupProbe());
      } else if (Platform.isIOS) {
        unawaited(VlmCapability.warmCache());
      }

      // MMKV key cleanup is not needed before first frame.
      unawaited(UserPrefs().cleanupOldAutoReconnectKeys());

      // Configure only — activate on first voice/LiveKit need.
      await _setupAudioSession();
      LiveKitNativeAudioSession.install();

      // Log startup
      final log = Logger("Main");
      log.info(
        "✅ App initialization complete - splash will handle auth checks",
      );

      // Single container for pre-runApp handlers (notifications) and the widget
      // tree. A nested ProviderScope would create a second graph and duplicate
      // keepAlive services (AppStateManager, GoRouter, connectivity, BLE listeners).
      runApp(
        UncontrolledProviderScope(
          container: globalContainer,
          child: const MainApp(),
        ),
      );
    },
    (error, stack) {
      if (crashlyticsErrorIsOfflineNoise(error)) {
        Logger('Main').fine('Offline socket error (not reported): $error');
        return;
      }
      FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        fatal: !crashlyticsErrorIsNonFatal(error),
      );
    },
  );
}

Future<void> _setupAudioSession() async {
  try {
    final audioSession = await AudioSession.instance;
    await audioSession.configure(
      noaVoiceAudioSessionConfiguration(preferSpeaker: false),
    );
    // Do not setActive(true) at cold start — LiveKitNativeAudioSession /
    // first voice path activates when audio is actually needed.
    AudioFocusRecovery.install();
    PhoneCallAudioGate.install();
    PowerSaveState.install();
  } catch (e) {
    Logger('Main').warning('[AudioSession] Configuration failed: $e');
  }
}

Future<void> _initializeLocalNotifications() async {
  await LocalNotificationService.initialize(
    onNotificationTap: (payload) {
      if (payload == null || payload.isEmpty) {
        return;
      }
      try {
        // Route through FcmService just like a background FCM tap.
        // FcmService is a void Notifier — use .notifier to access the object.
        globalContainer
            .read(fcmServiceProvider.notifier)
            .routeLocalNotificationTap(payload);
      } catch (e) {
        Logger('Main').warning('[LocalNotification] Tap routing failed: $e');
      }
    },
  );
}

class MainApp extends ConsumerStatefulWidget {
  const MainApp({super.key});

  @override
  ConsumerState<MainApp> createState() => _MainAppState();
}

class _MainAppState extends ConsumerState<MainApp> with WidgetsBindingObserver {
  late final AppLifecycleForegroundController _foregroundGate;

  @override
  void initState() {
    super.initState();
    _foregroundGate = AppLifecycleForegroundController(
      onForegroundChanged: (isForeground) {
        ref
            .read(appStateManagerProvider.notifier)
            .setForegroundStatus(isForeground);
      },
      onBackgroundCommitted: (state) {
        ref
            .read(realtimeConnectionServiceProvider.notifier)
            .handleAppLifecycleState(state);
      },
    );
    WidgetsBinding.instance.addObserver(this);
    // Defer FCM init until after the first frame so native plugins (Firebase,
    // WebRTC) finish registering before DartWorker-heavy setup runs.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeLocalNotifications());
      ref.read(fcmServiceProvider);
      ref.read(vasSessionLoadBootstrapProvider);
      // App Store purchases: server confirmation + retries (iOS only).
      ref.read(appStoreBillingBootstrapProvider);
      // Halo-gated background parity (keep-alive, FGS status, WS policy).
      ref.read(backgroundSessionCoordinatorProvider);
      // iOS lock-screen Live Activity session status card.
      ref.read(liveActivityServiceProvider);
      // Avatar heart on the Halo glass every 10 min while worn.
      ref.read(haloAvatarGreetingSchedulerProvider);
      // "+XP" coin on Halo while the phone is locked.
      ref.read(xpBurstBackgroundRelayProvider);
      // Wear "+XP" every 15 min worn until the server sends its own.
      ref.read(wearXpSchedulerProvider);
      // Opens a waiting shadow whose push was missed (on socket up).
      ref.read(shadowNpcProvider);
      // A saved BYOK realtime key makes the session audio both ways; read it
      // now so the first Halo join already knows.
      ref.read(savedRealtimeVoiceKeyKindProvider);
      // Opens an advice ask waiting for approval (on socket up).
      ref.read(adviceApprovalProvider);
      // Low Power Mode / Battery Saver hint for on-device voice.
      ref.read(lowPowerVoiceHintProvider);
      // Android: Live Translator languages download when a step needs them.
      ref.read(liveTranslatorPrefetchProvider);
    });
  }

  @override
  void dispose() {
    _foregroundGate.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    LiveKitNativeAudioSession.handleAppLifecycleState(state);
    ref
        .read(backgroundSessionCoordinatorProvider.notifier)
        .handleAppLifecycleState(state);

    // Overlay permission dialogs fire inactive/paused without leaving the app.
    // Debounce background so Android ANR "isn't responding" does not loop.
    final runHeavyResume = _foregroundGate.handle(state);

    if (state == AppLifecycleState.resumed) {
      unawaited(AudioFocusRecovery.recover(reason: 'app_resumed'));
      ref
          .read(bluetoothControllerProvider.notifier)
          .handleAppLifecycleState(state);
      ref
          .read(realtimeConnectionServiceProvider.notifier)
          .handleAppLifecycleState(state);
      ref
          .read(liveActivityServiceProvider.notifier)
          .handleAppLifecycleState(state);
      // Invites pushed while backgrounded: next NPC tap reloads saved ones.
      ref.read(notificationsListProvider.notifier).markGameInvitesStale();
      if (runHeavyResume) {
        unawaited(ref.read(liveKitControllerProvider.notifier).onAppResumed());
        if (ref.read(appStateManagerProvider).isLoggedIn) {
          unawaited(_refreshProfileOnResume());
          // Charges made while away (NPC images, games) are not in the
          // agent's last attribute.
          unawaited(
            ref.read(quotaNotifierProvider.notifier).refreshFromServer(),
          );
          // A shadow freed or named while away shows in My NPCs at once.
          ref.invalidate(myPlayerNpcsProvider);
          // Play hub lists behind the dot on 👾: anything new while away.
          ref.invalidate(storyConnectionListProvider);
          ref.invalidate(adviceSummaryListProvider);
          ref.invalidate(worldChapterLatestProvider);
          // A missed evolution_complete push: no-op unless "Evolving…".
          unawaited(
            ref.read(evolutionNotifierProvider.notifier).checkSubmittedNow(),
          );
          // A shadow that arrived while backgrounded (push not tapped).
          unawaited(ref.read(shadowNpcProvider.notifier).checkMissed());
          // An advice ask that arrived while backgrounded.
          unawaited(ref.read(adviceApprovalProvider.notifier).checkMissed());
          // Build pushes that landed while backgrounded (no-op if none).
          unawaited(
            ref
                .read(pendingProgramsNotifierProvider.notifier)
                .reconcileOnResume(),
          );
        }
      }
    }

    // Tear down models only on detached — background keeps the pipeline alive.
    if (state == AppLifecycleState.detached && Platform.isIOS) {
      // Match Stage session teardown: allow TTS/VLM warm primes again if process lives.
      VasModelLoadSequence.resetVlmNpuWarmTouchForProcess();
      unawaited(ref.read(modelRegistryProvider.notifier).shutdownAllModels());
    }
  }

  Future<void> _refreshProfileOnResume() async {
    try {
      await ref.read(profileProvider.notifier).reload();
      // Soft re-poll once — server-side account changes may settle shortly after resume.
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) {
        return;
      }
      await ref.read(profileProvider.notifier).reload();
    } catch (_) {
      // Ignore — LiveKit quota attrs still update when connected.
    }
  }

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: OverlaySupport.global(
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          themeMode: ThemeMode.light,
          routerConfig: ref.watch(goRouterProvider),
          actions: tapOutsideUnfocusActions,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(textScaler: TextScaler.noScaling),
              child: ConnectivityToastWrapper(
                child: AppUpdateOverlayHost(child: child!),
              ),
            );
          },
        ),
      ),
    );
  }
}
