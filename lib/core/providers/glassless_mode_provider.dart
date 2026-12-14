import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/utils/ios_audio_session.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/services/permission_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'glassless_mode_provider.g.dart';

final _log = Logger('GlasslessMode');

// =============================================================================
// PhoneMicService — captures raw 16kHz/16-bit/mono PCM from the phone mic.
//
// Feeds the LiveKit `user_audio` data channel with the same byte format as
// the Halo glasses mic after LC3 decoding.
// =============================================================================

class PhoneMicService {
  AudioRecorder _recorder =
      AudioRecorder(); // non-final: recreated on each stop()
  bool _active = false;
  StreamSubscription<RecordState>? _stateSub;

  /// Invoked on recorder pause/stop that [stop] did not request
  /// (audio-focus loss, e.g. incoming phone call).
  void Function(String reason)? onUnexpectedInterruption;

  /// Invoked when the recorder returns to [RecordState.record] after an
  /// unexpected pause (e.g. phone call ended).
  void Function()? onInterruptionEnded;

  bool _interruptedByFocusLoss = false;

  /// True while [stop] is tearing down — ignore recorder state churn.
  bool _expectingStop = false;

  /// iOS + builtin AEC: capture comes from the app's own voice-processing
  /// engine (`PhoneVoiceEngine.swift`), which also plays local TTS — so TTS is
  /// the echo-cancel reference. `record` ran VP in a separate engine that
  /// never saw our TTS.
  static const _nativeChannel = MethodChannel(
    'xyz.brilliant.noa/phone_voice_engine',
  );
  static const _nativeMicEvents = EventChannel(
    'xyz.brilliant.noa/phone_voice_engine/mic',
  );
  bool _usingNativeEngine = false;

  /// True while phone capture runs on the native VP engine (TTS is its
  /// echo-cancel reference). Barge-in reads this to verify in parallel.
  static bool get nativeVoiceEngineLive => _nativeVoiceEngineLive;
  static bool _nativeVoiceEngineLive = false;

  /// Whether the mic capture loop is currently owned by this service.
  bool get isActive => _active;

  /// Sample rate used for capture. [AudioResampler.downsample16to8] converts
  /// this to 8kHz before the data is published on the `user_audio` topic.
  static const int captureSampleRate = 16000;

  /// Platform AEC when preference is [AecMode.builtin] (SDK voice_assistant).
  static bool _platformAecForPhoneCapture() {
    if (!VasCapability.isOnDeviceListeningSupported()) {
      return true;
    }
    return UserPrefs().aecMode == AecMode.builtin;
  }

