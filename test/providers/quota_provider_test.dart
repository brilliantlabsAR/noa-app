import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/providers/quota_provider.dart';

void main() {
  _persistenceTests();
  _serverTotalTests();
  group('isByokStartupAgent', () {
    test('detects OpenAI and Gemini realtime agents', () {
      expect(isByokStartupAgent('NoaRealtimeOpenAI'), isTrue);
      expect(isByokStartupAgent('NoaRealtimeOpenAILuke'), isTrue);
      expect(isByokStartupAgent('NoaRealtimeGemini'), isTrue);
      expect(isByokStartupAgent('NoaClassic'), isFalse);
    });
  });

  group('QuotaState', () {
    test('shouldBlockClientInputs false for BYOK even when exceeded', () {
      const state = QuotaState(usage: 1.2, exceeded: true, isByokSession: true);
      expect(state.shouldBlockClientInputs, isFalse);
    });

    test('shouldBlockClientInputs true for Classic when exceeded', () {
      const state = QuotaState(usage: 1.1, exceeded: true);
      expect(state.shouldBlockClientInputs, isTrue);
    });
  });

  group('QuotaNotifier', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('configureSession uses agent_name for BYOK detection', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: 'NoaRealtimeOpenAI');
      expect(container.read(quotaNotifierProvider).isByokSession, isTrue);
    });

    test('configureSession defaults empty agent to NoaClassic', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: '');
      expect(container.read(quotaNotifierProvider).isByokSession, isFalse);
    });

    test('clears exceeded when usage drops after UTC reset', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: 'NoaClassic');

      notifier.updateFromAttribute('{"usage": 1.05}');
      expect(container.read(quotaNotifierProvider).exceeded, isTrue);

      notifier.updateFromAttribute('{"usage": 0.2}');
      expect(container.read(quotaNotifierProvider).exceeded, isFalse);
      expect(
        container.read(quotaNotifierProvider).shouldBlockClientInputs,
        isFalse,
      );
    });

    test('BYOK: a refusal is recorded, only voice stays open', () {
      // BYOK pays for the assistant's model only; NPC images, story and
      // cloud AI steps still count against the daily limit.
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: 'NoaRealtimeOpenAI');

      notifier.markExceeded();
      final state = container.read(quotaNotifierProvider);
      expect(state.exceeded, isTrue);
      expect(state.isOverDailyLimit, isTrue);
      expect(state.shouldBlockClientInputs, isFalse);
    });

    test('BYOK: over the limit from the server gates paid features', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: 'NoaRealtimeGemini');
      notifier.updateFromAttribute('{"usage": 1.2}');

      final state = container.read(quotaNotifierProvider);
      expect(state.isOverDailyLimit, isTrue);
      expect(state.shouldBlockClientInputs, isFalse);
    });
  });
}

