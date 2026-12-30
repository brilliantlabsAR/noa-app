import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';

void main() {
  test('a focus loss is our own while we switch, and just after', () async {
    bool own() => LiveKitNativeAudioSession.isOwnFocusChange;
    expect(own(), isFalse);

    final slowSwitch = LiveKitNativeAudioSession.runOwnFocusChange(
      () => Future<void>.delayed(const Duration(milliseconds: 700)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(own(), isTrue);

    await slowSwitch;
    expect(own(), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 550));
    expect(own(), isFalse);
  });
}
