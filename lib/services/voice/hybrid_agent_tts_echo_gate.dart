/// Mute hybrid uplink/STT UI during agent TTS unless barge-in was accepted.
bool shouldMuteHybridCloudInputDuringAgentTts({
  required bool agentSpeaking,
  required bool bargeInAccepted,
}) {
  return agentSpeaking && !bargeInAccepted;
}
