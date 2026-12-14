import 'package:material_ui/material_ui.dart';

/// Layout helpers for the expanded transcript [ListView].
///
/// The list is `reverse: true` so the first paint is the latest messages
/// (chat-style). Flutter does not flip [EdgeInsets] when reverse is set:
/// `padding.top` sits at the scroll *start* (visual bottom) and
/// `padding.bottom` sits at the scroll *end* (visual top / header).
class TranscriptListLayout {
  const TranscriptListLayout._();

  static EdgeInsets reversePadding({
    required double headerHeight,
    required double bottomPad,
  }) {
    return EdgeInsets.fromLTRB(16, bottomPad, 16, headerHeight + 8.0);
  }

  /// Child index `0` is the newest row. Returns `null` for the thinking row.
  static int? messageIndexForReverseChild({
    required int childIndex,
    required int messageCount,
    required bool showToolThinking,
  }) {
    if (showToolThinking) {
      if (childIndex == 0) {
        return null;
      }
      return messageCount - childIndex;
    }
    return messageCount - 1 - childIndex;
  }

  /// Inverse of [messageIndexForReverseChild]: the child index of message
  /// [messageIndex].
  static int reverseChildIndexForMessage({
    required int messageIndex,
    required int messageCount,
    required bool showToolThinking,
  }) {
    return messageCount - 1 - messageIndex + (showToolThinking ? 1 : 0);
  }
}
