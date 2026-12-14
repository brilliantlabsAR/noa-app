import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'quota_provider.g.dart';

/// True when [agentName] is a BYOK realtime assistant (suffixes allowed).
bool isByokStartupAgent(String agentName) {
  return agentName.startsWith('NoaRealtimeOpenAI') ||
      agentName.startsWith('NoaRealtimeGemini');
}

/// The user's daily quota, from the LiveKit agent attribute `quota`, the
/// realtime socket's `quota.updated`, or `GET /api/users/me/quota/`.
///
/// `usage` is `cost_used_today / cost_limit_today` in `[0.0, 1.0+]`; all
/// three sources report the same total. `exceeded` is `usage >= 1` or a
/// `quota_exceeded` refusal.
///
/// In BYOK sessions the agent keeps reporting quota but hosted LLM cost does not
/// block the user — [shouldBlockClientInputs] is false when [isByokSession].
class QuotaState {
  final double usage;
  final bool exceeded;
  final bool isByokSession;

  const QuotaState({
    required this.usage,
    required this.exceeded,
    this.isByokSession = false,
  });

  bool get isUnlimited => usage == 0.0 && !exceeded;

  bool get isNearLimit => !exceeded && usage >= 0.85;

  /// Over the daily limit for anything we pay for: NPC images, story, cloud
  /// AI steps in programs, tool calls. BYOK does not exempt these; the
  /// server total already leaves out what the user's own key paid.
  bool get isOverDailyLimit => exceeded;

  /// Voice gate only (wake word, chat to the assistant, agent photo frames):
  /// in a BYOK session the assistant's model runs on the user's own key.
  bool get shouldBlockClientInputs => exceeded && !isByokSession;

  QuotaState copyWith({double? usage, bool? exceeded, bool? isByokSession}) {
    return QuotaState(
      usage: usage ?? this.usage,
      exceeded: exceeded ?? this.exceeded,
      isByokSession: isByokSession ?? this.isByokSession,
    );
  }
}

/// Last quota the agent reported, stored so the gauge keeps showing it
/// between LiveKit sessions and across app restarts. Usage is a daily
/// backend figure, not a per-session one, so a reconnect must not zero it.
class QuotaSnapshot {
  const QuotaSnapshot({
    required this.userId,
    required this.usage,
    required this.exceeded,
    required this.savedAt,
    this.resetsAt,
    this.plan,
    this.updatedAt,
  });

  final String userId;
  final double usage;
  final bool exceeded;
  final DateTime savedAt;

  /// Next daily reset the server reported; null when only the agent spoke.
  final DateTime? resetsAt;

  /// Plan the shown usage belongs to (`free`, `plus`, `pro`, `max`).
  final String? plan;

  /// Server time of the shown reading (`updated_at`).
  final DateTime? updatedAt;

  /// Older than this is discarded: the daily quota has certainly reset and
  /// the agent's first attribute of the new session will replace it anyway.
  static const maxAge = Duration(hours: 24);

  bool isFreshFor({required String? userId, required DateTime now}) {
    if (userId == null || userId.isEmpty || userId != this.userId) {
      return false;
    }
    // Past the reset the server has zeroed the day: an "over limit" kept
    // from yesterday would block until the first refresh lands.
    final resetsAt = this.resetsAt;
    if (resetsAt != null && !now.isBefore(resetsAt)) {
      return false;
    }
    final age = now.difference(savedAt);
    return !age.isNegative && age <= maxAge;
  }

  Map<String, Object> toJson() => {
    'userId': userId,
    'usage': usage,
    'exceeded': exceeded,
    'savedAtMs': savedAt.millisecondsSinceEpoch,
    if (resetsAt != null) 'resetsAtMs': resetsAt!.millisecondsSinceEpoch,
    'plan': ?plan,
    if (updatedAt != null) 'updatedAtMs': updatedAt!.millisecondsSinceEpoch,
  };

