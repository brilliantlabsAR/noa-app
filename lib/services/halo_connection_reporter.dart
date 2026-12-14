import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/devices_repository.dart';
import 'package:noa/core/constants/halo_connection_constants.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/models/api/halo_connection_promo.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('HaloConnectionReporter');

/// Tells the backend this account has a Halo connected (its EUI-64):
/// the server records the Halo, starts a free week of Plus on the account's
/// first one, and counts the account as a Halo owner for 3 days
/// (Posts & Chat: posting, replies and DMs).
///
/// Fire-and-forget: the connection never waits for it. Reported on every
/// connection, at most once per [HaloConnectionConstants.reportInterval]
/// per account and Halo (kept across restarts), again on that interval
/// while the Halo stays connected, and on sign-in with a Halo already
/// connected. A failed report is retried on
/// [HaloConnectionConstants.retryDelays] while the Halo is still there.
class HaloConnectionReporter {
  HaloConnectionReporter(this._ref, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Ref _ref;
  final DateTime Function() _now;

  /// The Halo connected now (null after a disconnect).
  ({String eui, String firmware})? _current;
  final Set<String> _inFlight = {};
  Timer? _refresh;
  Timer? _retry;
  int _retryStep = 0;

  /// `frame.get_eui()`: 16 hex characters. The backend owns the rest of the
  /// rule (its OUI prefix); this only skips an empty or garbled read.
  static final RegExp _eui = RegExp(r'^[0-9A-F]{16}$');

  /// A Halo connected (the version reply carried its EUI).
  Future<void> report({required String eui, required String firmwareVersion}) {
    final halo = eui.trim().toUpperCase();
    if (!_eui.hasMatch(halo)) {
      _log.info('[HALO_CONNECTED] skipped — no EUI from Halo ("$eui")');
      return Future<void>.value();
    }
    _current = (eui: halo, firmware: firmwareVersion);
    _retryStep = 0;
    _retry?.cancel();
    return _send();
  }

  /// Signed in (or switched account) with a Halo already connected.
  void onSignedIn() {
    if (_current != null) {
      unawaited(_send());
    }
  }

  /// The Halo disconnected: no refresh or retry until the next connection.
  void onDisconnected() {
    _current = null;
    _refresh?.cancel();
    _retry?.cancel();
  }

  void dispose() {
    _refresh?.cancel();
    _retry?.cancel();
  }

  Future<void> _send() async {
    final current = _current;
    final userId = _ref.read(currentUserIdProvider);
    if (current == null) {
      return;
    }
    if (userId == null || userId.isEmpty) {
      // Sign-in reports it (see [onSignedIn]).
      _log.info('[HALO_CONNECTED] waiting — not signed in');
      return;
    }
    final key = '$userId|${current.eui}';
    final now = _now();
    final last = _lastReportedAt(key);
    if (last != null) {
      final due = last.add(HaloConnectionConstants.reportInterval);
      if (now.isBefore(due)) {
        _scheduleRefresh(due.difference(now));
        return;
      }
    }
    if (!_inFlight.add(key)) {
      return;
    }
    try {
      final promos = await _ref
          .read(devicesRepositoryProvider)
          .reportHaloConnected(
            eui: current.eui,
            firmwareVersion: current.firmware,
          );
      _retryStep = 0;
      await _setLastReportedAt(key, _now());
      _scheduleRefresh(HaloConnectionConstants.reportInterval);
      _log.info(
        '[HALO_CONNECTED] reported fw=${current.firmware} '
        'promos=${promos.map((p) => '${p.code}/${p.plan}'
            '${p.grantedNow ? ' (new)' : ''}').join(', ')}',
      );
      for (final promo in promos) {
        if (promo.grantedNow &&
            promo.code == HaloConnectionPromo.haloFirstConnect) {
          _celebrate(promo);
        }
      }
    } catch (e) {
      _log.info('[HALO_CONNECTED] failed: $e');
      _scheduleRetry();
    } finally {
      _inFlight.remove(key);
    }
  }

  void _scheduleRefresh(Duration after) {
    _refresh?.cancel();
    _refresh = Timer(after, () {
      if (_current != null) {
        unawaited(_send());
      }
    });
  }

  void _scheduleRetry() {
    const delays = HaloConnectionConstants.retryDelays;
    if (_current == null || _retryStep >= delays.length) {
      _log.info('[HALO_CONNECTED] no more retries; the next connection sends');
      return;
    }
    final wait = delays[_retryStep++];
    _retry?.cancel();
    _retry = Timer(wait, () {
      if (_current != null) {
        unawaited(_send());
      }
    });
  }

  DateTime? _lastReportedAt(String key) {
    try {
      final ms = _ref
          .read(appStorageProvider)
          .getInt('${StorageKeys.haloConnectedReportedAtPrefix}$key');
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (e) {
      // Storage unreadable: report (the server takes a repeat fine).
      _log.fine('[HALO_CONNECTED] last report time unreadable: $e');
      return null;
    }
  }

  Future<void> _setLastReportedAt(String key, DateTime at) async {
    try {
      await _ref
          .read(appStorageProvider)
          .setInt(
            '${StorageKeys.haloConnectedReportedAtPrefix}$key',
            at.millisecondsSinceEpoch,
          );
    } catch (e) {
      _log.fine('[HALO_CONNECTED] last report time not saved: $e');
    }
  }

  /// The week just started: say so, and show the new plan and limits.
  void _celebrate(HaloConnectionPromo promo) {
    final tier = NoaPlanTier.values
        .where((t) => t.name == promo.plan)
        .firstOrNull;
    final plan = tier == null ? 'Noa Plus' : NoaPlanLabels.tierName(tier);
    LocalNotification.showSuccess(
      "Thanks for connecting Halo! You've unlocked a free week of $plan.",
      duration: const Duration(seconds: 6),
    );
    unawaited(_ref.read(quotaNotifierProvider.notifier).refreshFromServer());
    unawaited(_ref.read(noaEntitlementNotifierProvider.notifier).refresh());
  }
}

/// The reporter's clock (tests move it past the report window).
final haloReportClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final haloConnectionReporterProvider = Provider<HaloConnectionReporter>((ref) {
  final reporter = HaloConnectionReporter(
    ref,
    now: ref.read(haloReportClockProvider),
  );
  // Signed in with a Halo already connected: report now, not at the next
  // connection.
  ref.listen<String?>(currentUserIdProvider, (prev, next) {
    if (next != null && next.isNotEmpty && next != prev) {
      reporter.onSignedIn();
    }
  });
  ref.listen(connectedBluetoothDeviceProvider, (_, device) {
    if (device == null) {
      reporter.onDisconnected();
    }
  });
  ref.onDispose(reporter.dispose);
  return reporter;
});
