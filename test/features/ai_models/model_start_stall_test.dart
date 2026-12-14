import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/play_ai_pack_settings.dart';
import 'package:noa/features/ai_models/utils/model_start_stall.dart';

void main() {
  group('modelStartStallTimeout', () {
    test('iOS Whisper/TTS/VLM wait 5 minutes without progress ticks', () {
      for (final id in [ModelId.whisper, ModelId.tts, ModelId.vlm]) {
        expect(
          modelStartStallTimeout(
            id: id,
            isIos: true,
            aiPackParked: false,
            likelyNativeStart: false,
          ),
          const Duration(minutes: 5),
        );
      }
    });

    test('Android Whisper/TTS/VLM stay at 90s for Play-pack fallback', () {
      for (final id in [ModelId.whisper, ModelId.tts, ModelId.vlm]) {
        expect(
          modelStartStallTimeout(
            id: id,
            isIos: false,
            aiPackParked: false,
            likelyNativeStart: false,
          ),
          const Duration(seconds: 90),
        );
      }
    });

    test('likely native start is 5 minutes on both platforms', () {
      expect(
        modelStartStallTimeout(
          id: ModelId.whisper,
          isIos: false,
          aiPackParked: false,
          likelyNativeStart: true,
        ),
        const Duration(minutes: 5),
      );
    });

    test('parked Play pack uses grace plus 15s', () {
      expect(
        modelStartStallTimeout(
          id: ModelId.tts,
          isIos: false,
          aiPackParked: true,
          likelyNativeStart: false,
        ),
        Duration(milliseconds: PlayAiPackSettings.parkGraceMs + 15000),
      );
    });

    test('iOS small models wait 90s so BA 30s stall cannot race', () {
      expect(
        modelStartStallTimeout(
          id: ModelId.vad,
          isIos: true,
          aiPackParked: false,
          likelyNativeStart: false,
        ),
        const Duration(seconds: 90),
      );
    });

    test('Android small models stay at 45s', () {
      expect(
        modelStartStallTimeout(
          id: ModelId.vad,
          isIos: false,
          aiPackParked: false,
          likelyNativeStart: false,
        ),
        const Duration(seconds: 45),
      );
    });

    test('BA network park is not Play grace — poll stays 30s', () {
      expect(baNetworkParkPoll, const Duration(seconds: 30));
      expect(
        modelStartStallTimeout(
          id: ModelId.vad,
          isIos: true,
          aiPackParked: false,
          likelyNativeStart: false,
        ),
        isNot(Duration(milliseconds: PlayAiPackSettings.parkGraceMs + 15000)),
      );
    });
  });
}
