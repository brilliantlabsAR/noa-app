import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/services/voice_activity_service.dart';

enum SpeakerLabMicSource { phone, halo }

final _log = Logger('SpeakerLabMic');

/// Shared Halo LC3 / phone-mic tap for the Dev Tools speaker lab.
///
/// Pauses VAS inference while active so LC3 has a single listener.
class SpeakerLabMicSession {
  PhoneMicService? _phoneMic;
  StreamSubscription<Uint8List>? _audioSub;
  StreamSubscription<Uint8List>? _lc3Sub;
  bool _holdingPipeline = false;

  bool get isOpen => _holdingPipeline;

  Future<void> start({
    required WidgetRef ref,
    required SpeakerLabMicSource source,
    required void Function(List<double> samples) onPcm,
  }) async {
    await stop(ref);
    ref.read(voiceActivityServiceProvider.notifier).suspendInference();
    _holdingPipeline = true;

    if (source == SpeakerLabMicSource.phone) {
      await ref.read(voiceActivityServiceProvider.notifier).stopGlassless();
      _phoneMic = PhoneMicService();
      final res = await _phoneMic!.startStreaming();
      if (res.stream == null) {
        await stop(ref);
        throw Exception('Failed to start phone mic');
      }
      _audioSub = res.stream!.listen((bytes) {
        final pcm = VoiceActivityService.pcm16ToFloat(bytes);
        if (pcm.isNotEmpty) {
          onPcm(pcm);
        }
      });
      return;
    }

    final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
    await decoder.ensureReady();
    final outStream = decoder.outputStream;
    if (outStream == null) {
      await stop(ref);
      throw Exception('LC3 decoder not ready — Halo session must be live');
    }
    _lc3Sub = outStream.listen((bytes) {
      final pcm = VoiceActivityService.pcm16ToFloat(bytes);
      if (pcm.isNotEmpty) {
        onPcm(pcm);
      }
    });
  }

  Future<void> stop(WidgetRef ref) async {
    await _audioSub?.cancel();
    _audioSub = null;
    await _lc3Sub?.cancel();
    _lc3Sub = null;
    if (_phoneMic != null) {
      await _phoneMic!.stop();
      _phoneMic!.dispose();
      _phoneMic = null;
    }
    if (_holdingPipeline) {
      _holdingPipeline = false;
      try {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .resumeInference(force: true);
      } catch (e) {
        _log.warning('resumeInference failed: $e');
      }
    }
  }

  static bool haloLive(WidgetRef ref) {
    final glassless = ref.read(glasslessModeNotifierProvider);
    final connected = ref.read(connectedBluetoothDeviceProvider) != null;
    return !glassless && connected;
  }

  static bool phoneLive(WidgetRef ref) {
    return ref.read(glasslessModeNotifierProvider);
  }
}
