import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/services/voice_activity_service.dart';

final _log = Logger('LiveMic');

/// Live 16 kHz mono PCM for a live text step (Teleprompter, Live Captions,
/// Live Translator).
///
/// Halo: the LC3 stream Halo already sends while Noa listens (light on the
/// link, unlike Record Audio's raw PCM). Phone: the voice session's phone
/// mic in Phone mode, else an own recorder; a second recorder on the same
/// mic would stop the first. Wake word / voice detection inference is paused
/// for the step so reading "Hey Noa" in a script does not start a turn.
class LiveMic {
  LiveMic(this._ref);

  final Ref _ref;

  StreamSubscription<Uint8List>? _sub;
  PhoneMicService? _ownMic;
  bool _suspended = false;

  /// Pauses wake word / voice detection without listening (pace and
  /// button steps).
  void holdVoice() {
    if (_suspended) {
      return;
    }
    _ref.read(voiceActivityServiceProvider.notifier).suspendInference();
    _suspended = true;
  }

  Future<void> start({
    required bool onHalo,
    required void Function(List<double> samples) onPcm,
  }) async {
    holdVoice();

    Stream<Uint8List>? stream;
    if (onHalo) {
      final decoder = _ref.read(lc3DecoderNotifierProvider.notifier);
      await decoder.ensureReady();
      stream = decoder.outputStream;
      if (stream == null) {
        throw Exception('The Halo microphone is not ready. Try again.');
      }
      _log.info('Listening on the Halo mic');
    } else {
      stream = _ref.read(liveKitControllerProvider.notifier).livePhoneMicPcm;
      if (stream == null) {
        final mic = PhoneMicService();
        final started = await mic.startStreaming();
        if (started.stream == null) {
          mic.dispose();
          throw Exception(
            started.permanentlyDenied
                ? 'Allow the microphone for Noa in Settings, then try again.'
                : 'Could not start the phone microphone.',
          );
        }
        _ownMic = mic;
        stream = started.stream;
        _log.info('Listening on the phone mic (own recorder)');
      } else {
        _log.info('Listening on the phone mic (shared with Phone mode)');
      }
    }

    _sub = stream!.listen((bytes) {
      final pcm = VoiceActivityService.pcm16ToFloat(bytes);
      if (pcm.isNotEmpty) {
        onPcm(pcm);
      }
    });
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    final mic = _ownMic;
    _ownMic = null;
    if (mic != null) {
      await mic.stop();
      mic.dispose();
    }
    if (_suspended) {
      _suspended = false;
      try {
        _ref
            .read(voiceActivityServiceProvider.notifier)
            .resumeInference(force: true);
      } catch (e) {
        _log.warning('resumeInference failed: $e');
      }
    }
  }
}
