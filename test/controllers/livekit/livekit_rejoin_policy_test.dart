import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' show DisconnectReason;
import 'package:noa/controllers/livekit/livekit_rejoin_policy.dart';

void main() {
  final t0 = DateTime(2026, 9, 19, 12);

  group('LiveKitRejoinPolicy', () {
    test('no reason (connectionState backup) keeps the 300 ms soft rejoin', () {
      final policy = LiveKitRejoinPolicy();
      policy.noteDrop(null, t0);

      final decision = policy.decide(t0);
      expect(decision.action, LiveKitRejoinAction.rejoin);
      expect(decision.delay, LiveKitRejoinPolicy.defaultDelay);
      expect(decision.allowsRejoin, isTrue);
    });

    test('network-style reasons keep the 300 ms soft rejoin', () {
      const reasons = [
        DisconnectReason.unknown,
        DisconnectReason.stateMismatch,
        DisconnectReason.joinFailure,
        DisconnectReason.disconnected,
        DisconnectReason.signalingConnectionFailure,
        DisconnectReason.reconnectAttemptsExceeded,
      ];
      for (final reason in reasons) {
        final policy = LiveKitRejoinPolicy();
        policy.noteDrop(reason, t0);

        final decision = policy.decide(t0);
        expect(decision.action, LiveKitRejoinAction.rejoin, reason: '$reason');
        expect(
          decision.delay,
          LiveKitRejoinPolicy.defaultDelay,
          reason: '$reason',
        );
      }
    });

    test('room gone server-side rejoins with a fresh token', () {
      const reasons = [
        DisconnectReason.roomDeleted,
        DisconnectReason.participantRemoved,
        DisconnectReason.serverShutdown,
      ];
      for (final reason in reasons) {
        final policy = LiveKitRejoinPolicy();
        policy.noteDrop(reason, t0);

        final decision = policy.decide(t0);
        expect(
          decision.action,
          LiveKitRejoinAction.rejoinWithFreshToken,
          reason: '$reason',
        );
        expect(decision.delay, LiveKitRejoinPolicy.freshTokenDelay);
        expect(decision.allowsRejoin, isTrue);
      }
    });

    test('clientInitiated never auto-rejoins', () {
      final policy = LiveKitRejoinPolicy();
      policy.noteDrop(DisconnectReason.clientInitiated, t0);

      final decision = policy.decide(t0);
      expect(decision.action, LiveKitRejoinAction.none);
      expect(decision.allowsRejoin, isFalse);
    });

    test('duplicateIdentity backs off 2s, 5s, 15s then gives up', () {
      final policy = LiveKitRejoinPolicy();
      var now = t0;
      for (final expected in LiveKitRejoinPolicy.duplicateIdentityDelays) {
        policy.noteDrop(DisconnectReason.duplicateIdentity, now);
        final decision = policy.decide(now);
        expect(decision.action, LiveKitRejoinAction.rejoin);
        expect(decision.delay, expected);
        policy.noteJoinStarted();
        now = now.add(const Duration(seconds: 8));
      }

      policy.noteDrop(DisconnectReason.duplicateIdentity, now);
      final decision = policy.decide(now);
      expect(decision.action, LiveKitRejoinAction.giveUp);
      expect(decision.allowsRejoin, isFalse);
    });

    test('backup null reason does not hide or double count the real one', () {
      final policy = LiveKitRejoinPolicy();
      // Same drop: backup listener first, SDK event second, backup-style
      // re-entry last.
      policy.noteDrop(null, t0);
      policy.noteDrop(DisconnectReason.duplicateIdentity, t0);
      policy.noteDrop(null, t0);

      expect(policy.dropReason, DisconnectReason.duplicateIdentity);
      final first = policy.decide(t0);
      final second = policy.decide(t0);
      expect(first.delay, LiveKitRejoinPolicy.duplicateIdentityDelays.first);
      expect(second.delay, first.delay);
    });

    test('kicks older than the window no longer count', () {
      final policy = LiveKitRejoinPolicy();
      policy.noteDrop(DisconnectReason.duplicateIdentity, t0);
      policy.noteJoinStarted();
      policy.noteDrop(
        DisconnectReason.duplicateIdentity,
        t0.add(const Duration(seconds: 10)),
      );
      policy.noteJoinStarted();

      final later = t0.add(
        LiveKitRejoinPolicy.duplicateIdentityWindow +
            const Duration(seconds: 30),
      );
      policy.noteDrop(DisconnectReason.duplicateIdentity, later);

      final decision = policy.decide(later);
      expect(decision.action, LiveKitRejoinAction.rejoin);
      expect(decision.delay, LiveKitRejoinPolicy.duplicateIdentityDelays.first);
    });

    test('noteJoinStarted clears the reason so the next drop starts clean', () {
      final policy = LiveKitRejoinPolicy();
      policy.noteDrop(DisconnectReason.roomDeleted, t0);
      policy.noteJoinStarted();
      policy.noteDrop(null, t0.add(const Duration(minutes: 5)));

      final decision = policy.decide(t0.add(const Duration(minutes: 5)));
      expect(decision.action, LiveKitRejoinAction.rejoin);
      expect(decision.delay, LiveKitRejoinPolicy.defaultDelay);
    });

    test(
      'isBackingOff only between a duplicateIdentity kick and the next join',
      () {
        final policy = LiveKitRejoinPolicy();
        expect(policy.isBackingOff, isFalse);

        policy.noteDrop(DisconnectReason.duplicateIdentity, t0);
        expect(policy.isBackingOff, isTrue);

        policy.noteJoinStarted();
        expect(policy.isBackingOff, isFalse);

        policy.noteDrop(DisconnectReason.disconnected, t0);
        expect(policy.isBackingOff, isFalse);
      },
    );

    test(
      'a failed retry after give-up is not relabelled duplicateIdentity',
      () {
        final policy = LiveKitRejoinPolicy();
        for (var i = 0; i < 4; i++) {
          policy.noteDrop(DisconnectReason.duplicateIdentity, t0);
        }
        expect(policy.decide(t0).action, LiveKitRejoinAction.giveUp);

        // User retries; the join fails on the network and only the reason-less
        // backup pass reports it.
        policy.noteJoinStarted();
        policy.noteDrop(null, t0.add(const Duration(seconds: 5)));

        final decision = policy.decide(t0.add(const Duration(seconds: 5)));
        expect(decision.action, LiveKitRejoinAction.rejoin);
        expect(decision.delay, LiveKitRejoinPolicy.defaultDelay);
      },
    );

    test('reset (manual disconnect) restores the full retry budget', () {
      final policy = LiveKitRejoinPolicy();
      for (var i = 0; i < 4; i++) {
        policy.noteDrop(DisconnectReason.duplicateIdentity, t0);
      }
      expect(policy.decide(t0).action, LiveKitRejoinAction.giveUp);

      policy.reset();
      policy.noteDrop(DisconnectReason.duplicateIdentity, t0);

      final decision = policy.decide(t0);
      expect(decision.action, LiveKitRejoinAction.rejoin);
      expect(decision.delay, LiveKitRejoinPolicy.duplicateIdentityDelays.first);
    });
  });

  group('LiveKitRejoinPolicy agent stop (assistant_error reconnect:false)', () {
    const keyMessage = 'Your OpenAI account has run out of credit.';

    test('the room delete after the error does not rejoin', () {
      // Field: 714 errors / 39 sessions in 22 min from reconnecting.
      final policy = LiveKitRejoinPolicy()..noteAgentEnded(keyMessage);
      policy.noteDrop(DisconnectReason.roomDeleted, t0);

      final decision = policy.decide(t0);
      expect(decision.action, LiveKitRejoinAction.agentEnded);
      expect(decision.allowsRejoin, isFalse);
      expect(policy.agentEndedMessage, keyMessage);
    });

    test('blocks automatic shortcuts like app resume', () {
      final policy = LiveKitRejoinPolicy()..noteAgentEnded(keyMessage);
      expect(policy.isBackingOff, isTrue);
    });

    test('a user-started join, a key change or a reset lifts it', () {
      final joined = LiveKitRejoinPolicy()..noteAgentEnded(keyMessage);
      joined.noteJoinStarted();
      expect(joined.agentEndedMessage, isNull);
      expect(joined.isBackingOff, isFalse);

      final keyChanged = LiveKitRejoinPolicy()..noteAgentEnded(keyMessage);
      keyChanged.clearAgentEnded();
      keyChanged.noteDrop(DisconnectReason.roomDeleted, t0);
      expect(
        keyChanged.decide(t0).action,
        LiveKitRejoinAction.rejoinWithFreshToken,
      );

      final manual = LiveKitRejoinPolicy()..noteAgentEnded(keyMessage);
      manual.reset();
      expect(manual.agentEndedMessage, isNull);
    });
  });

  test('a room closed during connect reuses its token once per connect', () {
    final policy = LiveKitRejoinPolicy();
    expect(policy.takeConnectTokenReuse(), isTrue);
    expect(policy.takeConnectTokenReuse(), isFalse);
    policy.noteConnected();
    expect(policy.takeConnectTokenReuse(), isTrue);
  });

  group('isLiveJoinClaim (orphan recovery leaves it alone)', () {
    final now = DateTime(2026, 11, 19, 0, 28, 10);

    bool live({
      bool joining = true,
      int? claimGen = 7,
      int currentGen = 7,
      Duration age = const Duration(seconds: 2),
    }) => isLiveJoinClaim(
      joining: joining,
      claimGen: claimGen,
      currentGen: currentGen,
      claimedAt: now.subtract(age),
      now: now,
    );

    test('fetching its token a moment ago: live, not orphaned', () {
      expect(live(), isTrue);
    });

    test('replaced by a newer start (session moved on): not live', () {
      expect(live(currentGen: 8), isFalse);
    });

    test('stuck for 30 s or more: treated as orphaned', () {
      expect(live(age: const Duration(seconds: 30)), isFalse);
      expect(live(age: const Duration(seconds: 29)), isTrue);
    });

    test('not joining, or no claim: not live', () {
      expect(live(joining: false), isFalse);
      expect(live(claimGen: null), isFalse);
      expect(
        isLiveJoinClaim(
          joining: true,
          claimGen: 7,
          currentGen: 7,
          claimedAt: null,
          now: now,
        ),
        isFalse,
      );
    });
  });
}