void _persistenceTests() {
  group('QuotaSnapshot', () {
    final now = DateTime(2026, 9, 13, 12);

    test('fresh for the same user inside 24 h', () {
      final snap = QuotaSnapshot(
        userId: 'u1',
        usage: 0.818,
        exceeded: false,
        savedAt: now.subtract(const Duration(hours: 3)),
      );
      expect(snap.isFreshFor(userId: 'u1', now: now), isTrue);
    });

    test('stale once its reset time has passed', () {
      // Over the limit at 23:00, app opened at 00:30 on a weak connection:
      // yesterday's "over limit" must not block before the refresh lands.
      final snap = QuotaSnapshot(
        userId: 'u1',
        usage: 1.0,
        exceeded: true,
        savedAt: now.subtract(const Duration(minutes: 90)),
        resetsAt: now.subtract(const Duration(minutes: 30)),
      );
      expect(snap.isFreshFor(userId: 'u1', now: now), isFalse);

      final beforeReset = QuotaSnapshot(
        userId: 'u1',
        usage: 1.0,
        exceeded: true,
        savedAt: now.subtract(const Duration(minutes: 30)),
        resetsAt: now.add(const Duration(minutes: 30)),
      );
      expect(beforeReset.isFreshFor(userId: 'u1', now: now), isTrue);
    });

    test('stale for another user, a missing user, or after 24 h', () {
      final snap = QuotaSnapshot(
        userId: 'u1',
        usage: 0.5,
        exceeded: false,
        savedAt: now.subtract(const Duration(hours: 25)),
      );
      expect(snap.isFreshFor(userId: 'u1', now: now), isFalse);
      final recent = QuotaSnapshot(
        userId: 'u1',
        usage: 0.5,
        exceeded: false,
        savedAt: now,
      );
      expect(recent.isFreshFor(userId: 'u2', now: now), isFalse);
      expect(recent.isFreshFor(userId: null, now: now), isFalse);
    });

    test('round-trips through JSON and rejects junk', () {
      final updatedAt = DateTime.utc(2026, 9, 13, 11);
      final snap = QuotaSnapshot(
        userId: 'u1',
        usage: 0.14,
        exceeded: true,
        savedAt: now,
        plan: 'plus',
        updatedAt: updatedAt,
      );
      final parsed = QuotaSnapshot.tryParse(jsonEncode(snap.toJson()));
      expect(parsed, isNotNull);
      expect(parsed!.userId, 'u1');
      expect(parsed.usage, closeTo(0.14, 1e-9));
      expect(parsed.exceeded, isTrue);
      expect(parsed.savedAt, now);
      expect(parsed.plan, 'plus');
      expect(parsed.updatedAt, updatedAt);
      expect(QuotaSnapshot.tryParse(null), isNull);
      expect(QuotaSnapshot.tryParse('not json'), isNull);
      expect(QuotaSnapshot.tryParse('{"usage": 0.2}'), isNull);
    });
  });

  group('QuotaNotifier across sessions', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('configureSession keeps the daily usage on reconnect', () {
      // Field: 80% shown, reconnect, gauge dropped to 0% until the new
      // agent published again — and after the rejoin it never did.
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.configureSession(agentName: 'NoaClassic');
      notifier.updateFromAttribute('{"usage": 0.818}');
      notifier.configureSession(agentName: 'NoaClassic');
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.818, 1e-9));
      expect(container.read(quotaNotifierProvider).isByokSession, isFalse);
    });

    test('configureSession still switches the BYOK flag', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.updateFromAttribute('{"usage": 0.3}');
      notifier.configureSession(agentName: 'NoaRealtimeGemini');
      final state = container.read(quotaNotifierProvider);
      expect(state.isByokSession, isTrue);
      expect(state.usage, closeTo(0.3, 1e-9));
    });
  });

  group('QuotaNotifier storage', () {
    late _MemoryQuotaStore memory;

    setUp(() {
      memory = _MemoryQuotaStore(userId: 'user-42');
      QuotaNotifier.store = memory;
    });

    tearDown(() {
      QuotaNotifier.store = _MemoryQuotaStore(userId: null);
    });

    test('restores the last usage for the same user on a fresh container', () {
      final first = ProviderContainer();
      first
          .read(quotaNotifierProvider.notifier)
          .updateFromAttribute('{"usage": 0.818}');
      first.dispose();

      final second = ProviderContainer();
      expect(second.read(quotaNotifierProvider).usage, closeTo(0.818, 1e-9));
      second.dispose();

      // Another user never inherits it.
      memory.userId = 'user-99';
      final third = ProviderContainer();
      expect(third.read(quotaNotifierProvider).usage, 0);
      third.dispose();
    });

    test('reset forgets the stored snapshot', () async {
      final c = ProviderContainer();
      c
          .read(quotaNotifierProvider.notifier)
          .updateFromAttribute('{"usage": 0.5}');
      expect(memory.raw, isNotNull);
      c.read(quotaNotifierProvider.notifier).reset();
      await Future<void>.delayed(Duration.zero);
      expect(memory.raw, isNull);
      c.dispose();
    });
  });
}

