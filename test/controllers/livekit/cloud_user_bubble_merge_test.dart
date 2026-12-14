import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/cloud_user_bubble_merge.dart';

void main() {
  group('shouldGrowPriorUserBubbleAfterAgent', () {
    test('forceNew never rewrites history even with shared prefix', () {
      expect(
        shouldGrowPriorUserBubbleAfterAgent(
          forceNew: true,
          lastUserText: 'Can you please tell me how are you?',
          incomingText: 'Can you please tell me',
        ),
        isFalse,
      );
    });

    test('late Soniox may extend the sealed row', () {
      expect(
        shouldGrowPriorUserBubbleAfterAgent(
          forceNew: false,
          lastUserText: 'Can you please',
          incomingText: 'Can you please tell me how are you?',
        ),
        isTrue,
      );
    });

    test('shorter prefix must not steal the earlier bubble', () {
      expect(
        shouldGrowPriorUserBubbleAfterAgent(
          forceNew: false,
          lastUserText: 'Can you please tell me how are you?',
          incomingText: 'Can',
        ),
        isFalse,
      );
    });

    test('identical text is not a grow', () {
      expect(
        shouldGrowPriorUserBubbleAfterAgent(
          forceNew: false,
          lastUserText: 'Hello',
          incomingText: 'Hello',
        ),
        isFalse,
      );
    });
  });
}
