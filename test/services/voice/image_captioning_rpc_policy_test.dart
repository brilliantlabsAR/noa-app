import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/image_captioning_rpc_policy.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  group('ImageCaptioningRpcPolicy', () {
    test('true only for full on-device with caption enabled', () {
      expect(
        ImageCaptioningRpcPolicy.enabled(
          mode: VoiceSessionMode.fullOnDevice,
          phoneCanCaption: true,
          captionEnabled: true,
        ),
        isTrue,
      );
    });

    test('false when caption tier is off', () {
      expect(
        ImageCaptioningRpcPolicy.enabled(
          mode: VoiceSessionMode.fullOnDevice,
          phoneCanCaption: true,
          captionEnabled: false,
        ),
        isFalse,
      );
    });

    test('false on a phone that cannot caption, so photos are kept', () {
      for (final ownKey in [false, true]) {
        expect(
          ImageCaptioningRpcPolicy.enabled(
            mode: VoiceSessionMode.fullOnDevice,
            phoneCanCaption: false,
            captionEnabled: true,
            ownKeyVision: ownKey,
          ),
          isFalse,
        );
      }
    });

    test('false for hybrid and cloud even if caption tier is on', () {
      expect(
        ImageCaptioningRpcPolicy.enabled(
          mode: VoiceSessionMode.hybridListening,
          phoneCanCaption: true,
          captionEnabled: true,
        ),
        isFalse,
      );
    });
  });

  group('ImageCaptioningRpcPolicy.confirmsEnabled', () {
    test('true only for the agent JSON reply with true', () {
      expect(
        ImageCaptioningRpcPolicy.confirmsEnabled('{"image_captioning": true}'),
        isTrue,
      );
      expect(
        ImageCaptioningRpcPolicy.confirmsEnabled('{"image_captioning": false}'),
        isFalse,
      );
    });

    test('false for transport errors and non-JSON replies', () {
      expect(
        ImageCaptioningRpcPolicy.confirmsEnabled('[RPC] Not connected to room'),
        isFalse,
      );
      expect(ImageCaptioningRpcPolicy.confirmsEnabled('OK'), isFalse);
      expect(ImageCaptioningRpcPolicy.confirmsEnabled('[]'), isFalse);
    });
  });

  group('ImageCaptioningRpcPolicy.keepRawOnPhone', () {
    bool keep({
      bool agentRequested = false,
      bool captionsOnDevice = true,
      bool agentConfirmedCaptioning = true,
    }) {
      return ImageCaptioningRpcPolicy.keepRawOnPhone(
        agentRequested: agentRequested,
        captionsOnDevice: captionsOnDevice,
        agentConfirmedCaptioning: agentConfirmedCaptioning,
      );
    }

    test('periodic shot on a captioning phone stays on the phone', () {
      expect(keep(), isTrue);
    });

    test('request_photo is always sent', () {
      expect(keep(agentRequested: true), isFalse);
    });

    test('phones without on-device captions send raw', () {
      expect(keep(captionsOnDevice: false), isFalse);
    });

    test('raw is sent until the agent confirms captioning', () {
      expect(keep(agentConfirmedCaptioning: false), isFalse);
    });
  });
}
