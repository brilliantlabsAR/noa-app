import 'package:noa/core/constants/location_constants.dart';

/// LiveKit agent ↔ mobile client contracts (noa.event, user_location).
abstract final class LiveKitAgentConstants {
  LiveKitAgentConstants._();

  static const String userLocationTopic = 'user_location';

  static const String noaEventTypeQuotaExceeded = 'quota_exceeded';
  static const String noaEventTypeAssistantError = 'assistant_error';
  static const String noaEventTypeToolActivity = 'tool_activity';

  /// The user ended the conversation by voice ("bye", "that's enough").
  /// The goodbye reply still plays; then the conversation ends like the
  /// post-reply silence timeout. Payload: `reason` (`user_goodbye`).
  static const String noaEventTypeSessionEnded = 'session_ended';

  /// Server-side per-turn timings (seconds): `llm_ttft`, `llm_ttlt`,
  /// `reply_ttfb`, `reply_ttlb`. Arrives with the final reply.
  static const String noaEventTypeTurnMetrics = 'turn_metrics';

  /// A picture for the current turn (web or image search result), sent
  /// before the reply is spoken. Payload: `url` (http/https, required),
  /// optional `caption`, `source` and `id`. Shown in chat and on Halo.
  static const String noaEventTypeImage = 'image';

  /// A picture from a web search, beside Noa's reply (`image_url`, `source`,
  /// `source_page_url`, `title`, `width`, `height`).
  static const String noaEventTypeSearchImage = 'search_image';
  static const String assistantErrorStageByokKey = 'byok_key';

  /// Stream attribute on raw `user_image` (client capture time, epoch ms).
  static const String userImageCaptureTsMsAttr = 'capture_ts_ms';

  /// Ambient on-device transcripts (capturing / Narrative passthrough).
  static const String userCapturedSpeechTopic = 'user_captured_speech';

  /// Upper bound on passive location publishes (see [LocationConstants]).
  static const Duration locationMaxInterval = LocationConstants.updateInterval;
}