  static QuotaSnapshot? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final userId = decoded['userId'];
      final usage = decoded['usage'];
      final savedAtMs = decoded['savedAtMs'];
      if (userId is! String || usage is! num || savedAtMs is! int) {
        return null;
      }
      final resetsAtMs = decoded['resetsAtMs'];
      final plan = decoded['plan'];
      final updatedAtMs = decoded['updatedAtMs'];
      return QuotaSnapshot(
        userId: userId,
        usage: usage.toDouble(),
        exceeded: decoded['exceeded'] == true,
        savedAt: DateTime.fromMillisecondsSinceEpoch(savedAtMs),
        resetsAt: resetsAtMs is int
            ? DateTime.fromMillisecondsSinceEpoch(resetsAtMs)
            : null,
        plan: plan is String && plan.isNotEmpty ? plan : null,
        updatedAt: updatedAtMs is int
            ? DateTime.fromMillisecondsSinceEpoch(updatedAtMs, isUtc: true)
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Where the snapshot lives and whose it is. Default is MMKV-backed
/// [AppStorage] plus the cached user identity; tests swap an in-memory one.
abstract class QuotaSnapshotStore {
  String? get currentUserId;
  String? readRaw();
  Future<void> writeRaw(String raw);
  Future<void> delete();
}

class _AppStorageQuotaSnapshotStore implements QuotaSnapshotStore {
  const _AppStorageQuotaSnapshotStore();

  @override
  String? get currentUserId {
    try {
      return CachedUserIdentityStore.read()?.userId;
    } catch (_) {
      return null;
    }
  }

  @override
  String? readRaw() {
    try {
      return AppStorage.instance.getString(StorageKeys.quotaSnapshot);
    } catch (_) {
      // Storage not initialised (early boot): start empty.
      return null;
    }
  }

  @override
  Future<void> writeRaw(String raw) async {
    try {
      await AppStorage.instance.setString(StorageKeys.quotaSnapshot, raw);
    } catch (_) {}
  }

  @override
  Future<void> delete() async {
    try {
      await AppStorage.instance.delete(StorageKeys.quotaSnapshot);
    } catch (_) {}
  }
}

@Riverpod(keepAlive: true)
class QuotaNotifier extends _$QuotaNotifier {
  static final _log = Logger('QuotaNotifier');

  /// Persistence seam. Replace in tests; production uses app storage.
  @visibleForTesting
  static QuotaSnapshotStore store = const _AppStorageQuotaSnapshotStore();

  /// Next daily reset from the server. Until then usage only goes up, so a
  /// lower value is an older reading (the agent, socket and HTTP race) and
  /// is ignored. Null = no server reading yet: every value is taken.
  DateTime? _resetsAt;

  /// Plan of the shown usage. A reading for another plan is measured
  /// against another limit, so it replaces the value even when lower.
  String? _plan;

  /// Server time (`updated_at`) of the shown reading. All sources share the
  /// server clock, so an earlier one is an out-of-order reading.
  DateTime? _updatedAt;

  Future<void>? _refreshInFlight;

  @override
  QuotaState build() {
    final restored = _restore();
    _resetsAt = restored?.resetsAt;
    _plan = restored?.plan;
    _updatedAt = restored?.updatedAt;
    if (restored != null) {
      _log.info(
        '[QUOTA] Restored usage=${restored.usage.toStringAsFixed(4)} '
        'exceeded=${restored.exceeded} from previous session',
      );
      return QuotaState(usage: restored.usage, exceeded: restored.exceeded);
    }
    return const QuotaState(usage: 0, exceeded: false);
  }

  /// Called when a LiveKit token is issued. Records whether this session
  /// uses BYOK realtime assistants. Usage is kept: it is the user's daily
  /// figure, and zeroing it here showed 0% after every reconnect until the
  /// agent's next attribute arrived.
  void configureSession({required String agentName}) {
    final resolved = agentName.isNotEmpty ? agentName : 'NoaClassic';
    final byok = isByokStartupAgent(resolved);
    state = state.copyWith(isByokSession: byok);
    _log.info(
      '[QUOTA] Session configured byok=$byok agent=$resolved '
      '(usage kept at ${state.usage.toStringAsFixed(4)})',
    );
  }

  /// Parse agent attribute value: `{"usage": 0.347, "plan": "pro",
  /// "updated_at": "..."}`; `exceeded` may also be present.
  void updateFromAttribute(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) {
        return;
      }
      final usage = (decoded['usage'] as num?)?.toDouble() ?? 0.0;
      final explicitExceeded = decoded['exceeded'] as bool?;
      // Do not stick exceeded across attribute updates — usage can drop after
      // midnight UTC reset while the app stays open.
      final exceeded = explicitExceeded ?? usage >= 1.0;
      final plan = _planOf(decoded['plan']);
      final updatedAt = _timeOf(decoded['updated_at']);
      if (_isOutOfOrder(updatedAt)) {
        _log.info(
          '[QUOTA] agent usage=${usage.toStringAsFixed(4)} plan=$plan '
          'updatedAt=${updatedAt?.toIso8601String()} older than shown — ignored',
        );
        return;
      }
      if (!_isPlanChange(plan) && _isOlderReading(usage, nextResetsAt: null)) {
        _log.info(
          '[QUOTA] agent usage=${usage.toStringAsFixed(4)} below '
          '${state.usage.toStringAsFixed(4)} before reset — kept higher',
        );
        return;
      }
      _remember(plan: plan, updatedAt: updatedAt);
      _log.info(
        '[QUOTA] usage=${usage.toStringAsFixed(4)} exceeded=$exceeded '
        'plan=$_plan byok=${state.isByokSession}',
      );
      state = QuotaState(
        usage: usage.clamp(0.0, double.infinity),
        exceeded: exceeded,
        isByokSession: state.isByokSession,
      );
      _persist();
    } catch (e) {
      _log.warning('[QUOTA] Failed to parse attribute: $e');
    }
  }