  /// Shared phone-mic [RecordConfig] (session + speaker enrollment).
  ///
  /// Android needs [AndroidAudioSource.voiceCommunication] + platform AEC/AGC
  /// or cold-start buffers stay near-zero while LiveKit holds the audio session.
  static RecordConfig phoneCaptureRecordConfig({
    int sampleRate = captureSampleRate,
  }) {
    final platformAec = _platformAecForPhoneCapture();
    return RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
      echoCancel: platformAec,
      noiseSuppress: platformAec,
      autoGain: platformAec,
      // record 7.2 defaults to pause when the input device goes away (headset
      // unplugged, Bluetooth mic lost) and nothing here calls resume().
      // Follow moves capture to the new default mic, as Android did before.
      audioRouteChange: AudioRouteChangeMode.follow,
      androidConfig: const AndroidRecordConfig(
        audioSource: AndroidAudioSource.voiceCommunication,
      ),
    );
  }

  /// Requests mic permission and starts streaming 16kHz/16-bit/mono PCM.
  /// Returns a record with:
  ///   • [stream]            — non-null when streaming successfully started
  ///   • [permanentlyDenied] — true when iOS Settings must be opened manually
  Future<({Stream<Uint8List>? stream, bool permanentlyDenied})>
  startStreaming() async {
    if (_active) {
      _log.warning('[PhoneMic] Already streaming — call stop() first');
      return (stream: null, permanentlyDenied: false);
    }

    // Always surface the OS mic prompt before voice capture (phone mode /
    // Settings voice setup). Avoids "we didn't hear the mic" from missing grant.
    try {
      await PermissionService().requestGlassesPermissions();
    } catch (e) {
      _log.warning('[PhoneMic] PermissionService mic request failed: $e');
    }

    final granted = await _recorder.hasPermission();
    if (!granted) {
      _log.warning(
        '[PhoneMic] Microphone permission denied by hasPermission()',
      );
      final status = await Permission.microphone.status;
      if (status.isPermanentlyDenied) {
        _log.warning('[PhoneMic] Permanently denied — must open Settings');
        return (stream: null, permanentlyDenied: true);
      }
      return (stream: null, permanentlyDenied: false);
    }

    try {
      await IosAudioSession.configureForPhoneCapture();
      final platformAec = _platformAecForPhoneCapture();
      if (Platform.isIOS &&
          platformAec &&
          UserPrefs().phoneVoiceEngineEnabled) {
        final stream = await _startNativeEngine();
        if (stream != null) {
          return (stream: stream, permanentlyDenied: false);
        }
        _log.warning(
          '[PhoneMic] native VP engine failed — falling back to record',
        );
      }
      final stream = await _recorder.startStream(phoneCaptureRecordConfig());
      _active = true;
      _watchRecorderState();
      _log.info(
        '[PhoneMic] Started — ${captureSampleRate}Hz / 16-bit / mono '
        '(record plugin, platformAec=$platformAec, '
        'aecMode=${UserPrefs().aecMode.name})',
      );
      return (stream: stream, permanentlyDenied: false);
    } catch (e) {
      _log.warning('[PhoneMic] startStream failed: $e');
      return (stream: null, permanentlyDenied: false);
    }
  }

  Future<Stream<Uint8List>?> _startNativeEngine() async {
    _nativeChannel.setMethodCallHandler(_onNativeEngineCall);
    // Frames before the caller listens are dropped natively (no sink yet).
    final stream = _nativeMicEvents.receiveBroadcastStream().map(
      (event) => event as Uint8List,
    );
    String? error;
    try {
      error = await _nativeChannel.invokeMethod<String>('startMic', {
        'autoGain': true,
      });
    } catch (e) {
      // MissingPluginException / PlatformException — fall back to record.
      error = '$e';
    }
    if (error != null) {
      _log.warning('[PhoneMic] native VP engine start: $error');
      _nativeChannel.setMethodCallHandler(null);
      return null;
    }
    _usingNativeEngine = true;
    _nativeVoiceEngineLive = true;
    _active = true;
    _log.info(
      '[PhoneMic] Started — ${captureSampleRate}Hz / 16-bit / mono '
      '(native VP engine: mic + TTS share builtin AEC)',
    );
    return stream;
  }

  Future<void> _onNativeEngineCall(MethodCall call) async {
    if (!_active || _expectingStop) {
      return;
    }
    switch (call.method) {
      case 'onInterruption':
        _interruptedByFocusLoss = true;
        _log.warning(
          '[PhoneMic] native engine interrupted (${call.arguments}) — '
          'audio focus lost (call/other app)',
        );
        onUnexpectedInterruption?.call('native_${call.arguments}');
      case 'onInterruptionEnded':
        if (_interruptedByFocusLoss) {
          _interruptedByFocusLoss = false;
          onInterruptionEnded?.call();
        }
    }
  }

  /// Focus loss pauses the recorder with no stream error/onDone — this state
  /// listener is the only prompt signal the mic went dead.
  void _watchRecorderState() {
    _stateSub?.cancel();
    _stateSub = _recorder.onStateChanged().listen((recordState) {
      if (!_active || _expectingStop) {
        return;
      }
      if (recordState == RecordState.record) {
        if (_interruptedByFocusLoss) {
          _interruptedByFocusLoss = false;
          onInterruptionEnded?.call();
        }
        return;
      }
      _interruptedByFocusLoss = true;
      _log.warning(
        '[PhoneMic] Recorder ${recordState.name} without stop() — '
        'audio focus lost (TTS/call/other app)',
      );
      onUnexpectedInterruption?.call('recorder_${recordState.name}');
    });
  }

  /// Stops mic capture. Safe to call when not active.
  Future<void> stop() async {
    if (!_active && !_expectingStop) {
      return;
    }
    _expectingStop = true;
    _active = false;
    _interruptedByFocusLoss = false;
    await _stateSub?.cancel();
    _stateSub = null;
    if (_usingNativeEngine) {
      _usingNativeEngine = false;
      _nativeVoiceEngineLive = false;
      try {
        _nativeChannel.setMethodCallHandler(null);
        await _nativeChannel.invokeMethod<void>('stopMic');
        _log.info('[PhoneMic] Stopped (native VP engine)');
      } catch (e) {
        _log.warning('[PhoneMic] native stop error (non-fatal): $e');
      } finally {
        await IosAudioSession.releasePhoneCapture();
        _expectingStop = false;
      }
      return;
    }
    try {
      await _recorder.stop();
      _log.info('[PhoneMic] Stopped');
    } catch (e) {
      _log.warning('[PhoneMic] stop() error (non-fatal): $e');
    } finally {
      try {
        await _recorder.dispose();
      } catch (_) {}
      _recorder = AudioRecorder();
      await IosAudioSession.releasePhoneCapture();
      _expectingStop = false;
    }
  }

  void dispose() {
    _stateSub?.cancel();
    _stateSub = null;
    _recorder.dispose();
    _active = false;
  }
}

// =============================================================================
// GlasslessModeNotifier — persisted Phone / Halo device mode toggle.
// =============================================================================

/// When enabled, the app uses the phone microphone for NOA sessions instead of
/// Halo BLE. Persisted across launches via [UserPrefs.glasslessModeEnabled].
@Riverpod(keepAlive: true)
class GlasslessModeNotifier extends _$GlasslessModeNotifier {
  @override
  bool build() {
    final value = UserPrefs().glasslessModeEnabled;
    VlmCapability.setBlockedByPhoneMode(value);
    _log.info('[GlasslessMode] enabled: $value');
    return value;
  }

  Future<void> toggle() async {
    final newValue = !state;
    state = newValue;
    VlmCapability.setBlockedByPhoneMode(newValue);
    await UserPrefs().saveGlasslessModeEnabled(newValue);
    _log.info('[GlasslessMode] toggled → $newValue');
  }

  Future<void> setEnabled(bool enabled) async {
    if (state == enabled) {
      return;
    }
    state = enabled;
    VlmCapability.setBlockedByPhoneMode(enabled);
    await UserPrefs().saveGlasslessModeEnabled(enabled);
    _log.info('[GlasslessMode] set → $enabled');
  }
}
