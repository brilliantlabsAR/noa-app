import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';

final _log = Logger('MiniAppPhoneMic');

/// Records a mini-app Record Audio step from the phone mic when no Halo is
/// connected. Same format as the Halo mic: 16 kHz / 16-bit / mono PCM.
///
/// In Phone mode the voice session already holds the mic, so this listens to
/// that stream; a second recorder on the same mic would stop the first.
class MiniAppPhoneMic {
  MiniAppPhoneMic(this._ref);

  final Ref _ref;

  static const Duration _tick = Duration(milliseconds: 100);

  /// Raw PCM for [duration], cut short when [cancelled] turns true.
  Future<Uint8List> record({
    required Duration duration,
    required bool Function() cancelled,
  }) async {
    final buffer = BytesBuilder(copy: false);
    PhoneMicService? ownMic;
    var stream = _ref.read(liveKitControllerProvider.notifier).livePhoneMicPcm;

    if (stream == null) {
      ownMic = PhoneMicService();
      final started = await ownMic.startStreaming();
      if (started.stream == null) {
        ownMic.dispose();
        throw Exception(
          started.permanentlyDenied
              ? 'Allow the microphone for Noa in Settings, then try again.'
              : 'Could not start the phone microphone.',
        );
      }
      stream = started.stream;
      _log.info('Recording from the phone mic (own recorder)');
    } else {
      _log.info('Recording from the phone mic (shared with Phone mode)');
    }

    final sub = stream!.listen(buffer.add);
    try {
      final end = DateTime.now().add(duration);
      while (!cancelled() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(_tick);
      }
    } finally {
      await sub.cancel();
      await ownMic?.stop();
    }
    return buffer.takeBytes();
  }
}

final miniAppPhoneMicProvider = Provider<MiniAppPhoneMic>(MiniAppPhoneMic.new);
