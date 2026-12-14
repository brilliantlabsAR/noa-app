import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/audio_route_device_mode.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/audio_management_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'audio_output_provider.g.dart';

final _log = Logger('AudioOutput_Provider');

@riverpod
class AudioSwitchingStatus extends _$AudioSwitchingStatus {
  @override
  bool build() => false;

  void setSwitching(bool isSwitching) {
    state = isSwitching;
  }
}

@riverpod
class AudioOutput extends _$AudioOutput {
  Future<void>? _routeOperationQueue;
  bool _coldStartApplied = false;

  @override
  String build() {
    final phoneMode = ref.watch(glasslessModeNotifierProvider);
    final route = AudioRouteDeviceMode.normalizeRoute(
      route: UserPrefs().audioOutputRoute,
      phoneMode: phoneMode,
    );

    ref.listen<bool>(glasslessModeNotifierProvider, (previous, next) {
      if (previous == null || previous == next) {
        return;
      }
      unawaited(_onDeviceModeChanged(phoneMode: next));
    });

    if (!_coldStartApplied) {
      _coldStartApplied = true;
      unawaited(_enqueueRouteOperation(() => _applySettings(route)));
    }

    return route;
  }

  Future<void> _onDeviceModeChanged({required bool phoneMode}) async {
    final persisted = UserPrefs().audioOutputRoute;
    final target = AudioRouteDeviceMode.normalizeRoute(
      route: persisted,
      phoneMode: phoneMode,
    );
    if (state != target) {
      state = target;
    }
    await _enqueueRouteOperation(() => _applySettings(target));
  }

  Future<void> setRoute(String route) async {
    await _enqueueRouteOperation(() => _setRoute(route));
  }

  /// Dev Tools only — skip Phone-mode Halo speaker ban (barge scenario lab).
  Future<void> setRouteDevOverride(String route) async {
    await _enqueueRouteOperation(
      () => _setRoute(route, forceDevOverride: true),
    );
  }

  Future<void> _setRoute(String route, {bool forceDevOverride = false}) async {
    final phoneMode = ref.read(glasslessModeNotifierProvider);
    if (!forceDevOverride) {
      route = AudioRouteDeviceMode.normalizeRoute(
        route: route,
        phoneMode: phoneMode,
      );

      if (!AudioRouteDeviceMode.isRouteAllowed(
        route: route,
        phoneMode: phoneMode,
      )) {
        _log.warning(
          'Rejected audio route "$route" for ${phoneMode ? 'Phone' : 'Halo'} mode',
        );
        return;
      }
    } else {
      _log.info(
        'Dev override audio route "$route" '
        '(${phoneMode ? 'Phone' : 'Halo'} mode)',
      );
    }

    if (state == route && UserPrefs().audioOutputRoute == route) {
      await _applySettings(route);
      return;
    }

    final isSwitching = ref.read(audioSwitchingStatusProvider);
    if (isSwitching) {
      _log.info('Already switching audio output, ignoring new switch request.');
      return;
    }

    final isSpeaking = ref.read(agentSpeakingProvider);
    if (isSpeaking) {
      _log.info('Agent is speaking, cannot switch audio output now.');
      return;
    }

    ref.read(audioSwitchingStatusProvider.notifier).setSwitching(true);
    _log.info('Setting audio output route to $route');

    try {
      await UserPrefs().saveAudioOutputRoute(route);

      if (route == AudioConstants.none) {
        await UserPrefs().saveTextToSpeech(false);
        ref
            .read(appStateManagerProvider.notifier)
            .updateUserPreferences(textToSpeech: false);
      }

      await _applySettings(route);
      state = route;

      await ref
          .read(appStateManagerProvider.notifier)
          .syncAudioOutputRouteToProfile(
            AudioRouteDeviceMode.profileApiRoute(route),
          );
    } catch (e, st) {
      _log.warning('Audio output switch failed: $e\n$st');
    } finally {
      ref.read(audioSwitchingStatusProvider.notifier).setSwitching(false);
    }
  }

  Future<void> _enqueueRouteOperation(Future<void> Function() operation) {
    final previous = _routeOperationQueue;
    final next = (() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      await operation();
    })();
    _routeOperationQueue = next;
    return next.whenComplete(() {
      if (identical(_routeOperationQueue, next)) {
        _routeOperationQueue = null;
      }
    });
  }

  /// Halo glasses speaker uses BLE LC3 from a WebRTC PCM tap — not iOS/Android
  /// output routing. Touching [AudioManagementService.setAudioDevice] during a
  /// Halo route switch races LiveKit decode and silences the tap.
  bool _usesHaloBleDownlink(String route) {
    final phoneMode = ref.read(glasslessModeNotifierProvider);
    return !phoneMode && AudioRouteDeviceMode.isHaloGlassesRoute(route);
  }

  /// Mute ([AudioConstants.none]) silences only Noa's own audio: cues, stings
  /// and local TTS skip on it, and LiveKit keeps the agent's playout off. The
  /// phone's system volume and other apps are left alone.
  Future<void> _applySettings(String route) async {
    try {
      if (_usesHaloBleDownlink(route)) {
        _log.info('Halo BLE route — skipping native audio device routing');
        await LiveKitNativeAudioSession.ensureVoiceSessionActive();
        return;
      }

      switch (route) {
        case AudioConstants.none:
          await AudioManagementService.instance.setAudioDevice(
            AudioConstants.none,
          );
          break;
        case AudioConstants.bluetooth:
        case AudioConstants.headphones:
          if (Platform.isIOS) {
            final isHeadsetConnected = await AudioManagementService.instance
                .isBluetoothA2dpConnected();

            if (isHeadsetConnected) {
              _log.info('Headset detected, using bluetooth route');
              await AudioManagementService.instance.setAudioDevice(
                AudioConstants.bluetooth,
              );
            } else {
              _log.info('No headset detected, using default iOS route');
              await AudioManagementService.instance.setAudioDevice(
                AudioConstants.auto,
              );
            }
          } else {
            _log.info('Setting audio output to bluetooth');
            await AudioManagementService.instance.setAudioDevice(
              AudioConstants.bluetooth,
            );
          }
          break;
        case AudioConstants.speaker:
          _log.info('Setting audio output to speaker');
          // Enter communication mode first, then force loudspeaker — Android
          // ADM often resets to earpiece when MODE_IN_COMMUNICATION starts.
          await LiveKitNativeAudioSession.ensureVoiceSessionActive();
          await AudioManagementService.instance.setAudioDevice(
            AudioConstants.speaker,
          );
          return;
        case AudioConstants.auto:
        default:
          _log.info('Setting audio output to auto');
          await AudioManagementService.instance.autoOptimizeBluetoothAudio();
      }

      await LiveKitNativeAudioSession.ensureVoiceSessionActive();
    } catch (e) {
      _log.warning('Error applying audio settings: $e');
    }
  }
}
