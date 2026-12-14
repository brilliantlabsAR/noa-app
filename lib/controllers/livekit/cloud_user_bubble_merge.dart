/// Cloud/hybrid: whether late Soniox may grow a sealed user bubble after an
/// agent reply. Prefix-only merge rewrites history — require true growth, and
/// refuse when [forceNew] (fresh turn / post-commit / barge).
bool shouldGrowPriorUserBubbleAfterAgent({
  required bool forceNew,
  required String lastUserText,
  required String incomingText,
}) {
  if (forceNew) {
    return false;
  }
  final last = lastUserText.trim();
  final text = incomingText.trim();
  if (last.isEmpty || text.isEmpty) {
    return false;
  }
  if (text == last) {
    return false;
  }
  // True growth only — shorter prefix must not rewrite history.
  return text.startsWith(last);
}
