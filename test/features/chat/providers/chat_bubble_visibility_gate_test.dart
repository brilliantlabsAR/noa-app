import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/chat/providers/chat_bubble_visibility_gate.dart';

void main() {
  group('ChatBubbleVisibilityGate', () {
    test('no greeting bubble by default (fresh session, no messages)', () {
      final gate = ChatBubbleVisibilityGate();

      expect(gate.hasLiveMessages, isFalse);
      expect(
        gate.shouldShowCollapsedBubble(nonChatBubblePending: false),
        isFalse,
      );
    });

    test('bubble becomes visible once a conversing message lands', () {
      final gate = ChatBubbleVisibilityGate();

      gate.onLiveMessage();

      expect(gate.hasLiveMessages, isTrue);
      expect(
        gate.shouldShowCollapsedBubble(nonChatBubblePending: false),
        isTrue,
      );
    });

    test('header X hides the bubble and keeps it hidden', () {
      final gate = ChatBubbleVisibilityGate();
      gate.onLiveMessage();

      gate.onDismissed();

      expect(gate.hasLiveMessages, isFalse);
      expect(
        gate.shouldShowCollapsedBubble(nonChatBubblePending: false),
        isFalse,
      );
    });

    test('a later new message shows the bubble again after dismiss', () {
      final gate = ChatBubbleVisibilityGate();
      gate.onLiveMessage();
      gate.onDismissed();

      gate.onLiveMessage();

      expect(
        gate.shouldShowCollapsedBubble(nonChatBubblePending: false),
        isTrue,
      );
    });

    test(
      'tutorial / genesis (non-chat) bubbles keep the slot without chat',
      () {
        final gate = ChatBubbleVisibilityGate();

        expect(
          gate.shouldShowCollapsedBubble(nonChatBubblePending: true),
          isTrue,
        );
      },
    );
  });
}
