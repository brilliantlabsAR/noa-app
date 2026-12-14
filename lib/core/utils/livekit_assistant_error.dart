import 'package:noa/core/constants/livekit_agent_constants.dart';

const _assistantErrorStageLlmError = 'llm_error';

const _byokKeyFallback =
    'Voice API key missing or invalid. Check Settings → Voice.';

/// `reconnect: false`: a new session would fail the same way until the user
/// changes something. Absent (older agents) keeps the old behaviour.
bool assistantErrorForbidsReconnect(Map<dynamic, dynamic> decoded) {
  return decoded['reconnect'] == false;
}

/// User-facing copy for `noa.event` `assistant_error` (non-recoverable only).
String assistantErrorUserMessage(Map<dynamic, dynamic> decoded) {
  final stage = decoded['stage'] as String? ?? '';
  final message = (decoded['message'] as String? ?? '').trim();

  if (stage == LiveKitAgentConstants.assistantErrorStageByokKey) {
    // The agent writes this one for the user (provider + next step); older
    // agents sent a terse "Realtime API key missing or malformed".
    if (assistantErrorForbidsReconnect(decoded) && message.isNotEmpty) {
      return message;
    }
    return _byokKeyFallback;
  }

  if (stage == _assistantErrorStageLlmError) {
    final lower = message.toLowerCase();
    if (lower.contains('decode image') || lower.contains('failed to decode')) {
      return "I couldn't read that photo. Try again in a moment.";
    }
    return _friendlyLlmErrorFallback(message);
  }

  return _friendlyLlmErrorFallback(message);
}

String _friendlyLlmErrorFallback(String raw) {
  if (raw.isEmpty) {
    return 'Something went wrong. Please try again.';
  }

  if (raw.contains('status_code=') || raw.contains('PlatformException')) {
    return 'Something went wrong with the assistant. Please try again.';
  }

  if (raw.length > 120) {
    return '${raw.substring(0, 117)}…';
  }

  return raw;
}
