import 'dart:convert';

import 'package:noa/services/voice/voice_session_mode.dart';

/// When the client may send `set_image_captioning(true)`.
///
/// Plain hybrid must keep this false so the agent still forwards raw
/// `user_image` JPEGs to Narrative. An own-key session on a phone that
/// captions ([ownKeyVision]) sends captions like full on-device.
abstract final class ImageCaptioningRpcPolicy {
  ImageCaptioningRpcPolicy._();

  /// [phoneCanCaption] false (iOS 17, or no vision model for this chip): no
  /// caption will ever come, so the agent must keep forwarding the photos.
  static bool enabled({
    required VoiceSessionMode mode,
    required bool phoneCanCaption,
    required bool captionEnabled,
    bool ownKeyVision = false,
  }) {
    return (mode == VoiceSessionMode.fullOnDevice || ownKeyVision) &&
        phoneCanCaption &&
        captionEnabled;
  }

  /// The agent's `set_image_captioning` reply says it now drops raw
  /// `user_image` for Narrative: `{"image_captioning": true}`. Anything else
  /// (transport error, old agent, `false`) means raw is still forwarded.
  static bool confirmsEnabled(String result) {
    try {
      final decoded = jsonDecode(result);
      return decoded is Map && decoded['image_captioning'] == true;
    } on FormatException {
      return false;
    }
  }

  /// A periodic photo stays on the phone, in capturing and conversing alike:
  /// once the agent confirmed captioning, the on-device caption + embedding
  /// are what the agent and Narrative use.
  ///
  /// Still sent: the agent's own `request_photo` ([agentRequested]), i.e.
  /// the user asked about what they are looking at. Without the agent's
  /// confirmation the raw frame is still Narrative's only copy.
  static bool keepRawOnPhone({
    required bool agentRequested,
    required bool captionsOnDevice,
    required bool agentConfirmedCaptioning,
  }) {
    return !agentRequested && captionsOnDevice && agentConfirmedCaptioning;
  }
}
