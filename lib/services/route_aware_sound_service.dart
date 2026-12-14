import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/core/utils/audio_resampler.dart';
import 'package:noa/core/utils/audio_route_device_mode.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/services/audio_management_service.dart';

final _log = Logger('RouteAwareSound');

/// Plays short WAV cues on the user's selected audio output.
///
/// Halo glasses route → LC3 when a Halo link is up; otherwise falls back to
/// phone speaker so connect-start / post-disconnect cues still hear.
final routeAwareSoundServiceProvider = Provider<RouteAwareSoundService>((ref) {
  final service = RouteAwareSoundService(ref);
  ref.onDispose(service.dispose);
  return service;
});

class RouteAwareSoundService {
  RouteAwareSoundService(this._ref) {
    AudioFocusRecovery.addResumeHandler(_onAudioFocusResume);
  }

  final Ref _ref;

  AudioPlayer? _player;
  Future<void> _playLock = Future<void>.value();
  bool _wantsPlay = false;

  static const double _defaultVolume = 1.0;
  static const Duration _playbackTimeout = Duration(seconds: 4);

  /// Silence sent before every Halo cue (speaker warm-up is ~200 ms).
  static const int _cueLeadInMs = 250;

  /// Fire-and-forget cue on the current audio route.
  void play(String assetPath, {double volume = _defaultVolume}) {
    unawaited(_playQueued(assetPath, volume: volume));
  }

  /// Plays a 16 kHz mono WAV on the Halo speaker when the output route is
  /// the glasses and the link is up. Returns the clip's length so a caller
  /// that sequences after it can wait it out, or null when Halo did not take
  /// it and the caller should use the phone.
  Future<Duration?> playOnHaloIfRouted(String wavAssetPath) async {
    final route = _ref.read(audioOutputProvider);
    final preferHalo =
        !_ref.read(glasslessModeNotifierProvider) &&
        AudioRouteDeviceMode.isHaloGlassesRoute(route) &&
        _ref.read(deviceControllerProvider).device?.type ==
            BrilliantDeviceType.halo;
    if (!preferHalo) {
      return null;
    }
    final pcmBytes = await _tryPlayOnHaloPcmBytes(wavAssetPath);
    if (pcmBytes == null) {
      return null;
    }
    const bytesPerSecond = DeviceController.haloSpeakerLc3SampleRateHz * 2;
    return Duration(milliseconds: pcmBytes * 1000 ~/ bytesPerSecond);
  }

  /// [_tryPlayOnHalo] that also reports how many PCM bytes were queued.
  Future<int?> _tryPlayOnHaloPcmBytes(String assetPath) async {
    _lastHaloPcmBytes = 0;
    final played = await _tryPlayOnHalo(assetPath);
    return played ? _lastHaloPcmBytes : null;
  }

  int _lastHaloPcmBytes = 0;

