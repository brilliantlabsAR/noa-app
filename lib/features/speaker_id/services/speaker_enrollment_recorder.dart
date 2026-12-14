import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/permission_service.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:record/record.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'speaker_enrollment_recorder.g.dart';

final _log = Logger('SpeakerEnrollmentRecorder');

/// Thrown when phone-mic enrollment cannot start because the OS microphone
/// permission is denied — UI shows a Settings-oriented message, not a retry.
class MicrophonePermissionDeniedException implements Exception {
  const MicrophonePermissionDeniedException();

  @override
  String toString() => 'MicrophonePermissionDeniedException';
}

/// Captures mono 16 kHz PCM for speaker enrollment (Halo LC3 or phone mic).
@Riverpod(keepAlive: true)
SpeakerEnrollmentRecorder speakerEnrollmentRecorder(Ref ref) {
  return SpeakerEnrollmentRecorder(ref);
}

class SpeakerEnrollmentRecorder {
  SpeakerEnrollmentRecorder(this._ref);

  final Ref _ref;

  final List<double> _samples = [];
  StreamSubscription<Uint8List>? _pcmSub;
  StreamSubscription<Uint8List>? _bleSub;
  RxAudio? _rxAudio;
  AudioRecorder? _phoneRecorder;
  BrilliantDevice? _activeHaloDevice;
  bool _recording = false;
  int _captureEpoch = 0;

  /// Sample count at the start of the post-onset timed window.
  ///
  /// Progress / min / max must count audio *after* this mark — not the
  /// preroll hush kept by [trimLeadingTo], or a 1.5 s preroll would burn
  /// most of a 2.5–5 s budget and cut real speech short.
  int _timedWindowAnchor = 0;

  bool get isRecording => _recording;

  List<double> get capturedSamples => List<double>.unmodifiable(_samples);

  /// Samples captured after [markTimedWindowStart] (excludes preroll).
  int get timedWindowSamples {
    final n = _samples.length - _timedWindowAnchor;
    return n < 0 ? 0 : n;
  }

  /// Drop samples before [keepFrom] so the timed window starts at speech onset
  /// (with optional preroll already accounted for by the caller).
  void trimLeadingTo(int keepFrom) {
    final start = keepFrom.clamp(0, _samples.length);
    if (start <= 0) {
      return;
    }
    _samples.removeRange(0, start);
    _log.info('[EnrollRec] Trimmed leading $start samples before timed window');
  }

  /// Call once after [trimLeadingTo] — timers measure from here, not mic-open.
  void markTimedWindowStart() {
    _timedWindowAnchor = _samples.length;
    _log.info(
      '[EnrollRec] Timed window anchor=$_timedWindowAnchor '
      '(post-onset capture starts now)',
    );
  }

  /// Pre-init LC3 so Start does not wait on decoder initialize.
  Future<void> prepareHaloCapture() async {
    if (!kMicUsesLc3) {
      return;
    }
    try {
      await _ref.read(lc3DecoderNotifierProvider.notifier).ensureReady();
    } catch (e) {
      _log.warning('[EnrollRec] prepareHaloCapture: $e');
    }
  }

  Future<void> start({
    required BrilliantDevice? haloDevice,
    required bool glassless,
  }) async {
    await stop(discard: true);
    final epoch = ++_captureEpoch;
    _samples.clear();
    _timedWindowAnchor = 0;
    _recording = true;

    if (glassless || haloDevice == null) {
      await _startPhoneCapture(epoch);
      return;
    }

    await _startHaloCapture(haloDevice, epoch);
  }

  Future<void> stop({bool discard = false}) async {
    _captureEpoch++;
    _recording = false;
    await _pcmSub?.cancel();
    _pcmSub = null;
    await _bleSub?.cancel();
    _bleSub = null;
    _rxAudio?.detach();
    _rxAudio = null;

    final phoneRecorder = _phoneRecorder;
    if (phoneRecorder != null) {
      try {
        await phoneRecorder.stop();
      } catch (_) {}
      try {
        phoneRecorder.dispose();
      } catch (_) {}
      if (identical(_phoneRecorder, phoneRecorder)) {
        _phoneRecorder = null;
      }
      // iOS enrollment keeps the prior capture path (no IosAudioSession hold).
    }

    final device = _activeHaloDevice;
    _activeHaloDevice = null;
    if (device != null) {
      try {
        await _ref.read(haloDeviceBusProvider.notifier).stopListening(device);
      } catch (e) {
        _log.fine('[EnrollRec] stopListening: $e');
      }
    }

    if (discard) {
      _samples.clear();
      _timedWindowAnchor = 0;
    }
  }