void _serverTotalTests() {
  group('QuotaNotifier server totals', () {
    late ProviderContainer container;
    late _MemoryQuotaStore memory;
    final tomorrow = DateTime.now().toUtc().add(const Duration(hours: 6));

    // Without [updatedAt] the body has no `updated_at`, like a server
    // before the field existed.
    Map<String, dynamic> total(
      double usage, {
      DateTime? resetsAt,
      String? plan,
      DateTime? updatedAt,
    }) => {
      'type': 'quota.updated',
      'usage': usage,
      'exceeded': usage >= 1.0,
      'resets_at': (resetsAt ?? tomorrow).toIso8601String(),
      'plan': ?plan,
      if (updatedAt != null) 'updated_at': updatedAt.toIso8601String(),
    };

    setUp(() {
      memory = _MemoryQuotaStore(userId: 'user-42');
      QuotaNotifier.store = memory;
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
      QuotaNotifier.store = _MemoryQuotaStore(userId: null);
    });

    test('socket total replaces a stale agent value', () {
      // Field: agent said 73%, NPC images took the day to 130%.
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.updateFromAttribute('{"usage": 0.731}');
      notifier.applyServerQuota(total(1.304), source: 'ws');
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(1.304, 1e-9));
      expect(state.exceeded, isTrue);
    });

    test('an older lower reading before the reset is ignored', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota(total(1.04), source: 'http');
      notifier.updateFromAttribute('{"usage": 0.73}');
      notifier.applyServerQuota(total(0.9), source: 'ws');
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(1.04, 1e-9));
      expect(state.exceeded, isTrue);
    });

    test('a lower value for the next day is taken', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota(total(1.04), source: 'http');
      notifier.applyServerQuota(
        total(0.02, resetsAt: tomorrow.add(const Duration(days: 1))),
        source: 'ws',
      );
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(0.02, 1e-9));
      expect(state.exceeded, isFalse);
    });

    test('after the reset time any value is taken', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota(
        total(
          1.04,
          resetsAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
        source: 'http',
      );
      notifier.updateFromAttribute('{"usage": 0.1}');
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.1, 1e-9));
    });

    test('a plan upgrade lets the lower fraction through', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota(total(1.04), source: 'http');
      notifier.clearExceededAfterUpgrade();
      notifier.applyServerQuota(total(0.11), source: 'http');
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(0.11, 1e-9));
      expect(state.exceeded, isFalse);
    });

    test('reads a data-wrapped body and ignores one without usage', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota({'data': total(0.4)}, source: 'http');
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.4, 1e-9));
      notifier.applyServerQuota({
        'errorCode': 'quota_unavailable',
      }, source: 'http');
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.4, 1e-9));
    });

    test('an older updated_at is ignored even when higher', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      final t0 = DateTime.utc(2026, 11, 11, 10);
      notifier.applyServerQuota(
        total(0.4, plan: 'free', updatedAt: t0),
        source: 'ws',
      );
      notifier.applyServerQuota(
        total(0.9, plan: 'free', updatedAt: t0.subtract(_minute)),
        source: 'http',
      );
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.4, 1e-9));
    });

    test('a new plan starts fresh without an upgrade call', () {
      // Airwallex, an override or another device's purchase: the app never
      // saw the upgrade, only the plan in the next reading.
      final notifier = container.read(quotaNotifierProvider.notifier);
      final t0 = DateTime.utc(2026, 11, 11, 10);
      notifier.applyServerQuota(
        total(1.04, plan: 'free', updatedAt: t0),
        source: 'http',
      );
      notifier.applyServerQuota(
        total(0.11, plan: 'pro', updatedAt: t0.add(_minute)),
        source: 'ws',
      );
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(0.11, 1e-9));
      expect(state.exceeded, isFalse);
    });

    test('a stale agent re-sending the old plan does not block again', () {
      // Build 104: after an upgrade the agent re-sent the old plan's 1.0
      // and the app stayed blocked until the daily reset.
      final notifier = container.read(quotaNotifierProvider.notifier);
      final t0 = DateTime.utc(2026, 11, 11, 10);
      notifier.updateFromAttribute(
        jsonEncode({
          'usage': 1.0,
          'plan': 'free',
          'updated_at': t0.toIso8601String(),
        }),
      );
      notifier.clearExceededAfterUpgrade();
      notifier.applyServerQuota(
        total(0.12, plan: 'pro', updatedAt: t0.add(_minute)),
        source: 'http',
      );
      notifier.updateFromAttribute(
        jsonEncode({
          'usage': 1.0,
          'plan': 'free',
          'updated_at': t0.toIso8601String(),
        }),
      );
      final state = container.read(quotaNotifierProvider);
      expect(state.usage, closeTo(0.12, 1e-9));
      expect(state.exceeded, isFalse);
    });

    test('same plan and day keeps the highest', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      final t0 = DateTime.utc(2026, 11, 11, 10);
      notifier.applyServerQuota(
        total(0.6, plan: 'pro', updatedAt: t0),
        source: 'http',
      );
      notifier.applyServerQuota(
        total(0.5, plan: 'pro', updatedAt: t0.add(_minute)),
        source: 'ws',
      );
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.6, 1e-9));
    });

    test('reads updated_at with a +00:00 suffix', () {
      final notifier = container.read(quotaNotifierProvider.notifier);
      notifier.applyServerQuota({
        ...total(0.4, plan: 'free'),
        'updated_at': '2026-11-11T10:00:00.000000+00:00',
      }, source: 'http');
      notifier.applyServerQuota({
        ...total(0.9, plan: 'free'),
        'updated_at': '2026-11-11T09:59:00Z',
      }, source: 'ws');
      expect(container.read(quotaNotifierProvider).usage, closeTo(0.4, 1e-9));
    });

    test('plan and updated_at survive a restart', () {
      final t0 = DateTime.utc(2026, 11, 11, 10);
      container
          .read(quotaNotifierProvider.notifier)
          .applyServerQuota(
            total(0.3, plan: 'pro', updatedAt: t0),
            source: 'http',
          );
      final next = ProviderContainer();
      final notifier = next.read(quotaNotifierProvider.notifier);
      notifier.updateFromAttribute(
        jsonEncode({
          'usage': 1.0,
          'plan': 'free',
          'updated_at': t0.subtract(_minute).toIso8601String(),
        }),
      );
      expect(next.read(quotaNotifierProvider).usage, closeTo(0.3, 1e-9));
      next.dispose();
    });

    test('the reset time survives a restart', () {
      container
          .read(quotaNotifierProvider.notifier)
          .applyServerQuota(total(1.04), source: 'http');
      final next = ProviderContainer();
      next
          .read(quotaNotifierProvider.notifier)
          .updateFromAttribute('{"usage": 0.5}');
      expect(next.read(quotaNotifierProvider).usage, closeTo(1.04, 1e-9));
      next.dispose();
    });
  });
}

const _minute = Duration(minutes: 1);

class _MemoryQuotaStore implements QuotaSnapshotStore {
  _MemoryQuotaStore({required this.userId});

  String? userId;
  String? raw;

  @override
  String? get currentUserId => userId;

  @override
  String? readRaw() => raw;

  @override
  Future<void> writeRaw(String value) async {
    raw = value;
  }

  @override
  Future<void> delete() async {
    raw = null;
  }
}