  Future<void> stop() async {
    _wantsPlay = false;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  void dispose() {
    AudioFocusRecovery.removeResumeHandler(_onAudioFocusResume);
    unawaited(stop());
    unawaited(_player?.dispose());
    _player = null;
  }

  void _onAudioFocusResume() {
    if (!_wantsPlay) {
      return;
    }
    final player = _player;
    if (player == null) {
      return;
    }
    final state = player.playerState;
    if (state.processingState == ProcessingState.completed ||
        state.processingState == ProcessingState.idle) {
      return;
    }
    if (!state.playing) {
      unawaited(
        player.play().catchError((Object e) {
          _log.fine('Resume after focus failed: $e');
        }),
      );
    }
  }

  Future<void> _playQueued(String assetPath, {required double volume}) async {
    final previous = _playLock;
    final done = Completer<void>();
    _playLock = done.future;
    await previous;
    try {
      await _playImpl(assetPath, volume: volume);
    } finally {
      _wantsPlay = false;
      if (!done.isCompleted) {
        done.complete();
      }
    }
  }

  Future<void> _playImpl(String assetPath, {required double volume}) async {
    final route = _ref.read(audioOutputProvider);
    if (route == AudioConstants.none) {
      _log.fine('Audio muted — skip cue $assetPath');
      return;
    }

    final phoneMode = _ref.read(glasslessModeNotifierProvider);
    final isHaloDevice =
        _ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    final preferHalo =
        !phoneMode &&
        AudioRouteDeviceMode.isHaloGlassesRoute(route) &&
        isHaloDevice;

    if (preferHalo) {
      final played = await _tryPlayOnHalo(assetPath);
      if (played) {
        return;
      }
      _log.fine('Halo cue unavailable — falling back to phone speaker');
      await _playLocal(assetPath, AudioConstants.speaker, volume: volume);
      return;
    }

    await _playLocal(assetPath, route, volume: volume);
  }

  Future<bool> _tryPlayOnHalo(String assetPath) async {
    final device = _ref.read(deviceControllerProvider).device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return false;
    }
    // The device object outlives the link (logout, drop): starting the
    // speaker then only times out after 2 s and files a false crash.
    if (_ref.read(appStateManagerProvider).bluetoothStatus ==
        AppBluetoothStatus.disconnected) {
      _log.fine('Halo link down — cue on phone instead');
      return false;
    }

    final deviceCtrl = _ref.read(deviceControllerProvider.notifier);
    try {
      await deviceCtrl.startHaloSpeakerOutput();
      // Cues can run right after barge/clear — force startPlayback if armed-but-silent.
      await deviceCtrl.ensureHaloSpeakerPlayback(forcePlaybackRearm: true);
    } catch (e, st) {
      _log.warning('Halo speaker start failed for cue: $e', e, st);
      return false;
    }

    late final Uint8List pcm;
    try {
      final data = await rootBundle.load(assetPath);
      final wav = data.buffer.asUint8List();
      final extracted = AudioResampler.extractWavPcm(wav);
      if (extracted == null || extracted.isEmpty) {
        _log.warning('Cue WAV has no PCM payload: $assetPath');
        return false;
      }
      // Silence first: the speaker was just (re)started for this cue and its
      // first ~200 ms are swallowed by the warm-up, which ate whole coins.
      final leadIn = Uint8List(
        DeviceController.haloSpeakerLc3SampleRateHz * _cueLeadInMs ~/ 1000 * 2,
      );
      pcm = Uint8List(leadIn.length + extracted.length)
        ..setRange(leadIn.length, leadIn.length + extracted.length, extracted);
    } catch (e, st) {
      _log.warning('Failed to load cue asset $assetPath: $e', e, st);
      return false;
    }

    try {
      await deviceCtrl.enqueueHaloSpeakerAudio(
        pcm,
        inputSampleRate: DeviceController.haloSpeakerLc3SampleRateHz,
      );
      _log.info('Halo cue enqueued $assetPath (${pcm.length}b PCM @16kHz)');
      _lastHaloPcmBytes = pcm.length;
      return true;
    } catch (e, st) {
      _log.warning('Halo cue enqueue failed: $e', e, st);
      return false;
    }
  }

  Future<void> _playLocal(
    String assetPath,
    String route, {
    required double volume,
  }) async {
    await _applyAudioRoute(route);

    // Hold voice session only for the cue; release so AirPods can reclaim.
    await LiveKitNativeAudioSession.acquireVoiceSession(reason: 'sfx_cue');
    final player = _player ??= AudioPlayer();

    try {
      await player.stop();
      await player.setAsset(assetPath);
      await player.setVolume(volume);
      _wantsPlay = true;
      await player.play();

      await player.playerStateStream
          .firstWhere((s) => s.processingState == ProcessingState.completed)
          .timeout(_playbackTimeout);
    } catch (e) {
      _log.warning('Local cue playback failed ($assetPath): $e');
    } finally {
      _wantsPlay = false;
      await LiveKitNativeAudioSession.releaseVoiceSession(reason: 'sfx_cue');
    }
  }

  Future<void> _applyAudioRoute(String route) async {
    final audio = AudioManagementService.instance;
    switch (route) {
      case AudioConstants.speaker:
        await audio.setAudioDevice(AudioConstants.speaker);
      case AudioConstants.bluetooth:
      case AudioConstants.headphones:
        if (Platform.isIOS) {
          final headset = await audio.isBluetoothA2dpConnected();
          await audio.setAudioDevice(
            headset ? AudioConstants.bluetooth : AudioConstants.speaker,
          );
        } else {
          await audio.setAudioDevice(AudioConstants.bluetooth);
        }
      case AudioConstants.auto:
        await audio.autoOptimizeBluetoothAudio();
      default:
        await audio.autoOptimizeBluetoothAudio();
    }
  }
}
