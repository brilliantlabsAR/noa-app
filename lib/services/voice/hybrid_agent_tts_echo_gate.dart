/// Mute hybrid uplink/STT UI during agent TTS unless barge-in was accepted.
bool shouldMuteHybridCloudInputDuringAgentTts({
  required bool agentSpeaking,
  required bool bargeInAccepted,
}) {
  return agentSpeaking && !bargeInAccepted;
}

/// Hide user transcript text that arrives while the agent speaks.
///
/// A realtime agent sends the user's words in one piece, often just after its
/// reply has started. The uplink is muted during the reply, so that text is
/// the user's own turn and not echo.
bool shouldHideCloudUserTextDuringAgentTts({
  required bool agentSpeaking,
  required bool bargeInAccepted,
  required bool realtimeAgent,
}) {
  return !realtimeAgent &&
      shouldMuteHybridCloudInputDuringAgentTts(
        agentSpeaking: agentSpeaking,
        bargeInAccepted: bargeInAccepted,
      );
}
