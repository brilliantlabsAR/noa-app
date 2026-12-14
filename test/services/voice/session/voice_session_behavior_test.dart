import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/session/voice_session_behavior.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Characterisation of the per-mode [VoiceSessionBehavior] surface.
///
/// Every getter here is pure (no `ref` use) — the table pins what each mode
/// answers so lifecycle substitutions in the LiveKit mixins cannot drift.
void main() {
  late ProviderContainer container;
  late Ref ref;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    final refProvider = Provider<Ref>((r) => r);
    ref = container.read(refProvider);
  });

  VoiceSessionBehavior forMode(VoiceSessionMode mode) =>
      VoiceSessionBehavior.forMode(ref, mode);

  test('forMode returns a behavior whose mode matches', () {
    for (final mode in VoiceSessionMode.values) {
      expect(forMode(mode).mode, mode, reason: mode.name);
    }
  });

  group('hybridListening', () {
    VoiceSessionBehavior b() => forMode(VoiceSessionMode.hybridListening);
    test('surface', () {
      expect(b().usesCloudAgentSpeech, isTrue);
      expect(b().requiresTextAgentOutputMode, isFalse);
      expect(b().requiresSpeechModels, isFalse);
      expect(b().unloadsListeningModelsOnStop(switchingMode: false), isTrue);
      expect(b().unloadsListeningModelsOnStop(switchingMode: true), isFalse);
    });
  });

  group('fullOnDevice', () {
    VoiceSessionBehavior b() => forMode(VoiceSessionMode.fullOnDevice);
    test('surface', () {
      expect(b().usesCloudAgentSpeech, isFalse);
      expect(b().requiresTextAgentOutputMode, isTrue);
      expect(b().requiresSpeechModels, isTrue);
      expect(b().unloadsListeningModelsOnStop(switchingMode: false), isTrue);
      expect(b().unloadsListeningModelsOnStop(switchingMode: true), isFalse);
    });
  });

  test('strategy getters agree with the VoiceSessionMode enum', () {
    for (final mode in VoiceSessionMode.values) {
      final b = forMode(mode);
      expect(b.usesCloudAgentSpeech, mode.usesCloudAgentSpeech);
      expect(b.requiresTextAgentOutputMode, mode.requiresTextAgentOutputMode);
    }
  });
}
