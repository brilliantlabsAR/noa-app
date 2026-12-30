import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/agent_attention_driver.dart';
import 'package:noa/services/voice/agent_attention_sync.dart';

/// Scripted transport: each send pops the next scripted response (or a
/// completer the test resolves later).
class _FakeTransport {
  final List<AgentAttentionState> sent = [];
  final List<bool> speakFlags = [];
  final List<Completer<String>> pending = [];
  final List<String Function(AgentAttentionState)> scripted = [];
  bool ready = true;
  final List<Duration> sleeps = [];

  Future<String> send(
    AgentAttentionState state, {
    required bool speakOnFailure,
  }) {
    sent.add(state);
    speakFlags.add(speakOnFailure);
    if (scripted.isNotEmpty) {
      return Future.value(scripted.removeAt(0)(state));
    }
    final c = Completer<String>();
    pending.add(c);
    return c.future;
  }

  Future<void> sleep(Duration d) async {
    sleeps.add(d);
  }

  AgentAttentionDriver driver({int maxAttempts = 3}) => AgentAttentionDriver(
    send: send,
    isTransportReady: () => ready,
    maxAttempts: maxAttempts,
    sleep: sleep,
  );
}

String _ack(AgentAttentionState s) => AgentAttentionSync.ackPayload(s);
String _fail(AgentAttentionState _) => '[RPC] set_attention failed: timeout';

