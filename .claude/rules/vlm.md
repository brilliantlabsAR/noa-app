---
paths:
  - "lib/services/vision_language_service.dart"
  - "lib/services/vlm_caption_queue.dart"
  - "lib/services/vlm_capturing_idle_policy.dart"
  - "lib/services/image_scene_gate_service.dart"
  - "lib/services/image_caption_publish_payload.dart"
  - "lib/core/utils/vlm_capability.dart"
  - "lib/core/utils/vlm_pipeline_tier.dart"
  - "lib/features/library/widgets/vlm_*"
---

# On-device vision (VLM)

- Reference: `docs/ON_DEVICE_AI.md`.
- Phone mode (no glasses): no VLM load. The assistant gets the raw `user_image` only while conversing.
- Captions go to the `user_image_caption` topic, never to the assistant.
- The VLM must not suspend voice activity detection or the wake word. Run heavy caption and embedding work only when capture is idle, or while capturing on standby.
