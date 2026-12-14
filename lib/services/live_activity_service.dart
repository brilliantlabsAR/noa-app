import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:live_activities/live_activities.dart';
import 'package:live_activities/models/live_activity_state.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/halo_session_ui_status.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('LiveActivityService');

/// iOS App Group shared with the NoaSessionActivity widget extension.
const _kAppGroupId = 'group.xyz.brilliant.noa';

/// Minimum spacing between Live Activity updates (state-change driven).
const _kUpdateThrottle = Duration(seconds: 1);

/// How long a lost BLE link keeps the card up ("Halo disconnected") before
/// it ends. A reconnect inside this window only updates the status — the
/// card never has to restart, which iOS allows in the foreground only.
/// Halo often relinks with the phone locked (glasses back on, off the
/// charger, out of standby), so this is long.
const _kHaloLostGrace = Duration(minutes: 30);

/// While the app is on screen and the card should be up but is not, start
/// is tried again this often (after the quick retries have run out).
const _kSelfHealInterval = Duration(seconds: 30);

/// A card found at launch waits this long for the saved login to load
/// (auth reads as logged out until then) before it is ended as stale.
const _kAdoptLoginWait = Duration(seconds: 30);

/// Backoff between createActivity retries while the Halo session stays up.
const _kStartRetryDelays = <Duration>[
  Duration(milliseconds: 400),
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

/// iOS Live Activity showing Halo session status on the lock screen
/// (Say Hey Noa / listening / thinking / speaking + battery).
///
/// Pure UI — Live Activities never keep the app alive; process survival comes
/// from the session keep-alive and audio background mode.
///
/// Lifecycle: starts as soon as Halo is linked (the user is normally looking
/// at the app then — `Activity.request` only succeeds in the foreground),
/// stays up through LiveKit drops / rejoins and session idle (status shows
/// them), ends when the user stops Noa with the Noa button, logs out, or the
/// BLE link stays lost for [_kHaloLostGrace]. A card left by an earlier run
/// of the app is taken over, not ended: a background relaunch cannot start
/// a new one.
///
/// Requires the NoaSessionActivity widget extension target in Xcode; until
/// the target exists, createActivity fails and this service no-ops.
class LiveActivityService extends Notifier<void> {
  final _liveActivities = LiveActivities();

  bool _initialized = false;

  /// True only for hard failures (init exception / missing extension).
  /// Transient `areActivitiesEnabled() == false` must not permanent-fail —
  /// Focus / Lock Screen settings can flip mid-session.
  bool _initHardFailed = false;
  bool _lastEnabledState = false;
  String? _activityId;
  String? _lastStatus;
  int? _lastBattery;
  DateTime _lastUpdateAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pendingUpdate;
  Timer? _startRetryTimer;
  Timer? _enabledCheckTimer;
  Timer? _haloLostTimer;
  int _startAttempt = 0;
  bool _startInFlight = false;
  bool _loggedDeferredStart = false;
  DateTime _lastSelfHealAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Card found at launch before the login was known; see
  /// [_adoptExistingActivity].
  String? _pendingAdoptId;
  Timer? _pendingAdoptTimer;

  @override
  void build() {
    if (!Platform.isIOS) {
      return;
    }

    // Initialize LiveActivities plugin first (async, but non-blocking)
    unawaited(_ensureInitialized());
    // Start periodic check for enabled-state changes (e.g., user enables in Settings)
    _startEnabledStateCheck();

    ref.listen(
      backgroundSessionCoordinatorProvider,
      (previous, next) => _onSessionChanged(next),
      fireImmediately: true,
    );
    // Logged out: no Halo / Noa session belongs to this app any more.
    ref.listen(appStateManagerProvider.select((s) => s.isLoggedIn), (
      previous,
      next,
    ) {
      if (next) {
        _takePendingAdopt();
      }
      _syncSessionIfNeeded();
    });
    ref.listen(liveKitControllerProvider.select((s) => s.sessionPhase), (
      previous,
      next,
    ) {
      _syncSessionIfNeeded();
      _scheduleUpdate();
    });
    ref.listen(
      liveKitControllerProvider.select((s) => s.voiceSessionMode),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(agentSpeakingProvider, (previous, next) => _scheduleUpdate());
    ref.listen(
      conversationCoordinatorProvider,
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      chatOverlayNotifierProvider.select((s) => s.isTyping),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      agentToolActivityProvider,
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      deviceControllerProvider.select((s) => s.batteryPercent),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      deviceControllerProvider.select((s) => s.isCharging),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      haloChargingSleepProvider.select((s) => s.isOnCharger),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      standbyCoordinatorProvider.select((s) => s.isInStandby),
      (previous, next) => _scheduleUpdate(),
    );
    ref.listen(
      isNoteTakingActiveProvider,
      (previous, next) => _scheduleUpdate(),
    );
    ref.onDispose(() {
      _pendingUpdate?.cancel();
      _startRetryTimer?.cancel();
      _enabledCheckTimer?.cancel();
      _haloLostTimer?.cancel();
      _pendingAdoptTimer?.cancel();
      unawaited(_endActivity(reason: 'disposed'));
    });

    // Catch sessions that were already active before this provider built.
    _syncSessionIfNeeded();
  }

  Future<void> _ensureInitialized() async {
    if (_initialized || _initHardFailed) {
      return;
    }
    try {
      await _liveActivities.init(
        appGroupId: _kAppGroupId,
        requestAndroidNotificationPermission: false,
      );
      _log.info('[LIVE_ACTIVITY] Initialized plugin');
      _initialized = true;
      if (_activityId == null && !_startInFlight) {
        await _adoptExistingActivity();
      }
      // Check enabled state after successful init
      await _checkEnabledState();
    } catch (e) {
      _log.warning('[LIVE_ACTIVITY] init failed (extension missing?): $e');
      _initHardFailed = true;
    }
  }

  /// A card from an earlier run of the app (relaunched by iOS in the
  /// background, or killed without the kill callback) is still on the lock
  /// screen. Take it over so the usual rules update or end it; ending it
  /// here would leave no card until the app is next opened. Extra cards end.
  Future<void> _adoptExistingActivity() async {
    try {
      final all = await _liveActivities.getAllActivities();
      final active = all.entries
          .where((e) => e.value == LiveActivityState.active)
          .map((e) => e.key)
          .toList();
      final stale = all.keys.where((id) => id != active.firstOrNull);
      for (final id in stale) {
        await _liveActivities.endActivity(id);
      }
      if (active.isEmpty || _activityId != null) {
        return;
      }
      _pendingAdoptId = active.first;
      if (ref.read(appStateManagerProvider).isLoggedIn) {
        _takePendingAdopt();
        _syncSessionIfNeeded();
        return;
      }
      // Auth reads as logged out until the saved login loads; the login
      // listener takes the card over. Still logged out after the wait:
      // the card is stale.
      _pendingAdoptTimer?.cancel();
      _pendingAdoptTimer = Timer(_kAdoptLoginWait, () {
        _pendingAdoptTimer = null;
        final id = _pendingAdoptId;
        _pendingAdoptId = null;
        if (id != null) {
          _log.info('[LIVE_ACTIVITY] Ended card from earlier run (no login)');
          unawaited(_liveActivities.endActivity(id).catchError((_) {}));
        }
      });
    } catch (e) {
      _log.fine('[LIVE_ACTIVITY] adopt existing activity non-fatal: $e');
    }
  }

  void _takePendingAdopt() {
    final id = _pendingAdoptId;
    _pendingAdoptId = null;
    _pendingAdoptTimer?.cancel();
    _pendingAdoptTimer = null;
    if (id == null || _activityId != null) {
      return;
    }
    _activityId = id;
    _lastStatus = null;
    _lastBattery = null;
    _log.info('[LIVE_ACTIVITY] Took over existing card ($id)');
    _scheduleUpdate();
  }

  Future<void> _checkEnabledState() async {
    if (!_initialized || _initHardFailed) {
      return;
    }
    try {
      final enabled = await _liveActivities.areActivitiesEnabled();
      if (enabled && !_lastEnabledState) {
        _log.info('[LIVE_ACTIVITY] Activities now ENABLED — retrying start');
        _lastEnabledState = true;
        _syncSessionIfNeeded();
      } else if (!enabled && _lastEnabledState) {
        _log.info('[LIVE_ACTIVITY] Activities now DISABLED (Focus/Settings)');
        _lastEnabledState = false;
        _cancelStartRetry();
        await _endActivity(reason: 'disabled_by_user');
      } else if (enabled) {
        _lastEnabledState = true;
      }
    } catch (e) {
      _log.fine('[LIVE_ACTIVITY] enabled check failed: $e');
    }
    _selfHealIfMissing();
  }

  /// The quick start retries give up after a few seconds; while the app is
  /// on screen and the card should be up, keep trying now and then.
  void _selfHealIfMissing() {
    if (_activityId != null ||
        _startInFlight ||
        _startRetryTimer != null ||
        !_canStartNow) {
      return;
    }
    if (!_shouldRun(ref.read(backgroundSessionCoordinatorProvider))) {
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastSelfHealAt) < _kSelfHealInterval) {
      return;
    }
    _lastSelfHealAt = now;
    _log.info('[LIVE_ACTIVITY] Card missing while on screen — starting again');
    _syncSessionIfNeeded();
  }

  void _startEnabledStateCheck() {
    _enabledCheckTimer?.cancel();
    _enabledCheckTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_checkEnabledState()),
    );
  }

  void _syncSessionIfNeeded() {
    _onSessionChanged(ref.read(backgroundSessionCoordinatorProvider));
  }

  /// Called from the main.dart lifecycle hub.
  ///
  /// On resume: re-sync session keep-alive → Live Activity, and give start
  /// another chance if earlier createActivity / enabled checks failed.
  void handleAppLifecycleState(AppLifecycleState lifecycle) {
    if (!Platform.isIOS) {
      return;
    }
    if (lifecycle != AppLifecycleState.resumed) {
      return;
    }
    _log.info('[LIVE_ACTIVITY] App resumed — syncing session activity');
    // Fresh retry budget after foreground return (Focus / timing may have changed).
    if (_activityId == null) {
      _startAttempt = 0;
      _startRetryTimer?.cancel();
      _startRetryTimer = null;
    }
    _syncSessionIfNeeded();
    if (_activityId != null) {
      _scheduleUpdate();
    }
  }

  void _onSessionChanged(BackgroundSessionState session) {
    if (!ref.read(appStateManagerProvider).isLoggedIn) {
      _cancelStartRetry();
      _cancelHaloLostTimer();
      unawaited(_endActivity(reason: 'logged_out'));
      return;
    }
    if (!session.haloLinked) {
      _cancelStartRetry();
      if (_activityId == null) {
        return;
      }
      // Keep the card through a BLE blip: a restart from the background
      // would be refused, an update is not.
      if (_haloLostTimer == null) {
        _log.info(
          '[LIVE_ACTIVITY] Halo link lost — ending in '
          '${_kHaloLostGrace.inSeconds}s unless it relinks',
        );
        _haloLostTimer = Timer(_kHaloLostGrace, () {
          _haloLostTimer = null;
          unawaited(_endActivity(reason: 'halo_disconnected'));
        });
      }
      _scheduleUpdate();
      return;
    }
    _cancelHaloLostTimer();
    // The user stopped Noa with the Noa button: the session is over on
    // purpose. Idle / rejoining sessions keep the card with their status.
    final stoppedByUser =
        !session.sessionKeepAliveActive &&
        session.lastDisconnectReason == DisconnectReason.manual;
    if (stoppedByUser) {
      _cancelStartRetry();
      unawaited(_endActivity(reason: 'session_stopped_by_user'));
      return;
    }
    if (_activityId == null) {
      unawaited(_startActivity());
    } else {
      _scheduleUpdate();
    }
  }

  void _cancelHaloLostTimer() {
    _haloLostTimer?.cancel();
    _haloLostTimer = null;
  }

  /// `Activity.request` is refused unless the app is in the foreground
  /// (ActivityKit `visibility`); resume re-syncs, so do not burn retries.
  bool get _canStartNow {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  bool _shouldRun(BackgroundSessionState session) {
    if (!session.haloLinked || !ref.read(appStateManagerProvider).isLoggedIn) {
      return false;
    }
    return session.sessionKeepAliveActive ||
        session.lastDisconnectReason != DisconnectReason.manual;
  }

  void _cancelStartRetry() {
    _startRetryTimer?.cancel();
    _startRetryTimer = null;
    _startAttempt = 0;
  }

  void _scheduleStartRetry() {
    if (_activityId != null || _initHardFailed) {
      return;
    }
    if (!_shouldRun(ref.read(backgroundSessionCoordinatorProvider))) {
      return;
    }
    if (_startAttempt >= _kStartRetryDelays.length) {
      _log.warning(
        '[LIVE_ACTIVITY] Exhausted start retries — will try again on '
        'next session edge',
      );
      _startAttempt = 0;
      return;
    }
    final delay = _kStartRetryDelays[_startAttempt];
    _startAttempt++;
    _startRetryTimer?.cancel();
    _startRetryTimer = Timer(delay, () {
      _startRetryTimer = null;
      unawaited(_startActivity());
    });
    _log.info(
      '[LIVE_ACTIVITY] Retry start in ${delay.inMilliseconds}ms '
      '(attempt $_startAttempt/${_kStartRetryDelays.length})',
    );
  }

  Future<void> _startActivity() async {
    if (_startInFlight || _activityId != null || _initHardFailed) {
      return;
    }
    if (!_shouldRun(ref.read(backgroundSessionCoordinatorProvider))) {
      return;
    }
    if (!_canStartNow) {
      if (!_loggedDeferredStart) {
        _loggedDeferredStart = true;
        _log.info(
          '[LIVE_ACTIVITY] App not in foreground — start deferred to resume',
        );
      }
      return;
    }
    _loggedDeferredStart = false;

    _startInFlight = true;
    try {
      await _ensureInitialized();
      if (!_initialized || _activityId != null) {
        if (!_initialized && !_initHardFailed) {
          _scheduleStartRetry();
        }
        return;
      }
      // Check if enabled before attempting create
      if (!_lastEnabledState) {
        _log.info('[LIVE_ACTIVITY] Activities disabled — waiting for enable');
        _scheduleStartRetry();
        return;
      }
      final data = _buildData(startedAt: DateTime.now());
      final id = await _liveActivities.createActivity(
        'noa_halo_session',
        data,
        removeWhenAppIsKilled: true,
        iOSEnableRemoteUpdates: false,
      );
      if (id == null) {
        _log.warning('[LIVE_ACTIVITY] createActivity returned null');
        _scheduleStartRetry();
        return;
      }
      _activityId = id;
      _lastStatus = data['status'] as String;
      _lastBattery = data['battery'] as int;
      _lastUpdateAt = DateTime.now();
      _cancelStartRetry();
      _log.info('[LIVE_ACTIVITY] Started ($id)');
    } on PlatformException catch (e) {
      // ActivityKit's reason rides in `details` (e.g. visibility, denied,
      // unsupportedTarget) — the message is always "can't launch".
      _log.warning(
        '[LIVE_ACTIVITY] start failed (non-fatal): code=${e.code} '
        'details=${e.details} lifecycle='
        '${WidgetsBinding.instance.lifecycleState?.name ?? '-'}',
      );
      if (_canStartNow) {
        _scheduleStartRetry();
      }
    } catch (e) {
      _log.warning('[LIVE_ACTIVITY] start failed (non-fatal): $e');
      _scheduleStartRetry();
    } finally {
      _startInFlight = false;
    }
  }

  Future<void> _endActivity({required String reason}) async {
    _pendingUpdate?.cancel();
    _pendingUpdate = null;
    final id = _activityId;
    if (id == null) {
      return;
    }
    _activityId = null;
    _lastStatus = null;
    _lastBattery = null;
    try {
      await _liveActivities.endActivity(id);
      _log.info('[LIVE_ACTIVITY] Ended ($reason)');
    } catch (e) {
      _log.fine('[LIVE_ACTIVITY] end non-fatal: $e');
    }
  }

  /// Coalesces rapid state flips and enforces the 1s throttle.
  void _scheduleUpdate() {
    if (_activityId == null || _pendingUpdate != null) {
      return;
    }
    final sinceLast = DateTime.now().difference(_lastUpdateAt);
    final delay = sinceLast >= _kUpdateThrottle
        ? Duration.zero
        : _kUpdateThrottle - sinceLast;
    _pendingUpdate = Timer(delay, () {
      _pendingUpdate = null;
      unawaited(_pushUpdate());
    });
  }

  Future<void> _pushUpdate() async {
    final id = _activityId;
    if (id == null) {
      return;
    }
    final data = _buildData();
    final status = data['status'] as String;
    final battery = data['battery'] as int;
    if (status == _lastStatus && battery == _lastBattery) {
      return;
    }
    _lastStatus = status;
    _lastBattery = battery;
    _lastUpdateAt = DateTime.now();
    try {
      await _liveActivities.updateActivity(id, data);
    } catch (e) {
      _log.fine('[LIVE_ACTIVITY] update non-fatal: $e');
    }
  }

  Map<String, dynamic> _buildData({DateTime? startedAt}) {
    final sessionPhase = ref.read(liveKitControllerProvider).sessionPhase;
    final speaking = ref.read(agentSpeakingProvider);
    final phase = ref.read(conversationCoordinatorProvider);
    final overlayTyping = ref.read(chatOverlayNotifierProvider).isTyping;
    final battery = ref.read(deviceControllerProvider).batteryPercent ?? 0;
    final deviceName = ref
        .read(deviceControllerProvider)
        .device
        ?.device
        .platformName;

    final toolLabel = ref.read(agentToolActivityProvider);
    final deviceState = ref.read(deviceControllerProvider);
    final chargingSleep = ref.read(haloChargingSleepProvider);
    final isCharging = deviceState.isCharging || chargingSleep.isOnCharger;
    final isStandby = ref.read(standbyCoordinatorProvider).isInStandby;
    final isNoteTakingActive = ref.read(isNoteTakingActiveProvider);
    final haloLinked = ref
        .read(backgroundSessionCoordinatorProvider)
        .haloLinked;

    final status = HaloSessionUiStatus.resolve(
      sessionPhase: sessionPhase,
      agentSpeaking: speaking,
      phase: phase,
      overlayTyping: overlayTyping,
      voiceSessionMode: ref.read(liveKitControllerProvider).voiceSessionMode,
      toolActivityActive: toolLabel != null && toolLabel.isNotEmpty,
      isStandby: isStandby,
      isCharging: isCharging,
      isNoteTakingActive: isNoteTakingActive,
      haloLinked: haloLinked,
    );

    return {
      'status': status,
      'deviceName': deviceName == null || deviceName.isEmpty
          ? 'Halo'
          : deviceName,
      'battery': battery,
      if (startedAt != null) 'startedAt': startedAt.millisecondsSinceEpoch,
    };
  }
}

final liveActivityServiceProvider = NotifierProvider<LiveActivityService, void>(
  LiveActivityService.new,
);
