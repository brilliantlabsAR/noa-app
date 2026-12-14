import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/chat/overlay/transcript_list_layout.dart';

void main() {
  group('TranscriptListLayout.messageIndexForReverseChild', () {
    test('index 0 is the newest message when there is no thinking row', () {
      expect(
        TranscriptListLayout.messageIndexForReverseChild(
          childIndex: 0,
          messageCount: 5,
          showToolThinking: false,
        ),
        4,
      );
      expect(
        TranscriptListLayout.messageIndexForReverseChild(
          childIndex: 4,
          messageCount: 5,
          showToolThinking: false,
        ),
        0,
      );
    });

    test('index 0 is the thinking row when tools are active', () {
      expect(
        TranscriptListLayout.messageIndexForReverseChild(
          childIndex: 0,
          messageCount: 3,
          showToolThinking: true,
        ),
        isNull,
      );
      expect(
        TranscriptListLayout.messageIndexForReverseChild(
          childIndex: 1,
          messageCount: 3,
          showToolThinking: true,
        ),
        2,
      );
    });
  });

  group('TranscriptListLayout.reverseChildIndexForMessage', () {
    test('round-trips with messageIndexForReverseChild', () {
      for (final thinking in [false, true]) {
        const count = 4;
        for (var m = 0; m < count; m++) {
          final child = TranscriptListLayout.reverseChildIndexForMessage(
            messageIndex: m,
            messageCount: count,
            showToolThinking: thinking,
          );
          expect(
            TranscriptListLayout.messageIndexForReverseChild(
              childIndex: child,
              messageCount: count,
              showToolThinking: thinking,
            ),
            m,
          );
        }
      }
    });
  });

  group('TranscriptListLayout.reversePadding', () {
    test('puts talk-bar inset at the reverse-list start (visual bottom)', () {
      const headerHeight = 72.0;
      const bottomPad = 120.0;
      final padding = TranscriptListLayout.reversePadding(
        headerHeight: headerHeight,
        bottomPad: bottomPad,
      );
      expect(padding.top, bottomPad);
      expect(padding.bottom, headerHeight + 8.0);
      expect(padding.left, 16);
      expect(padding.right, 16);
    });
  });
}
