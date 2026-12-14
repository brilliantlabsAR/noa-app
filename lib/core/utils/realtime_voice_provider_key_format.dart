import 'package:noa/core/api/api_response.dart';

/// noaapi error code when [realtimeApiKey] fails format/liveness validation.
const String invalidRealtimeKeyErrorCode = 'invalid_realtime_key';

/// Recognizes bring-your-own voice model API keys for LiveKit token dispatch.
enum RealtimeVoiceProviderKeyKind { openAi, gemini, invalid, empty }

RealtimeVoiceProviderKeyKind classifyRealtimeVoiceProviderKey(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return RealtimeVoiceProviderKeyKind.empty;
  }
  if (trimmed.startsWith('sk-')) {
    return RealtimeVoiceProviderKeyKind.openAi;
  }
  // Gemini: the classic `AIza…` API key, or the `AQ.…` auth key AI Studio
  // issues now (some accounts can only create these). Same prefixes as
  // noaapi and the agents.
  final geminiApiKey = RegExp(r'^AIza[A-Za-z0-9_-]{35}$');
  final geminiAuthKey = RegExp(r'^AQ\.[A-Za-z0-9._-]{20,}$');
  if (geminiApiKey.hasMatch(trimmed) || geminiAuthKey.hasMatch(trimmed)) {
    return RealtimeVoiceProviderKeyKind.gemini;
  }
  return RealtimeVoiceProviderKeyKind.invalid;
}

/// User-facing label for the assistant type implied by the saved key.
///
/// When no BYOK key is set, voice sessions use the hosted Classic assistant.
String realtimeVoiceAssistantLabel(
  RealtimeVoiceProviderKeyKind kind, {
  String classicAgentFallback = 'Noa Classic',
}) {
  switch (kind) {
    case RealtimeVoiceProviderKeyKind.openAi:
      return 'OpenAI realtime (NoaRealtimeOpenAI)';
    case RealtimeVoiceProviderKeyKind.gemini:
      return 'Gemini realtime (NoaRealtimeGemini)';
    case RealtimeVoiceProviderKeyKind.invalid:
      return 'Invalid API key saved';
    case RealtimeVoiceProviderKeyKind.empty:
      return classicAgentFallback;
  }
}

/// Settings hint when the realtime voice API key field is empty.
String realtimeVoiceKeyAbsentHint() {
  return 'Without a key, voice uses the hosted Classic assistant (NoaClassic). '
      'Add an OpenAI (sk-…) or Gemini (AIza… or AQ.…) key for bring-your-own '
      'realtime voice. Keys stay encrypted on this device and are sent '
      'only when requesting a voice session token. With your own key, your '
      'voice conversation goes to that provider under your account.';
}

/// Snackbar copy after clearing the BYOK key.
String realtimeVoiceKeyClearedMessage() {
  return 'Voice API key cleared — reconnecting with Noa Classic';
}

/// Maps token/API errors to a settings-friendly message.
String byokTokenErrorMessage(Object error) {
  if (error is ApiException) {
    if (error.errorCode == invalidRealtimeKeyErrorCode) {
      final serverMsg = error.message.trim();
      if (serverMsg.isNotEmpty && serverMsg != 'Request failed') {
        return serverMsg;
      }
      return 'Invalid OpenAI or Gemini API key. Check your key in Settings.';
    }
    return error.message;
  }
  return error.toString();
}

/// True when the server rejected the saved BYOK key ([invalidRealtimeKeyErrorCode]).
bool isInvalidByokRealtimeKeyError(Object error) {
  if (error is ApiException) {
    return error.errorCode == invalidRealtimeKeyErrorCode;
  }
  final text = error.toString();
  return text.contains(invalidRealtimeKeyErrorCode) ||
      text.contains('Invalid OpenAI or Gemini API key') ||
      text.contains('rejected the provided realtime key');
}

/// Auth and BYOK validation errors must propagate to settings / callers.
bool shouldRethrowLiveKitInitError(Object error) {
  if (isInvalidByokRealtimeKeyError(error)) {
    return true;
  }
  final err = error.toString().toLowerCase();
  return err.contains('no auth token') ||
      err.contains('authentication required') ||
      err.contains('invalid token') ||
      err.contains('401');
}
