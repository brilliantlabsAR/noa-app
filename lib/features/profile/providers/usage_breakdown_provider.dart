import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/features/profile/models/usage_today.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'usage_breakdown_provider.g.dart';

final _log = Logger('UsageBreakdown');

/// Signed-in user, to drop a reply that lands after a sign-out or account
/// switch (same check as [QuotaNotifier]'s own fetch).
String? _currentUserId() {
  try {
    return CachedUserIdentityStore.read()?.userId;
  } catch (_) {
    return null;
  }
}

/// Whether this server has `GET /api/users/me/usage/today/`. Null until a
/// reading says so; false after a 404 (route not deployed there). Settings
/// offers the breakdown only when true, so until then the bar is unchanged.
@Riverpod(keepAlive: true)
class UsageTodayAvailable extends _$UsageTodayAvailable {
  Future<void>? _probe;

  @override
  bool? build() => null;

  void markAvailable() {
    if (state != true) {
      state = true;
    }
  }

  void markUnavailable() {
    if (state != false) {
      _log.info('[USAGE] usage/today not on this server — breakdown off');
      state = false;
    }
  }

  /// One request while unknown. Any reply from the route (200 or 503)
  /// means it exists; network errors leave it unknown for the next try.
  Future<void> probeIfUnknown() {
    if (state != null) {
      return Future<void>.value();
    }
    return _probe ??= _runProbe().whenComplete(() => _probe = null);
  }

  Future<void> _runProbe() async {
    final userId = _currentUserId();
    try {
      final json = await ref.read(profileRepositoryProvider).fetchUsageToday();
      if (!ref.mounted) {
        return;
      }
      markAvailable();
      if (_currentUserId() != userId) {
        return;
      }
      ref
          .read(quotaNotifierProvider.notifier)
          .applyServerQuota(json, source: 'usage');
    } on ApiException catch (e) {
      if (!ref.mounted) {
        return;
      }
      if (e.statusCode == 404) {
        markUnavailable();
      } else if (e.statusCode == 503) {
        markAvailable();
      }
    } catch (e) {
      _log.info('[USAGE] probe failed: $e');
    }
  }
}

/// What the open breakdown shows.
@immutable
class UsageBreakdownState {
  const UsageBreakdownState({
    this.data,
    this.loading = false,
    this.stale = false,
  });

  /// Last good reading; kept on errors, never replaced by zeros.
  final UsageToday? data;
  final bool loading;

  /// The last refresh failed (503 or other): [data] may be behind.
  final bool stale;

  UsageBreakdownState copyWith({UsageToday? data, bool? loading, bool? stale}) {
    return UsageBreakdownState(
      data: data ?? this.data,
      loading: loading ?? this.loading,
      stale: stale ?? this.stale,
    );
  }
}

/// Today's usage by area. Auto-disposed: it fetches only while the
/// breakdown is open, then refreshes when the quota total moves, at most
/// once per [minRefreshInterval].
@riverpod
class UsageBreakdown extends _$UsageBreakdown {
  @visibleForTesting
  static Duration minRefreshInterval = const Duration(seconds: 10);

  Timer? _cooldown;
  bool _pending = false;
  bool _inFlight = false;

  @override
  UsageBreakdownState build() {
    ref.onDispose(() {
      _cooldown?.cancel();
      _cooldown = null;
    });
    ref.listen<double>(quotaNotifierProvider.select((q) => q.usage), (
      previous,
      next,
    ) {
      // Our own reading was just applied to the total: nothing new.
      final shown = state.data?.usage;
      if (shown != null && (next - shown).abs() < 1e-9) {
        return;
      }
      _requestRefresh();
    });
    Future.microtask(refresh);
    return const UsageBreakdownState(loading: true);
  }

  void _requestRefresh() {
    if (_inFlight || (_cooldown?.isActive ?? false)) {
      _pending = true;
      return;
    }
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_inFlight || !ref.mounted) {
      return;
    }
    _inFlight = true;
    _pending = false;
    _cooldown?.cancel();
    _cooldown = Timer(minRefreshInterval, _onCooldownEnd);
    if (!state.loading) {
      state = state.copyWith(loading: true);
    }
    final userId = _currentUserId();
    try {
      final json = await ref.read(profileRepositoryProvider).fetchUsageToday();
      if (!ref.mounted) {
        return;
      }
      if (_currentUserId() != userId) {
        state = state.copyWith(loading: false);
        return;
      }
      final parsed = UsageToday.tryParse(json);
      ref.read(usageTodayAvailableProvider.notifier).markAvailable();
      if (parsed == null) {
        _log.warning('[USAGE] usage/today without usage: keys=${json.keys}');
        state = state.copyWith(loading: false, stale: true);
        return;
      }
      state = UsageBreakdownState(data: parsed);
      ref
          .read(quotaNotifierProvider.notifier)
          .applyServerQuota(json, source: 'usage');
    } on ApiException catch (e) {
      if (!ref.mounted) {
        return;
      }
      if (e.statusCode == 404) {
        ref.read(usageTodayAvailableProvider.notifier).markUnavailable();
      }
      _log.info(
        '[USAGE] GET usage/today failed status=${e.statusCode} '
        'code=${e.errorCode} — keeping last numbers',
      );
      state = state.copyWith(loading: false, stale: true);
    } catch (e) {
      if (!ref.mounted) {
        return;
      }
      _log.warning('[USAGE] GET usage/today failed: $e — keeping last numbers');
      state = state.copyWith(loading: false, stale: true);
    } finally {
      _inFlight = false;
      // A change arrived during a fetch slower than the cooldown.
      if (_pending && ref.mounted && !(_cooldown?.isActive ?? false)) {
        unawaited(refresh());
      }
    }
  }

  void _onCooldownEnd() {
    if (_pending && ref.mounted) {
      unawaited(refresh());
    }
  }
}
