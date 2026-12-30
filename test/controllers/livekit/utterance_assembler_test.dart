import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/utterance_assembler.dart';

void main() {
  group('UtteranceAssembler', () {
    late List<UtteranceSnapshot> updates;
    late UtteranceAssembler assembler;

    setUp(() {
      updates = [];
      assembler = UtteranceAssembler(onUpdate: updates.add);
    });

    test('same segment id replaces text (never appends readers)', () {
      assembler.onUserSegment('s1', 'Can');
      assembler.onUserSegment('s1', 'Can you please');
      expect(updates.last.text, 'Can you please');
      expect(updates.last.committed, isFalse);
      expect(updates.last.id, 1);
    });

    test('new segment while listening joins with space', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'Hello');
      assembler.onUserSegment('s2', 'there');
      expect(updates.last.text, 'Hello there');
      expect(updates.last.committed, isFalse);
    });

    test('leaving listening freezes the open utterance', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'What is the capital');
      assembler.onAgentStateChanged('thinking');
      expect(updates.last.committed, isTrue);
      expect(updates.last.text, 'What is the capital');
    });

    test('agent turn started also freezes (state coalesce path)', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'Tell me facts');
      assembler.onAgentTurnStarted();
      expect(updates.last.committed, isTrue);
      expect(updates.last.text, 'Tell me facts');
    });

    test('late reader updates frozen utterance in place', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'Capital of');
      assembler.onAgentStateChanged('thinking');
      final frozenId = updates.last.id;
      assembler.onUserSegment('s1', 'Capital of Australia?');
      expect(updates.last.id, frozenId);
      expect(updates.last.committed, isTrue);
      expect(updates.last.text, 'Capital of Australia?');
    });

    test('new segment id after commit starts next utterance (barge-in)', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'First turn');
      assembler.onAgentStateChanged('speaking');
      final firstId = updates.last.id;
      assembler.onUserSegment('s2', 'Barge in');
      expect(updates.last.id, isNot(firstId));
      expect(updates.last.committed, isFalse);
      expect(updates.last.text, 'Barge in');
    });

    test(
      'does not concatenate Soniox revisions as separate segments wrongly',
      () {
        // Same id grows — revision, not a second segment.
        assembler.onUserSegment('s1', 'Hi. I need to be placed');
        assembler.onUserSegment('s1', 'Hi. I need to be placed. Tell me facts');
        expect(updates.last.text, 'Hi. I need to be placed. Tell me facts');
        expect(updates.where((u) => u.id == 1).length, greaterThan(1));
      },
    );

    test('onUserTurnCommitted starts next utterance on new segment', () {
      assembler.onUserSegment('s1', 'We will suggest you some statements');
      assembler.onUserTurnCommitted();
      expect(updates.last.committed, isTrue);
      final firstId = updates.last.id;
      assembler.onUserSegment('s2', 'Could you please suggest');
      expect(updates.last.id, isNot(firstId));
      expect(updates.last.committed, isFalse);
      expect(updates.last.text, 'Could you please suggest');
    });

    test('a finished segment sent again after reset is ignored', () {
      assembler.onAgentStateChanged('listening');
      assembler.onUserSegment('s1', 'Oh, great.');
      assembler.onAgentStateChanged('speaking');
      assembler.reset();
      updates.clear();

      assembler.onUserSegment('s1', 'Oh, great.');
      expect(updates, isEmpty);

      assembler.onUserSegment('s2', 'Yes, today.');
      expect(updates.single.text, 'Yes, today.');
      expect(updates.single.committed, isFalse);
    });

    test('a segment that kept growing after reset is still shown', () {
      assembler.onUserSegment('s1', 'Can you');
      assembler.onAgentTurnStarted();
      assembler.reset();
      assembler.onUserSegment('s1', 'Can you please');
      expect(updates.last.text, 'Can you please');
    });

    test('the same words in a new segment are a new turn', () {
      assembler.onUserSegment('s1', 'Yes.');
      assembler.onAgentTurnStarted();
      final firstId = updates.last.id;
      assembler.reset();
      assembler.onUserSegment('s2', 'Yes.');
      expect(updates.last.id, isNot(firstId));
      expect(updates.last.text, 'Yes.');
    });

    test('unrelated new segment id replaces prior hypothesis', () {
      assembler.onUserSegment('s1', 'The Bible');
      assembler.onUserSegment('s2', 'We will suggest you');
      expect(updates.last.text, 'We will suggest you');
    });
  });
}
