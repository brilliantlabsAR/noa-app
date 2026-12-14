import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('HaloAvatarGreeting');

/// After [quietFor] with no activity, the player's avatar shows a heart on
/// the glass, then again every [quietFor] while it stays quiet. Activity = a
/// conversation, a note, the app on screen or an overlay; any of it restarts
/// the quiet clock. Interval photos are not activity.
///
/// Shows in standby too: Halo is woken briefly for the card and put back.
/// Never during the charging sleep, and never over Noa, a note, an overlay
/// or an encounter ([DisplayController.showIdleAvatarGreeting] adds the
/// display-side checks).
class HaloAvatarGreetingScheduler {
  HaloAvatarGreetingScheduler(this._ref) {
    _lastActivityAt = DateTime.now();
    _subs = [
      _ref.listen<ConversationPhase>(
        conversationCoordinatorProvider,
        (_, _) => _markActivity('conversation'),
      ),
      _ref.listen<bool>(
        isNoteTakingActiveProvider,
        (_, _) => _markActivity('note'),
      ),
      _ref.listen<ActiveOverlayKind>(
        activeOverlayKindProvider,
        (_, _) => _markActivity('overlay'),
      ),
      // A quick open between ticks still counts.
      _ref.listen<bool>(appStateManagerProvider.select((s) => s.isForeground), (
        _,
        foreground,
      ) {
        if (foreground) {
          _markActivity('app open');
        }
      }),
    ];
    _timer = Timer.periodic(checkEvery, (_) => unawaited(_tick()));
  }

  static const quietFor = Duration(minutes: 10);
  static const checkEvery = Duration(minutes: 1);

  /// Card hold on the glass plus margin before a standby wake is undone.
  static const _glanceHold = Duration(seconds: 9);

  /// After a try that did not show, wait this long before waking Halo again,
  /// so a missing avatar never turns into a standby wake every minute.
  static const _retryAfterFailure = Duration(minutes: 10);

  /// Bound on filling an empty avatar slot during one wake.
  static const _slotFillTimeout = Duration(seconds: 20);

  /// Halo's font has no emoji; Lua draws this exact text as a pixel heart.
  static const greetingText = '❤️';

  final Ref _ref;
  Timer? _timer;
  List<ProviderSubscription<Object?>> _subs = const [];
  late DateTime _lastActivityAt;

  /// Last heart in this quiet stretch; the next one is due [quietFor] later.
  DateTime? _lastShownAt;
  bool _inFlight = false;
  DateTime? _retryNotBefore;

  /// Last skip reason logged, so it is logged once per change, not per tick.
  String? _lastSkip;

  void _markActivity(String what) {
    _lastActivityAt = DateTime.now();
    if (_lastShownAt != null) {
      _log.fine('[GREETING] activity ($what) — quiet clock restarted');
    }
    _lastShownAt = null;
    _retryNotBefore = null;
  }

  Future<void> _tick() async {
    if (_inFlight) {
      return;
    }
    // The app on screen is activity for as long as it stays open.
    if (_ref.read(appStateManagerProvider).isForeground) {
      _markActivity('app open');
      return;
    }
    final lastShownAt = _lastShownAt;
    if (lastShownAt != null &&
        DateTime.now().difference(lastShownAt) < quietFor) {
      return;
    }
    if (DateTime.now().difference(_lastActivityAt) < quietFor) {
      _logSkip(null);
      return;
    }
    final blocked = _blockedReason();
    if (blocked != null) {
      _logSkip('due, waiting — $blocked');
      return;
    }
    final retryNotBefore = _retryNotBefore;
    if (retryNotBefore != null && DateTime.now().isBefore(retryNotBefore)) {
      _logSkip('due, waiting — retry after last try did not show');
      return;
    }
    final display = _ref.read(displayControllerProvider.notifier);
    if (!display.canShowIdleAvatarGreeting) {
      _logSkip('due, waiting — no avatar sprite loaded');
      return;
    }
    _inFlight = true;
    final standby = _ref.read(standbyCoordinatorProvider.notifier);
    var wokeFromStandby = false;
    var shown = false;
    try {
      if (standby.isInStandby) {
        if (!await standby.wakeForGlance()) {
          _logSkip('due, waiting — standby wake refused');
          return;
        }
        wokeFromStandby = true;
      }
      final slotReady = await display.prepareIdleAvatarGreeting().timeout(
        _slotFillTimeout,
        onTimeout: () => false,
      );
      shown = slotReady && await display.showIdleAvatarGreeting(greetingText);
      if (shown) {
        _lastShownAt = DateTime.now();
        _logSkip(null);
        _log.info(
          '[GREETING] avatar "$greetingText" on Halo after '
          '${DateTime.now().difference(_lastActivityAt).inMinutes} min quiet'
          '${wokeFromStandby ? ' (woke from standby)' : ''}',
        );
        if (wokeFromStandby) {
          await Future<void>.delayed(_glanceHold);
        }
      } else {
        _logSkip(
          slotReady
              ? 'due, waiting — glass busy'
              : 'due, waiting — avatar slot could not be filled',
        );
      }
    } catch (e) {
      _log.fine('[GREETING] failed: $e');
    } finally {
      if (!shown) {
        _retryNotBefore = DateTime.now().add(_retryAfterFailure);
      }
      if (wokeFromStandby) {
        await standby.reenterStandbyAfterGlance();
      }
      _inFlight = false;
    }
  }

  void _logSkip(String? reason) {
    if (reason == _lastSkip) {
      return;
    }
    _lastSkip = reason;
    if (reason != null) {
      _log.info('[GREETING] $reason');
    }
  }

  String? _blockedReason() {
    if (!_ref.read(appStateManagerProvider).isLoggedIn) {
      return 'logged out';
    }
    if (_ref.read(glasslessModeNotifierProvider)) {
      return 'Phone mode';
    }
    if (!_ref.read(backgroundSessionCoordinatorProvider).haloLinked) {
      return 'Halo not linked';
    }
    if (_ref.read(haloChargingSleepProvider).isAsleep) {
      return 'charging sleep';
    }
    final standby = _ref.read(standbyCoordinatorProvider).phase;
    if (standby == StandbyCoordinatorPhase.entering ||
        standby == StandbyCoordinatorPhase.waking) {
      return 'standby changing';
    }
    if (_ref.read(activeOverlayKindProvider) != ActiveOverlayKind.none) {
      return 'overlay open';
    }
    if (_ref.read(isNoteTakingActiveProvider)) {
      return 'note taking';
    }
    if (_ref.read(conversationCoordinatorProvider) != ConversationPhase.idle) {
      return 'conversation';
    }
    return null;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    for (final sub in _subs) {
      sub.close();
    }
    _subs = const [];
  }
}

final haloAvatarGreetingSchedulerProvider =
    Provider<HaloAvatarGreetingScheduler>((ref) {
      final scheduler = HaloAvatarGreetingScheduler(ref);
      ref.onDispose(scheduler.dispose);
      return scheduler;
    });