  /// Total from the realtime `quota.updated` message or
  /// `GET /api/users/me/quota/`:
  /// `{usage, exceeded, plan, resets_at, updated_at}`.
  void applyServerQuota(Map<String, dynamic> json, {required String source}) {
    final inner = json['data'];
    final body = json['usage'] == null && inner is Map
        ? inner.cast<String, dynamic>()
        : json;
    final usage = (body['usage'] as num?)?.toDouble();
    if (usage == null) {
      _log.warning('[QUOTA] $source without usage: keys=${body.keys}');
      return;
    }
    final exceeded = body['exceeded'] as bool? ?? usage >= 1.0;
    final resetsAt = _timeOf(body['resets_at']);
    final plan = _planOf(body['plan']);
    final updatedAt = _timeOf(body['updated_at']);
    if (_isOutOfOrder(updatedAt)) {
      _log.info(
        '[QUOTA] $source usage=${usage.toStringAsFixed(4)} plan=$plan '
        'updatedAt=${updatedAt?.toIso8601String()} older than shown — ignored',
      );
      return;
    }
    final older =
        !_isPlanChange(plan) && _isOlderReading(usage, nextResetsAt: resetsAt);
    if (resetsAt != null) {
      _resetsAt = resetsAt;
    }
    if (older) {
      _log.info(
        '[QUOTA] $source usage=${usage.toStringAsFixed(4)} below '
        '${state.usage.toStringAsFixed(4)} before reset — kept higher',
      );
      _persist();
      return;
    }
    _remember(plan: plan, updatedAt: updatedAt);
    _log.info(
      '[QUOTA] $source usage=${usage.toStringAsFixed(4)} exceeded=$exceeded '
      'plan=$_plan resetsAt=${resetsAt?.toIso8601String()}',
    );
    state = QuotaState(
      usage: usage.clamp(0.0, double.infinity),
      exceeded: exceeded,
      isByokSession: state.isByokSession,
    );
    _persist();
  }

  /// Reads today's total over HTTP (app open, resume, before a costly
  /// action). On failure — including 503 `quota_unavailable` — the last
  /// value stays; it is never treated as zero. Concurrent calls share one
  /// request.
  Future<void> refreshFromServer() {
    final inFlight = _refreshInFlight;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _fetchFromServer();
    _refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
  }

  Future<void> _fetchFromServer() async {
    final userId = store.currentUserId;
    try {
      final json = await ref.read(profileRepositoryProvider).fetchQuota();
      if (!ref.mounted || store.currentUserId != userId) {
        return;
      }
      applyServerQuota(json, source: 'http');
    } on ApiException catch (e) {
      _log.info(
        '[QUOTA] GET quota failed status=${e.statusCode} '
        'code=${e.errorCode} — keeping last value',
      );
    } catch (e) {
      _log.warning('[QUOTA] GET quota failed: $e — keeping last value');
    }
  }