void main() {
  group('AgentAttentionDriver', () {
    test('first request sends once and acks', () async {
      final t = _FakeTransport()..scripted.add(_ack);
      final d = t.driver();
      final r = await d.request(AgentAttentionState.conversing);
      expect(r, _ack(AgentAttentionState.conversing));
      expect(t.sent, [AgentAttentionState.conversing]);
      expect(d.acked, AgentAttentionState.conversing);
    });

    test('same state twice → one RPC', () async {
      final t = _FakeTransport()..scripted.add(_ack);
      final d = t.driver();
      await d.request(AgentAttentionState.capturing);
      await d.request(AgentAttentionState.capturing);
      expect(t.sent.length, 1);
    });

    test(
      'resend sends an acked state again, after what is in flight',
      () async {
        final t = _FakeTransport();
        final d = t.driver();
        unawaited(d.request(AgentAttentionState.capturing));
        final resent = d.resend(AgentAttentionState.capturing);
        expect(t.sent.length, 1);
        t.pending[0].complete(_ack(AgentAttentionState.capturing));
        await pumpEventQueue();
        expect(t.sent.length, 2);
        t.pending[1].complete(_ack(AgentAttentionState.capturing));
        expect(await resent, _ack(AgentAttentionState.capturing));
      },
    );

    test('resend gives way to a newer state', () async {
      final t = _FakeTransport()..scripted.add(_ack);
      final d = t.driver();
      await d.request(AgentAttentionState.conversing);
      await d.resend(AgentAttentionState.capturing);
      expect(t.sent, [AgentAttentionState.conversing]);
      expect(d.acked, AgentAttentionState.conversing);
    });

    test('flap during in-flight sends only latest afterwards', () async {
      final t = _FakeTransport();
      final d = t.driver();
      final f1 = d.request(AgentAttentionState.conversing);
      final f2 = d.request(AgentAttentionState.capturing);
      expect(identical(f1, f2), isTrue);
      expect(t.sent, [AgentAttentionState.conversing]);
      // First response arrives late; loop must now send capturing.
      t.pending[0].complete(_ack(AgentAttentionState.conversing));
      await Future<void>.delayed(Duration.zero);
      expect(t.sent, [
        AgentAttentionState.conversing,
        AgentAttentionState.capturing,
      ]);
      t.pending[1].complete(_ack(AgentAttentionState.capturing));
      expect(await f1, _ack(AgentAttentionState.capturing));
      expect(d.acked, AgentAttentionState.capturing);
    });

    test('transient failure retries with backoff then succeeds', () async {
      final t = _FakeTransport()..scripted.addAll([_fail, _fail, _ack]);
      final d = t.driver();
      final r = await d.request(AgentAttentionState.conversing);
      expect(r, _ack(AgentAttentionState.conversing));
      expect(t.sent.length, 3);
      expect(t.sleeps, [
        const Duration(milliseconds: 250),
        const Duration(milliseconds: 500),
      ]);
      // speakOnFailure only on the last attempt.
      expect(t.speakFlags, [false, false, true]);
    });

    test('exhausts attempts → failure, no infinite loop', () async {
      final t = _FakeTransport()..scripted.addAll([_fail, _fail, _fail]);
      final d = t.driver();
      final r = await d.request(AgentAttentionState.conversing);
      expect(AgentAttentionDriver.isFailure(r), isTrue);
      expect(t.sent.length, 3);
      expect(d.acked, isNull);
      expect(d.inFlight, isFalse);
    });

    test('failure superseded by new state does not count as failure', () async {
      final t = _FakeTransport();
      final d = t.driver(maxAttempts: 1);
      final f = d.request(AgentAttentionState.conversing);
      d.request(AgentAttentionState.capturing);
      t.pending[0].complete(_fail(AgentAttentionState.conversing));
      await Future<void>.delayed(Duration.zero);
      expect(t.sent.last, AgentAttentionState.capturing);
      t.pending[1].complete(_ack(AgentAttentionState.capturing));
      expect(await f, _ack(AgentAttentionState.capturing));
    });

    test('invalidate forces resend of same state', () async {
      final t = _FakeTransport()..scripted.addAll([_ack, _ack]);
      final d = t.driver();
      await d.request(AgentAttentionState.capturing);
      d.invalidate();
      expect(d.acked, isNull);
      expect(d.desired, AgentAttentionState.capturing);
      await d.request(AgentAttentionState.capturing);
      expect(t.sent.length, 2);
    });

    test('server disagreement re-sends once then stops', () async {
      final t = _FakeTransport()
        ..scripted.addAll([
          (_) => _ack(AgentAttentionState.capturing),
          (_) => _ack(AgentAttentionState.capturing),
        ]);
      final d = t.driver();
      final r = await d.request(AgentAttentionState.conversing);
      expect(t.sent.length, AgentAttentionDriver.maxServerDisagreements);
      expect(r, _ack(AgentAttentionState.capturing));
      expect(d.acked, AgentAttentionState.capturing);
    });

    test('ensure acks when transport ready', () async {
      final t = _FakeTransport()..scripted.add(_ack);
      final d = t.driver();
      final r = await d.ensure(AgentAttentionState.conversing);
      expect(r, AttentionEnsureResult.acked);
    });

    test('ensure waits for transport, then sends', () async {
      final t = _FakeTransport()
        ..ready = false
        ..scripted.add(_ack);
      final d = t.driver();
      // Sleep hook flips transport ready on the 2nd poll.
      var polls = 0;
      final driver = AgentAttentionDriver(
        send: t.send,
        isTransportReady: () => t.ready,
        sleep: (_) async {
          polls += 1;
          if (polls == 2) {
            t.ready = true;
          }
        },
      );
      final r = await driver.ensure(AgentAttentionState.conversing);
      expect(r, AttentionEnsureResult.acked);
      expect(polls, 2);
      expect(d.acked, isNull);
    });

    test('ensure transport never ready → transportUnavailable', () async {
      final t = _FakeTransport()..ready = false;
      final d = AgentAttentionDriver(
        send: t.send,
        isTransportReady: () => false,
        sleep: (_) async {},
      );
      final r = await d.ensure(
        AgentAttentionState.conversing,
        transportWait: const Duration(milliseconds: 1),
      );
      expect(r, AttentionEnsureResult.transportUnavailable);
      expect(t.sent, isEmpty);
      expect(d.desired, AgentAttentionState.conversing);
    });

    test('ensure superseded by newer state → superseded', () async {
      final t = _FakeTransport();
      final d = t.driver();
      final f = d.ensure(AgentAttentionState.conversing);
      // ensure() awaits the transport check before sending.
      await Future<void>.delayed(Duration.zero);
      expect(t.sent, [AgentAttentionState.conversing]);
      d.request(AgentAttentionState.capturing);
      t.pending[0].complete(_ack(AgentAttentionState.conversing));
      await Future<void>.delayed(Duration.zero);
      t.pending[1].complete(_ack(AgentAttentionState.capturing));
      expect(await f, AttentionEnsureResult.superseded);
    });

    test('ensure failed after retries → failed', () async {
      final t = _FakeTransport()..scripted.addAll([_fail, _fail, _fail]);
      final d = t.driver();
      final r = await d.ensure(AgentAttentionState.conversing);
      expect(r, AttentionEnsureResult.failed);
    });
  });
}
