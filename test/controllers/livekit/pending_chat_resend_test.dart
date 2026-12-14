import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/pending_chat_resend.dart';

void main() {
  final t0 = DateTime(2026, 9, 19, 12);

  group('PendingChatResend', () {
    test('nothing pending → nothing to resend', () {
      final pending = PendingChatResend();

      expect(pending.hasPending, isFalse);
      expect(pending.isExpired(t0), isFalse);
      expect(pending.peekForResend(t0), isNull);
    });

    test('held text (never delivered) is resent with its voice flag', () {
      final pending = PendingChatResend();
      pending.note('what is the date today', isVoice: true, now: t0);

      final query = pending.peekForResend(t0.add(const Duration(seconds: 8)));
      expect(query, isNotNull);
      expect(query!.text, 'what is the date today');
      expect(query.isVoice, isTrue);
      expect(query.sentAt, t0);
    });

    test('delivered query is NOT resent on a silent media heal', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);
      pending.noteDelivered();
      pending.noteAgentAck();

      // Same session, same agent — it still has the query.
      expect(pending.peekForResend(t0.add(const Duration(seconds: 3))), isNull);
      expect(pending.hasPending, isTrue);
    });

    test('delivered query IS resent after a real room drop', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);
      pending.noteDelivered();
      pending.noteRoomDropped();

      final query = pending.peekForResend(t0.add(const Duration(seconds: 6)));
      expect(query, isNotNull);
      expect(query!.text, 'hello');
    });

    test('peek does not consume — a blocked resend stays eligible', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);

      // First attempt was dropped by an overlay before markResent.
      expect(pending.peekForResend(t0), isNotNull);
      expect(
        pending.peekForResend(t0.add(const Duration(seconds: 5))),
        isNotNull,
      );
    });

    test('markResent — a second drop never sends it a third time', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);
      pending.noteDelivered();
      pending.noteRoomDropped();
      expect(pending.peekForResend(t0), isNotNull);

      pending.markResent();
      pending.noteDelivered();
      pending.noteRoomDropped();

      expect(pending.peekForResend(t0.add(const Duration(seconds: 5))), isNull);
      // Still pending (waiting for the reply) until cleared or expired.
      expect(pending.hasPending, isTrue);
    });

    test('older than maxAge is dropped, not resent', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);
      final late = t0.add(
        PendingChatResend.maxAge + const Duration(seconds: 1),
      );

      expect(pending.isExpired(late), isTrue);
      expect(pending.peekForResend(late), isNull);
      expect(pending.hasPending, isFalse);
    });

    test('exactly maxAge old is still resent', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);

      expect(
        pending.peekForResend(t0.add(PendingChatResend.maxAge)),
        isNotNull,
      );
    });

    test('clear (user left / refused) removes the query', () {
      final pending = PendingChatResend();
      pending.note('hello', isVoice: false, now: t0);
      pending.clear();

      expect(pending.hasPending, isFalse);
      expect(pending.peekForResend(t0), isNull);
    });

    test('agent reply clears only a query the agent has acked', () {
      final pending = PendingChatResend();
      pending.note('new question', isVoice: true, now: t0);

      // Barge-in: a late chunk of the previous reply arrives first.
      expect(pending.clearOnAgentReply(), isFalse);
      expect(pending.hasPending, isTrue);
      expect(pending.agentAcked, isFalse);

      pending.noteAgentAck();
      expect(pending.agentAcked, isTrue);
      expect(pending.clearOnAgentReply(), isTrue);
      expect(pending.hasPending, isFalse);
    });

    test('ack / delivered / dropped without a pending query are ignored', () {
      final pending = PendingChatResend();
      pending.noteAgentAck();
      pending.noteDelivered();
      pending.noteRoomDropped();
      pending.note('hello', isVoice: false, now: t0);

      // Earlier signals belonged to another turn.
      expect(pending.clearOnAgentReply(), isFalse);
      expect(pending.peekForResend(t0), isNotNull);
    });

    test('a new query replaces the old one and resets its flags', () {
      final pending = PendingChatResend();
      pending.note('first', isVoice: false, now: t0);
      pending.noteDelivered();
      pending.noteAgentAck();
      pending.markResent();

      final t1 = t0.add(const Duration(seconds: 20));
      pending.note('second', isVoice: true, now: t1);

      expect(pending.clearOnAgentReply(), isFalse);
      final query = pending.peekForResend(t1);
      expect(query, isNotNull);
      expect(query!.text, 'second');
      expect(query.isVoice, isTrue);
    });
  });
}
