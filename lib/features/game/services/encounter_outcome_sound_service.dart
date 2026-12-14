import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:just_audio/just_audio.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/services/audio_management_service.dart';
import 'package:noa/services/route_aware_sound_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _log = Logger('EncounterOutcomeSound');

/// Short win/lose stingers for PvE/PvP outcome overlays.
///
/// Respects the user's audio output route (phone speaker vs Bluetooth/Halo).
final encounterOutcomeSoundServiceProvider =
    Provider<EncounterOutcomeSoundService>((ref) {
      final service = EncounterOutcomeSoundService(ref);
      ref.onDispose(service.dispose);
      return service;
    });

class EncounterOutcomeSoundService {
  EncounterOutcomeSoundService(this._ref) {
    AudioFocusRecovery.addResumeHandler(_onAudioFocusResume);
  }

  final Ref _ref;

  AudioPlayer? _player;
  Future<void> _playLock = Future<void>.value();
  bool _wantsPlay = false;

  /// Bumped by [stop], so a play still setting up never starts after it.
  int _generation = 0;

  /// While a sting is queued on the Halo speaker ([stop] clears it then).
  DateTime? _haloStingUntil;

  /// 16 kHz mono WAV: the Halo speaker path takes only this format, and
  /// the phone plays the same files.
  static const String winAsset = 'assets/sounds/win.wav';
  static const String loseAsset = 'assets/sounds/lose.wav';
  static const Duration _playbackTimeout = Duration(seconds: 8);

  /// Plays the outcome sting and returns when playback finishes (or times out).
  Future<void> play({required bool isVictory}) async {
    final previous = _playLock;
    final done = Completer<void>();
    _playLock = done.future;
    await previous;
    try {
      await _playImpl(isVictory: isVictory);
    } finally {
      _wantsPlay = false;
      if (!done.isCompleted) {
        done.complete();
      }
    }
  }

  Future<void> stop() async {
    _generation++;
    _wantsPlay = false;
    final haloUntil = _haloStingUntil;
    _haloStingUntil = null;
    if (haloUntil != null && DateTime.now().isBefore(haloUntil)) {
      // The sting already went to Halo's speaker queue: clear it, or it plays
      // on after the outcome closes.
      _ref
          .read(deviceControllerProvider.notifier)
          .clearHaloSpeakerQueue(reason: 'outcomeStingStop');
    }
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

  Future<void> _playImpl({required bool isVictory}) async {
    final generation = _generation;
    final route = _ref.read(audioOutputProvider);
    if (route == AudioConstants.none) {
      _log.fine('Audio muted — skip outcome sting');
      return;
    }

    final isHalo =
        _ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    final shouldPlayLocal =
        route == AudioConstants.speaker ||
        route == AudioConstants.headphones ||
        (!isHalo && route != AudioConstants.none);

    // Wearing Halo: play the sting on its speaker, and wait it out so the
    // outcome line and its voice still follow it, as on the phone.
    final haloLength = await _ref
        .read(routeAwareSoundServiceProvider)
        .playOnHaloIfRouted(isVictory ? winAsset : loseAsset);
    if (haloLength != null) {
      _log.info('Outcome sting on Halo (${haloLength.inMilliseconds} ms)');
      if (generation != _generation) {
        // Closed while the sting was being queued.
        _ref
            .read(deviceControllerProvider.notifier)
            .clearHaloSpeakerQueue(reason: 'outcomeStingStop');
        return;
      }
      _haloStingUntil = DateTime.now().add(haloLength);
      await Future<void>.delayed(haloLength);
      return;
    }

    if (!shouldPlayLocal && route == AudioConstants.bluetooth && isHalo) {
      _log.fine(
        'Halo BLE audio route, Halo unavailable — outcome sting on phone speaker',
      );
      await AudioManagementService.instance.setAudioDevice(
        AudioConstants.speaker,
      );
    } else {
      await _applyAudioRoute(route);
    }

    await LiveKitNativeAudioSession.acquireVoiceSession(reason: 'sfx_outcome');
    final player = _player ??= AudioPlayer();
    final asset = isVictory ? winAsset : loseAsset;

    try {
      await player.stop();
      await player.setAsset(asset);
      await player.setVolume(1.0);
      if (generation != _generation) {
        // Closed while the player was being set up.
        return;
      }
      _wantsPlay = true;
      await player.play();

      await player.playerStateStream
          .firstWhere((s) => s.processingState == ProcessingState.completed)
          .timeout(_playbackTimeout);
    } catch (e) {
      _log.warning('Outcome sting playback failed: $e');
    } finally {
      _wantsPlay = false;
      await LiveKitNativeAudioSession.releaseVoiceSession(
        reason: 'sfx_outcome',
      );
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
