import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/agent_rpc_client.dart';

void main() {
  group('AgentRpcClient commit_turn parsing', () {
    test('isCommitTurnCommitted recognizes committed status', () {
      expect(
        AgentRpcClient.isCommitTurnCommitted(
          '{"status":"committed","turn_seq":3}',
        ),
        isTrue,
      );
      expect(
        AgentRpcClient.isCommitTurnCommitted(
          '{"status": "committed", "turn_seq": 3}',
        ),
        isTrue,
      );
      expect(
        AgentRpcClient.isCommitTurnCommitted('{"status":"rejected"}'),
        isFalse,
      );
    });

    test('isCommitTurnRejected recognizes manual-mode rejection', () {
      expect(
        AgentRpcClient.isCommitTurnRejected(
          '{"status":"rejected","reason":"turn_detection_not_manual"}',
        ),
        isTrue,
      );
      expect(
        AgentRpcClient.isCommitTurnRejected('turn_detection_not_manual'),
        isTrue,
      );
      expect(
        AgentRpcClient.isCommitTurnRejected('{"status":"committed"}'),
        isFalse,
      );
    });

    test('isFailure recognizes transport-layer errors', () {
      expect(AgentRpcClient.isFailure('[RPC] Not connected to room'), isTrue);
      expect(AgentRpcClient.isFailure('RPC Error: timeout'), isTrue);
      expect(
        AgentRpcClient.isFailure('{"status":"committed","turn_seq":1}'),
        isFalse,
      );
    });
  });

  group('AgentRpcClient set_attention parsing', () {
    test('parseAttentionState reads the agent response body', () {
      expect(
        AgentRpcClient.parseAttentionState('{"state":"conversing"}'),
        AgentAttentionState.conversing,
      );
      expect(
        AgentRpcClient.parseAttentionState('{"state": "capturing"}'),
        AgentAttentionState.capturing,
      );
    });

    test('parseAttentionState ignores transport failures', () {
      expect(
        AgentRpcClient.parseAttentionState('RPC Error: code=1501'),
        isNull,
      );
    });
  });
}
