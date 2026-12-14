import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  test('a realtime agent is always audio both ways (hybrid)', () {
    final mode = VoiceSessionMode.resolve(realtimeAgent: true);
    expect(mode, VoiceSessionMode.hybridListening);
    expect(mode.usesCloudAgentSpeech, isTrue);
    expect(mode.requiresTextAgentOutputMode, isFalse);
  });

  for (final (kind, realtime) in [
    (RealtimeVoiceProviderKeyKind.openAi, true),
    (RealtimeVoiceProviderKeyKind.gemini, true),
    (RealtimeVoiceProviderKeyKind.empty, false),
    (RealtimeVoiceProviderKeyKind.invalid, false),
  ]) {
    test('saved ${kind.name} key → realtime $realtime', () async {
      final container = ProviderContainer(
        overrides: [
          savedRealtimeVoiceKeyKindProvider.overrideWith((ref) async => kind),
        ],
      );
      addTearDown(container.dispose);
      await container.read(savedRealtimeVoiceKeyKindProvider.future);
      expect(byokRealtimeKeySaved(container.read), realtime);
    });
  }

  test('key kind still loading: not realtime', () {
    final container = ProviderContainer(
      overrides: [
        savedRealtimeVoiceKeyKindProvider.overrideWith(
          (ref) => Future.delayed(
            const Duration(days: 1),
            () => RealtimeVoiceProviderKeyKind.openAi,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(byokRealtimeKeySaved(container.read), isFalse);
  });

  group('cached LiveKit token vs saved key', () {
    test('a Classic token is not reused once a realtime key is saved', () {
      expect(
        liveKitAgentMatchesByokKey('NoaClassic', realtimeKeySaved: true),
        isFalse,
      );
    });

    test('a realtime token is not reused once the key is removed', () {
      expect(
        liveKitAgentMatchesByokKey(
          'NoaRealtimeOpenAI',
          realtimeKeySaved: false,
        ),
        isFalse,
      );
    });

    test('tokens for the right agent are reused', () {
      expect(
        liveKitAgentMatchesByokKey('NoaClassic', realtimeKeySaved: false),
        isTrue,
      );
      expect(
        liveKitAgentMatchesByokKey('NoaRealtimeGemini', realtimeKeySaved: true),
        isTrue,
      );
    });

    test('an unknown agent name keeps the token', () {
      expect(liveKitAgentMatchesByokKey('', realtimeKeySaved: true), isTrue);
    });
  });

  test('a realtime session turns off on-device speech everywhere', () {
    addTearDown(() => VasCapability.setRealtimeAgentSession(false));
    VasCapability.setRealtimeAgentSession(true);
    expect(VasCapability.isOnDeviceSpeechSupported(), isFalse);
    expect(VasCapability.isFullOnDeviceVasSupported(), isFalse);
    expect(VasCapability.usesCloudAgentSpeech(), isTrue);
    expect(VoiceSessionMode.resolve(), VoiceSessionMode.hybridListening);
  });
}