  Future<void> _startPhoneCapture(int epoch) async {
    _phoneRecorder = AudioRecorder();
    // Android: LiveKit often already holds the audio session — surface the
    // OS mic prompt explicitly. iOS enrollment was stable with hasPermission
    // alone; keep that path unchanged.
    if (Platform.isAndroid) {
      try {
        await PermissionService().requestGlassesPermissions();
      } catch (e) {
        _log.fine('[EnrollRec] PermissionService mic request: $e');
      }
      if (!_isCurrentCapture(epoch)) {
        _phoneRecorder?.dispose();
        _phoneRecorder = null;
        return;
      }
    }
    // In-context mic gate: [AudioRecorder.hasPermission] shows the OS prompt
    // when still undetermined and returns false when denied.
    final micAllowed = await _phoneRecorder!.hasPermission();
    if (!_isCurrentCapture(epoch)) {
      _phoneRecorder?.dispose();
      _phoneRecorder = null;
      return;
    }
    if (!micAllowed) {
      _phoneRecorder!.dispose();
      _phoneRecorder = null;
      _recording = false;
      _log.info('[EnrollRec] Phone mic permission denied');
      throw const MicrophonePermissionDeniedException();
    }
    // Android needs voiceCommunication + AEC while LiveKit holds the session
    // (else cold-start zeros). iOS keeps the simple RecordConfig that worked.
    final RecordConfig config;
    if (Platform.isAndroid) {
      config = PhoneMicService.phoneCaptureRecordConfig(
        sampleRate: SpeakerIdConstants.sampleRate,
      );
    } else {
      config = const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        numChannels: 1,
        sampleRate: SpeakerIdConstants.sampleRate,
        // record 7.2 defaults to pause when the input device goes away and
        // nothing here calls resume(); follow moves to the new default mic.
        audioRouteChange: AudioRouteChangeMode.follow,
      );
    }
    final stream = await _phoneRecorder!.startStream(config);
    if (!_isCurrentCapture(epoch)) {
      try {
        await _phoneRecorder?.stop();
      } catch (_) {}
      _phoneRecorder?.dispose();
      _phoneRecorder = null;
      return;
    }
    _pcmSub = stream.listen((bytes) {
      if (!_recording) {
        return;
      }
      _samples.addAll(VoiceActivityService.pcm16ToFloat(bytes));
    });
    _log.info(
      '[EnrollRec] Phone mic capture started '
      '(${Platform.isAndroid ? "android-voiceComm" : "ios-simple"})',
    );
  }

  bool _isCurrentCapture(int epoch) => _recording && epoch == _captureEpoch;

  Future<void> _startHaloCapture(BrilliantDevice device, int epoch) async {
    _activeHaloDevice = device;
    if (kMicUsesLc3) {
      final decoder = _ref.read(lc3DecoderNotifierProvider.notifier);
      try {
        await decoder.ensureReady();
      } catch (e) {
        if (_isCurrentCapture(epoch)) {
          _recording = false;
          _activeHaloDevice = null;
        }
        _log.warning('[EnrollRec] LC3 decoder not ready: $e');
        rethrow;
      }
      if (!_isCurrentCapture(epoch)) {
        return;
      }
      decoder.clearBuffer();
      final pcmStream = decoder.outputStream;
      if (pcmStream != null) {
        _pcmSub = pcmStream.listen(_onPcmChunk);
      }
    }

    if (!_isCurrentCapture(epoch)) {
      return;
    }

    _rxAudio = RxAudio(streaming: true);
    _bleSub = _rxAudio!.attach(device.dataResponse).listen((bytes) {
      if (!_recording || bytes.isEmpty) {
        return;
      }
      if (kMicUsesLc3) {
        _ref
            .read(lc3DecoderNotifierProvider.notifier)
            .sendBytes(bytes.toList());
      } else {
        _onPcmChunk(bytes);
      }
    }, onError: (Object e) => _log.warning('[EnrollRec] BLE audio error: $e'));

    await _sendHaloMicRestart(device);
    if (!_isCurrentCapture(epoch)) {
      return;
    }
    _log.info('[EnrollRec] Halo mic capture started');
  }

  /// Lua `microphone.start()` can silently fail right after a fresh connect
  /// (hardware not settled) — always stop first so the mic restarts cleanly,
  /// mirroring the LiveKit session-init sequence.
  ///
  /// After stop→start the shared LC3 decoder must [resetDecoderAsync] or
  /// stale MDCT overlap emits near-zero PCM for 10+ s (UI still advances on
  /// sample count → "Too quiet" even when the user shouts).
  Future<void> _sendHaloMicRestart(BrilliantDevice device) async {
    final bus = _ref.read(haloDeviceBusProvider.notifier);
    try {
      await bus.stopListening(device);
    } catch (e) {
      _log.fine('[EnrollRec] mic stop before start (non-fatal): $e');
    }
    // Same 200 ms settle as LiveKit overlay mic cycle — Lua can drop
    // startListening if stop→start is too tight.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await bus.startListening(device);
    if (kMicUsesLc3) {
      final decoder = _ref.read(lc3DecoderNotifierProvider.notifier);
      decoder.clearBuffer();
      await decoder.resetDecoderAsync();
      _log.info('[EnrollRec] LC3 decoder reset after Halo mic restart');
    }
    // Drop any PCM decoded before MDCT reset (near-zero / garbled).
    if (_recording) {
      _samples.clear();
      _timedWindowAnchor = 0;
    }
  }

  void _onPcmChunk(Uint8List bytes) {
    if (!_recording) {
      return;
    }
    _samples.addAll(VoiceActivityService.pcm16ToFloat(bytes));
  }

  double get progress {
    final target =
        (SpeakerIdConstants.enrollmentDurationSec *
                SpeakerIdConstants.sampleRate)
            .round();
    if (target <= 0) {
      return 0.0;
    }
    return (timedWindowSamples / target).clamp(0.0, 1.0);
  }

  bool get hasMaxDuration {
    final maxSamples =
        (SpeakerIdConstants.enrollmentMaxDurationSec *
                SpeakerIdConstants.sampleRate)
            .round();
    return timedWindowSamples >= maxSamples;
  }

  bool get hasMinCaptureDuration {
    final minSamples =
        (SpeakerIdConstants.enrollmentDurationSec *
                SpeakerIdConstants.sampleRate)
            .round();
    return timedWindowSamples >= minSamples;
  }

  bool get hasMinimumDuration {
    return _samples.length >= SpeakerIdConstants.minEnrollmentSamples;
  }

  /// Resolves when the first PCM arrives (or [timeout]). Call after [start].
  Future<bool> waitForAudio({
    Duration timeout = const Duration(milliseconds: 2000),
  }) async {
    if (_samples.isNotEmpty) {
      return true;
    }
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (!_recording) {
        return false;
      }
      if (_samples.isNotEmpty) {
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return _samples.isNotEmpty;
  }

  /// Android-only: cold-start often delivers all-zero PCM while AudioRecord
  /// warms up. "Live" = non-dead samples (quiet ambient OK). Do **not** require
  /// [SpeakerIdConstants.minRms] — that is post-onset speech quality.
  Future<bool> waitForLivePhonePcm({
    Duration timeout = const Duration(milliseconds: 2500),
  }) async {
    final deadline = DateTime.now().add(timeout);
    const window = 1280; // 80 ms @ 16 kHz
    while (DateTime.now().isBefore(deadline)) {
      if (!_recording) {
        return false;
      }
      if (_samples.length >= window &&
          _recentWindowIsLive(_samples, window: window)) {
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return _samples.length >= window &&
        _recentWindowIsLive(_samples, window: window);
  }

  /// Exposed for unit tests — recent window above mic-live floor (not speech).
  static bool recentWindowIsLive(
    List<double> samples, {
    int window = 1280,
    double minRms = SpeakerIdConstants.enrollmentMicLiveMinRms,
  }) {
    if (samples.length < window) {
      return false;
    }
    final start = samples.length - window;
    final rms = SpeakerIdService.computeRms(
      samples.sublist(start, samples.length),
    );
    return rms >= minRms;
  }

  bool _recentWindowIsLive(List<double> samples, {required int window}) {
    return recentWindowIsLive(samples, window: window);
  }

  Future<void> _restartPhoneCaptureOnce(int epoch) async {
    await _pcmSub?.cancel();
    _pcmSub = null;
    final phoneRecorder = _phoneRecorder;
    if (phoneRecorder != null) {
      try {
        await phoneRecorder.stop();
      } catch (_) {}
      try {
        phoneRecorder.dispose();
      } catch (_) {}
      if (identical(_phoneRecorder, phoneRecorder)) {
        _phoneRecorder = null;
      }
    }
    if (!_isCurrentCapture(epoch)) {
      return;
    }
    _samples.clear();
    _timedWindowAnchor = 0;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!_isCurrentCapture(epoch)) {
      return;
    }
    await _startPhoneCapture(epoch);
  }

  /// [waitForAudio] with one BLE mic restart in between — right after connect
  /// the first `startListening` can be dropped while the device is still
  /// finishing post-connection setup, so a single nudge recovers silently
  /// instead of failing enrollment with "we didn't hear the mic".
  ///
  /// Android phone: wait for non-dead PCM (all-zeros are not "live"); restart
  /// the recorder once if the cold-start buffer stays zero. Quiet ambient OK.
  ///
  /// iOS phone: keep the prior path — any PCM is enough (never had the
  /// zero-buffer issue; avoid introducing live-gate / restart regressions).
  Future<bool> waitForFirstAudioWithRetry() async {
    if (_activeHaloDevice != null) {
      var gotAudio = await waitForAudio();
      if (!gotAudio) {
        final device = _activeHaloDevice;
        if (device == null || !_recording) {
          return false;
        }
        _log.info('[EnrollRec] No PCM after start — restarting Halo mic once');
        try {
          await _sendHaloMicRestart(device);
        } catch (e) {
          _log.warning('[EnrollRec] Halo mic restart failed: $e');
          return false;
        }
        gotAudio = await waitForAudio(
          timeout: const Duration(milliseconds: 4000),
        );
      }
      if (gotAudio) {
        _logInitialEnergy();
      }
      return gotAudio;
    }

    // iOS phone — stable prior path.
    if (!Platform.isAndroid) {
      final gotAudio = await waitForAudio();
      if (gotAudio) {
        _logInitialEnergy();
      }
      return gotAudio;
    }

    // Android phone — mic live ≠ user speaking.
    final epoch = _captureEpoch;
    var gotLive = await waitForLivePhonePcm();
    if (!gotLive && _isCurrentCapture(epoch)) {
      _log.info(
        '[EnrollRec] No live PCM after start — restarting phone mic once '
        '(samples=${_samples.length})',
      );
      try {
        await _restartPhoneCaptureOnce(epoch);
      } catch (e) {
        _log.warning('[EnrollRec] Phone mic restart failed: $e');
        return false;
      }
      gotLive = await waitForLivePhonePcm(
        timeout: const Duration(milliseconds: 4000),
      );
    }
    if (gotLive) {
      _logInitialEnergy();
    }
    return gotLive;
  }

  /// Field proof that Halo enroll PCM carries energy (not all-zero LC3).
  void _logInitialEnergy() {
    if (_samples.isEmpty) {
      return;
    }
    final n = math.min(_samples.length, SpeakerIdConstants.sampleRate ~/ 2);
    final rms = SpeakerIdService.computeRms(_samples.sublist(0, n));
    _log.info(
      '[EnrollRec] First $n samples RMS=${rms.toStringAsFixed(4)} '
      '(total=${_samples.length})',
    );
  }
}