  /// True when [usage] is lower than what is shown and the day has not
  /// reset: an out-of-order reading to ignore. A later [nextResetsAt] than
  /// the stored one means a new day, where lower is correct.
  bool _isOlderReading(double usage, {required DateTime? nextResetsAt}) {
    final resetsAt = _resetsAt;
    if (resetsAt == null || usage >= state.usage) {
      return false;
    }
    if (!DateTime.now().isBefore(resetsAt)) {
      _resetsAt = null;
      return false;
    }
    if (nextResetsAt != null && nextResetsAt.isAfter(resetsAt)) {
      return false;
    }
    return true;
  }

  /// True when [updatedAt] is earlier than the shown reading's server time.
  /// Readings without `updated_at` (older servers) are never dropped here.
  bool _isOutOfOrder(DateTime? updatedAt) {
    final shown = _updatedAt;
    return updatedAt != null && shown != null && updatedAt.isBefore(shown);
  }

  /// True when [plan] differs from the shown reading's plan: a new limit,
  /// so a lower fraction is correct (upgrade, Airwallex, override, another
  /// device's purchase).
  bool _isPlanChange(String? plan) {
    final shown = _plan;
    return plan != null && shown != null && plan != shown;
  }

  void _remember({required String? plan, required DateTime? updatedAt}) {
    if (plan != null) {
      _plan = plan;
    }
    if (updatedAt != null) {
      _updatedAt = updatedAt;
    }
  }

  static String? _planOf(Object? raw) {
    final plan = raw?.toString().trim().toLowerCase();
    return plan == null || plan.isEmpty ? null : plan;
  }

  /// ISO 8601 with `Z` or `+00:00` (both appear during the rollout).
  static DateTime? _timeOf(Object? raw) {
    if (raw == null) {
      return null;
    }
    return DateTime.tryParse(raw.toString());
  }

  /// A refusal (402 / `quota_exceeded`) is recorded in BYOK sessions too:
  /// paid features stop; only the voice gate ignores it there.
  void markExceeded({double? usage}) {
    final nextUsage = usage ?? (state.usage < 1.0 ? 1.0 : state.usage);
    _log.warning('[QUOTA] Daily limit exceeded (usage=$nextUsage)');
    state = QuotaState(
      usage: nextUsage,
      exceeded: true,
      isByokSession: state.isByokSession,
    );
    _persist();
  }

  /// The account moved to a bigger plan: let inputs through again. The usage
  /// fraction belonged to the old limit; the server still enforces the new
  /// one and [markExceeded] / the next agent attribute block again if needed.
  /// The new limit makes the fraction drop. Readings that carry `plan` are
  /// let through by the plan change itself, and a stale agent's old-plan
  /// reading is dropped by its older `updated_at`. Only when no source has
  /// sent a plan yet is the reset time cleared so the next lower reading
  /// is taken.
  void clearExceededAfterUpgrade() {
    if (_plan == null) {
      _resetsAt = null;
    }
    if (!state.exceeded) {
      return;
    }
    _log.info('[QUOTA] Plan upgraded — client block lifted');
    state = QuotaState(
      usage: state.usage,
      exceeded: false,
      isByokSession: state.isByokSession,
    );
    _persist();
  }

  /// Forget the quota entirely (user switch / sign-out). Session end must
  /// not call this — see [configureSession].
  void reset() {
    _resetsAt = null;
    _plan = null;
    _updatedAt = null;
    state = const QuotaState(usage: 0, exceeded: false);
    unawaited(store.delete());
  }

  QuotaSnapshot? _restore() {
    final snapshot = QuotaSnapshot.tryParse(store.readRaw());
    if (snapshot == null ||
        !snapshot.isFreshFor(
          userId: store.currentUserId,
          now: DateTime.now(),
        )) {
      return null;
    }
    return snapshot;
  }

  void _persist() {
    final userId = store.currentUserId;
    if (userId == null || userId.isEmpty) {
      return;
    }
    final snapshot = QuotaSnapshot(
      userId: userId,
      usage: state.usage,
      exceeded: state.exceeded,
      savedAt: DateTime.now(),
      resetsAt: _resetsAt,
      plan: _plan,
      updatedAt: _updatedAt,
    );
    unawaited(store.writeRaw(jsonEncode(snapshot.toJson())));
  }
}
