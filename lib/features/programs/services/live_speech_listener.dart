import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/services/live_mic.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/stt/streaming_whisper_transcriber.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// The voice side of a live text step (Teleprompter, Live Captions, Live
/// Translator): live mic PCM into on-device voice detection (Silero, one call
/// per 32 ms frame) and streaming Whisper. Reports every frame (voiced or
/// not) and every running-text update; [committedText] / [partialText] split
/// that text into closed segments and the open tail.
class LiveSpeechListener {
  LiveSpeechListener(
    this._ref, {
    required this.onHalo,
    required this.onVoiceFrame,
    required this.onText,
    this.language,
  });

  static final _log = Logger('LiveSpeech');
  static const int frameMs = 32;
  static const int _frameSamples = 512;

  /// No Halo audio this long after start: ask Halo to start its mic. A live
  /// Halo mic sends audio every few milliseconds, so half a second of
  /// silence means it is off (after a standby wake, the first words were
  /// lost while this waited 2 s).
  static const Duration _micWatchdog = Duration(milliseconds: 500);

  final Ref _ref;
  final bool onHalo;
  final void Function(bool voiced) onVoiceFrame;
  final void Function(String text) onText;

  /// Whisper language code; null = the user's voice language.
  final String? language;

  /// Closed segments so far (final text).
  String get committedText => _whisper?.committedText ?? '';

  /// The open tail Whisper is still re-transcribing.
  String get partialText => _whisper?.partialText ?? '';

  LiveMic? _mic;
  StreamingWhisperTranscriber? _whisper;
  final List<double> _buffer = [];
  bool _busy = false;
  bool _needsReset = true;
  bool _running = false;
  bool _visionHeld = false;
  int _samples = 0;

  static const String _visionHoldReason = 'live_speech';

  Future<void> start() async {
    _running = true;
    // Image captions swap Whisper out of the NPU once voice looks idle, and
    // a step that listens by itself suspends voice detection. Hold them for
    // the whole run, and stop one already running, as note-taking does.
    final vision = _ref.read(visionLanguageServiceProvider.notifier);
    vision.beginVoiceHold(_visionHoldReason);
    _visionHeld = true;
    vision.preemptForVoice(_visionHoldReason);
    // A caption cancelled just now parks its engines; let that finish before
    // opening Whisper (the two together froze the app for 24 s).
    await vision.whenIdle();
    if (!_running) {
      return;
    }
    final registry = _ref.read(modelRegistryProvider.notifier);
    final whisper = StreamingWhisperTranscriber(
      ensureWhisperReady: registry.ensureWhisperReadyForInference,
      language: () =>
          language ?? _ref.read(currentVoiceLanguageProvider).whisperCode,
      isMounted: () => _running,
    );
    _whisper = whisper;
    whisper.start(
      seed: const [],
      onText: (text) {
        if (_running) {
          onText(text);
        }
      },
      onUnavailable: (reason) {
        _log.warning('[LiveSpeech] speech stream unavailable: $reason');
      },
    );
    final mic = LiveMic(_ref);
    _mic = mic;
    await mic.start(onHalo: onHalo, onPcm: _onPcm);
    if (onHalo) {
      unawaited(_watchHaloMic());
    }
  }

  Future<void> stop() async {
    _running = false;
    _whisper?.cancel();
    _whisper = null;
    _buffer.clear();
    await _mic?.stop();
    _mic = null;
    if (_visionHeld) {
      _visionHeld = false;
      _ref
          .read(visionLanguageServiceProvider.notifier)
          .endVoiceHold(_visionHoldReason);
    }
  }

  Future<void> _watchHaloMic() async {
    await Future<void>.delayed(_micWatchdog);
    if (!_running || _samples > 0) {
      return;
    }
    _log.info(
      '[LiveSpeech] no Halo audio after ${_micWatchdog.inMilliseconds} ms '
      '— starting the Halo mic',
    );
    try {
      await _ref
          .read(haloDeviceBusProvider.notifier)
          .startListening(_ref.read(connectedBluetoothDeviceProvider));
    } catch (e) {
      _log.warning('[LiveSpeech] startListening failed: $e');
    }
  }

  void _onPcm(List<double> samples) {
    if (!_running) {
      return;
    }
    _samples += samples.length;
    _whisper?.onSamples(samples);
    _buffer.addAll(samples);
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_busy) {
      return;
    }
    _busy = true;
    try {
      while (_running && _buffer.length >= _frameSamples) {
        final frame = _buffer.sublist(0, _frameSamples);
        _buffer.removeRange(0, _frameSamples);
        final voiced = await _isVoiced(frame);
        if (!voiced) {
          _whisper?.onPause();
        }
        if (_running) {
          onVoiceFrame(voiced);
        }
      }
    } finally {
      _busy = false;
    }
  }

  Future<bool> _isVoiced(List<double> frame) async {
    final input = <String, dynamic>{'audio': qlipInferAudioInput(frame)};
    if (_needsReset) {
      input['reset_state'] = true;
      _needsReset = false;
    }
    try {
      final result = await QlipSdk.infer(
        modelName: ModelConstants.vadModelName,
        inputJson: input,
      );
      final prob =
          (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
      return prob >= PipelineConfig.vadThreshold;
    } catch (e) {
      _log.warning('[LiveSpeech] VAD infer failed: $e');
      return false;
    }
  }
}
