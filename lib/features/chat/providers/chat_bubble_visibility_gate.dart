/// Single visibility gate for the collapsed Noa bubble on the Local map.
///
/// The bubble (and its expandable list) is shown only while the current
/// conversing / capture session has produced at least one message. Header X
/// clears the flag; the next message that lands sets it again. Message history
/// is never touched here — only whether the bubble is allowed on screen.
class ChatBubbleVisibilityGate {
  bool _hasLiveMessages = false;

  /// True once a user / agent message landed since the last dismiss.
  bool get hasLiveMessages => _hasLiveMessages;

  /// A message landed (or a LiveKit turn started) in this session.
  void onLiveMessage() {
    _hasLiveMessages = true;
  }

  /// Header X / list cleared: back to "no bubble" until new messages arrive.
  void onDismissed() {
    _hasLiveMessages = false;
  }

  /// Whether the collapsed bubble slot may be shown right now.
  ///
  /// [nonChatBubblePending] lets separate flows (tutorial, genesis card —
  /// and later evolution) keep the slot even with no live chat messages.
  bool shouldShowCollapsedBubble({required bool nonChatBubblePending}) {
    return _hasLiveMessages || nonChatBubblePending;
  }
}
