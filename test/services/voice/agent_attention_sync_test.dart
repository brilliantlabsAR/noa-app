import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/agent_attention_sync.dart';

void main() {
  group('parseState', () {
    test('reads compact JSON', () {
      expect(
        AgentAttentionSync.parseState('{"state":"conversing"}'),
        AgentAttentionState.conversing,
      );
      expect(
        AgentAttentionSync.parseState('{"state":"capturing"}'),
        AgentAttentionState.capturing,
      );
    });

    test('reads spaced JSON', () {
      expect(
        AgentAttentionSync.parseState('{"state": "conversing"}'),
        AgentAttentionState.conversing,
      );
    });

    test('null on transport failure', () {
      expect(
        AgentAttentionSync.parseState('[RPC] Not connected to room'),
        isNull,
      );
      expect(AgentAttentionSync.parseState('RPC Error: code=1501'), isNull);
    });

    test('fromValue maps wire strings', () {
      expect(
        AgentAttentionState.fromValue('conversing'),
        AgentAttentionState.conversing,
      );
      expect(
        AgentAttentionState.fromValue('capturing'),
        AgentAttentionState.capturing,
      );
      expect(AgentAttentionState.fromValue('nope'), isNull);
    });

    test('null on empty / unrelated body', () {
      expect(AgentAttentionSync.parseState('OK'), isNull);
      expect(AgentAttentionSync.parseState(''), isNull);
    });
  });

  group('needsRpc / invalidate', () {
    test('needs RPC until a matching ack', () {
      final sync = AgentAttentionSync();
      expect(sync.needsRpc(AgentAttentionState.conversing), isTrue);

      final seq = sync.beginSend();
      sync.applySuccess(
        seq: seq,
        requested: AgentAttentionState.conversing,
        rawResult: '{"state":"conversing"}',
      );

      expect(sync.acked, AgentAttentionState.conversing);
      expect(sync.needsRpc(AgentAttentionState.conversing), isFalse);
      expect(sync.needsRpc(AgentAttentionState.capturing), isTrue);
    });

    test('invalidate forces a resend after reconnect', () {
      final sync = AgentAttentionSync();
      sync.setDesired(AgentAttentionState.conversing);
      sync.applySuccess(
        seq: sync.beginSend(),
        requested: AgentAttentionState.conversing,
        rawResult: '{"state":"conversing"}',
      );
      sync.invalidate();

      expect(sync.acked, isNull);
      expect(sync.desired, AgentAttentionState.conversing);
      expect(sync.needsRpc(AgentAttentionState.conversing), isTrue);
    });
  });

  group('stale responses', () {
    test('late older ack does not overwrite a newer state', () {
      final sync = AgentAttentionSync();
      final conversingSeq = sync.beginSend();
      final capturingSeq = sync.beginSend();

      sync.applySuccess(
        seq: capturingSeq,
        requested: AgentAttentionState.capturing,
        rawResult: '{"state":"capturing"}',
      );
      final appliedLate = sync.applySuccess(
        seq: conversingSeq,
        requested: AgentAttentionState.conversing,
        rawResult: '{"state":"conversing"}',
      );

      expect(appliedLate, isFalse);
      expect(sync.acked, AgentAttentionState.capturing);
    });

    test('falls back to requested state when body has no state field', () {
      final sync = AgentAttentionSync();
      sync.applySuccess(
        seq: sync.beginSend(),
        requested: AgentAttentionState.conversing,
        rawResult: 'OK',
      );
      expect(sync.acked, AgentAttentionState.conversing);
    });
  });
}
