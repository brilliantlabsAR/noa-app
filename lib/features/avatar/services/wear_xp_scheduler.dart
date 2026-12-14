import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('WearXpScheduler');

/// Shows the wear "+XP" coin for every [interval] Halo stays worn, until the
/// server's own `growth_points_awarded` (source halo_wear) arrives. The first
/// server award switches this off for the rest of the run, so the coin is
/// never shown twice and only reflects real points from then on.
///
/// Worn = Halo linked, not Phone mode, not asleep on or after the charger.
/// Standby still counts as worn; the burst wakes Halo briefly to show. Any
/// break restarts the [interval]. The coin waits for an idle moment: never
/// over Noa, a note or an overlay.
class WearXpScheduler {
  WearXpScheduler(this._ref) {
    _wornSince = DateTime.now();
    _timer = Timer.periodic(checkEvery, (_) => _tick());
  }

  /// Matches the server: at most one wear award per 15 min.
  static const interval = Duration(minutes: 15);
  static const checkEvery = Duration(minutes: 1);

  final Ref _ref;
  Timer? _timer;
  late DateTime _wornSince;
  bool _serverAwards = false;

  /// Last reason logged, so a skip is logged once per change, not per tick.
  String? _lastSkip;

  /// The server sends wear awards now; stop the app-side coin.
  void serverAwardSeen() {
    if (_serverAwards) {
      return;
    }
    _serverAwards = true;
    dispose();
    _log.info('[WEAR_XP] server awards seen — app-side wear coin off');
  }

  void _tick() {
    if (_serverAwards) {
      return;
    }
    final now = DateTime.now();
    final notWorn = _notWornReason();
    if (notWorn != null) {
      _wornSince = now;
      _logSkip('not worn — $notWorn');
      return;
    }
    if (now.difference(_wornSince) < interval) {
      _logSkip(null);
      return;
    }
    final busy = _busyReason();
    if (busy != null) {
      _logSkip('due, waiting — $busy');
      return;
    }
    _logSkip(null);
    _wornSince = now;
    _log.info('[WEAR_XP] ${interval.inMinutes} min worn — showing coin');
    _ref.read(xpBurstProvider.notifier).trigger(source: XpBurstSource.wear);
  }

  void _logSkip(String? reason) {
    if (reason == _lastSkip) {
      return;
    }
    _lastSkip = reason;
    if (reason != null) {
      _log.info('[WEAR_XP] $reason');
    }
  }

  String? _notWornReason() {
    final app = _ref.read(appStateManagerProvider);
    if (!app.isLoggedIn) {
      return 'logged out';
    }
    // The 15 min starts once onboarding is done, not while setting up.
    if (app.authStatus == AppAuthStatus.onboarding) {
      return 'onboarding';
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
    return null;
  }

  String? _busyReason() {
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
  }
}

final wearXpSchedulerProvider = Provider<WearXpScheduler>((ref) {
  final scheduler = WearXpScheduler(ref);
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
