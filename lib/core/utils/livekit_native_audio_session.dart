import 'dart:async';
// AudioDeviceType from audio_session is marked @experimental.
// ignore_for_file: experimental_member_use
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:logging/logging.dart';

final _log = Logger('LiveKitNativeAudioSession');

/// LiveKit / WebRTC audio session policy.
///
/// LiveKit's [AudioManager] runs in manual mode: its automatic policy uses
/// `voiceChat`/`videoChat` on iOS and takes communication focus on Android at
/// connect, which this class does not want.
///
/// iOS: keep playAndRecord so Halo mic + WebRTC decode stay alive.
/// Android: communication mode only while voice is held; Halo companion uses
/// media/normal so LE Audio does not steal the mic. Release when idle so
/// AirPods/podcasts can reclaim.
abstract final class LiveKitNativeAudioSession {
  static int _voiceHoldCount = 0;

  /// Halo device linked — Android LE Audio host-claim avoidance only.
  /// Not the same as TTS playing over Halo LC3 (see [_haloBleAudioOutput]).
  static bool _haloCompanionSession = false;

  /// Agent / TTS audio is routed to Halo BLE LC3 (`AudioConstants.bluetooth`).
  /// Phone speaker / AirPods / headphones keep exclusive focus recover.
  static bool _haloBleAudioOutput = false;

  static const _ttsBridge = MethodChannel('tts_audio_bridge');

  static void setHaloCompanionSession(bool active) {
    if (_haloCompanionSession == active) {
      return;
    }
    _haloCompanionSession = active;
    _log.info('[LiveKitAudio] Halo companion session=$active');
    if (Platform.isAndroid) {
      unawaited(
        _ttsBridge
            .invokeMethod<void>('setAvoidLeAudioHostClaim', active)
            .catchError((Object e) {
              _log.fine('[LiveKitAudio] setAvoidLeAudioHostClaim failed: $e');
            }),
      );
    }
    if (!active) {
      setHaloBleAudioOutput(false);
    }
  }

  /// Call when the user audio-output route changes (or session binds).
  static void setHaloBleAudioOutput(bool active) {
    if (_haloBleAudioOutput == active) {
      return;
    }
    _haloBleAudioOutput = active;
    _log.info('[LiveKitAudio] Halo BLE audio output=$active');
    if (Platform.isIOS || Platform.isAndroid) {
      unawaited(
        _ttsBridge
            .invokeMethod<void>('setHaloBleAudioOutput', active)
            .catchError((Object e) {
              _log.fine('[LiveKitAudio] setHaloBleAudioOutput failed: $e');
            }),
      );
    }
  }

  static bool get isHaloCompanionSession => _haloCompanionSession;

  /// True only when TTS/agent audio goes over Halo BLE LC3 — not speaker/AirPods.
  static bool get isHaloBleAudioOutput => _haloBleAudioOutput;

  /// Call once during app startup, before any LiveKit room connect.
  static void install() {
    if (!Platform.isIOS && !Platform.isAndroid) {
      return;
    }
    unawaited(
      AudioManager.instance
          .setAudioSessionManagementMode(AudioSessionManagementMode.manual)
          .catchError((Object e) {
            _log.warning('[LiveKitAudio] manual session mode failed: $e');
          }),
    );
    if (Platform.isIOS) {
      _log.info(
        '[LiveKitAudio] iOS manual mode — playAndRecord only, no Playback',
      );
    } else {
      _installAndroidDeferred();
    }
  }

  /// Lifecycle policy:
  /// - While voice is held (LiveKit / phone capture): keep session active.
  /// - While idle: release so other apps (podcasts) reclaim AirPods.
  /// - Android + Halo (any voice mode): never re-assert phone audio focus in
  ///   background — BLE audio does not need it, and re-asserting exclusive
  ///   GAIN pauses YouTube / other media when the user switches apps.
  static void handleAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isIOS && !Platform.isAndroid) {
      return;
    }

    switch (state) {
      case AppLifecycleState.resumed:
        if (_voiceHoldCount > 0) {
          unawaited(ensureVoiceSessionActive());
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (_voiceHoldCount <= 0) {
          unawaited(releaseIdleVoiceSession());
        } else if (_haloBleAudioOutput) {
          // Halo LC3 TTS — do not re-assert exclusive phone focus (fights
          // YouTube/Spotify/Maps). Speaker / AirPods keep the else branch.
          if (Platform.isAndroid) {
            unawaited(_releaseAndroidPhoneFocusForHaloBackground());
          } else {
            unawaited(ensureVoiceSessionActive());
          }
        } else {
          // Phone / glassless LiveKit — keep session alive in background.
          unawaited(ensureVoiceSessionActive());
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Drops Android phone audio focus without clearing the voice hold count
  /// (LiveKit/Halo session remains "held"; only the phone mixer is freed).
  static Future<void> _releaseAndroidPhoneFocusForHaloBackground() async {
    try {
      await _applyAndroidIdleMode();
      final session = await AudioSession.instance;
      await session.setActive(false);
      _log.info(
        '[LiveKitAudio] Android Halo background — phone focus released '
        '(holds=$_voiceHoldCount)',
      );
    } catch (e) {
      _log.fine('[LiveKitAudio] Halo background focus release failed: $e');
    }
  }

  /// Increments the voice hold and activates communication session.
  static Future<void> acquireVoiceSession({String reason = 'acquire'}) async {
    _voiceHoldCount++;
    _log.fine('[LiveKitAudio] acquire ($reason) holds=$_voiceHoldCount');
    await ensureVoiceSessionActive();
  }

  /// Decrements the voice hold; releases when count hits zero.
  static Future<void> releaseVoiceSession({String reason = 'release'}) async {
    if (_voiceHoldCount > 0) {
      _voiceHoldCount--;
    }
    _log.fine('[LiveKitAudio] release ($reason) holds=$_voiceHoldCount');
    if (_voiceHoldCount <= 0) {
      await releaseIdleVoiceSession();
    }
  }

  /// Re-asserts the shared voice audio session after interruptions or when
  /// returning from background during an active voice path.
  static Future<void> ensureVoiceSessionActive() async {
    if (!Platform.isIOS && !Platform.isAndroid) {
      return;
    }

    // Halo BLE LC3 TTS only: phone mixer unused. Mix-friendly, no exclusive
    // setActive. Halo linked + speaker/AirPods still take exclusive voice.
    if (_haloBleAudioOutput) {
      if (Platform.isAndroid) {
        await _applyAndroidIdleMode();
      }
      try {
        final session = await AudioSession.instance;
        final preferSpeaker = await _shouldPreferBuiltInSpeaker();
        await session.configure(
          noaHaloCompanionAudioSessionConfiguration(
            preferSpeaker: preferSpeaker,
          ),
        );
        // Do not setActive(true) — that would request focus and pause media.
        // iOS silent keep-alive activates its own mixWithOthers session.
      } catch (e) {
        _log.fine('[LiveKitAudio] Halo companion configure failed: $e');
      }
      if (Platform.isIOS) {
        await _applyIosLiveKitAudioSession();
      }
      return;
    }

    try {
      final session = await AudioSession.instance;
      final preferSpeaker = await _shouldPreferBuiltInSpeaker();
      await session.configure(
        noaVoiceAudioSessionConfiguration(preferSpeaker: preferSpeaker),
      );
      await session.setActive(true);
    } catch (e) {
      _log.fine('[LiveKitAudio] setActive failed (non-fatal): $e');
    }

    if (Platform.isIOS) {
      await _applyIosLiveKitAudioSession();
    } else if (Platform.isAndroid) {
      await _applyAndroidCommunicationMode();
    }
  }

  /// Deactivates voice session when idle so BT headphones / other apps reclaim.
  ///
  /// Halo BLE mic/LC3 TX does **not** use AVAudioSession / Android
  /// communication mode — safe to release while Halo is connected but idle.
  static Future<void> releaseIdleVoiceSession() async {
    if (_voiceHoldCount > 0) {
      return;
    }
    if (!Platform.isIOS && !Platform.isAndroid) {
      return;
    }

    try {
      if (Platform.isAndroid) {
        await _applyAndroidIdleMode();
      }
      final session = await AudioSession.instance;
      await session.setActive(false);
      _log.info('[LiveKitAudio] idle voice session released');
    } catch (e) {
      _log.fine('[LiveKitAudio] idle release failed (non-fatal): $e');
    }
  }

  static void _installAndroidDeferred() {
    // Do not seize MODE_IN_COMMUNICATION / exclusive focus at cold start.
    _log.info(
      '[LiveKitAudio] Android install deferred — communication on voice acquire',
    );
  }

  static int _ownFocusChanges = 0;
  static DateTime? _ownFocusChangeUntil;

  /// The loss is reported just after the switch returns.
  static const _ownFocusChangeTail = Duration(milliseconds: 500);

  /// LiveKit's Android audio switch is taking focus from our own
  /// audio_session request, which reports that as a loss to another app.
  static bool get isOwnFocusChange {
    final until = _ownFocusChangeUntil;
    return _ownFocusChanges > 0 ||
        (until != null && DateTime.now().isBefore(until));
  }

  @visibleForTesting
  static Future<void> runOwnFocusChange(Future<void> Function() change) async {
    _ownFocusChanges++;
    try {
      await change();
    } finally {
      _ownFocusChanges--;
      _ownFocusChangeUntil = DateTime.now().add(_ownFocusChangeTail);
    }
  }

  static Future<void> _applyAndroidCommunicationMode() async {
    try {
      // Configures and activates LiveKit's Android audio switch:
      // MODE_IN_COMMUNICATION, voice-call stream, exclusive focus.
      await runOwnFocusChange(
        () => AudioManager.instance.setAudioSessionOptions(
          const AudioSessionOptions.communication(),
        ),
      );
    } catch (e) {
      _log.warning('[LiveKitAudio] Android communication mode failed: $e');
    }
  }

  static Future<void> _applyAndroidIdleMode() async {
    try {
      // Stops LiveKit's Android audio switch: releases focus and restores the
      // previous (normal) mode, which keeps A2DP-friendly routing when idle.
      await AudioManager.instance.deactivateAudioSession();
    } catch (e) {
      _log.fine('[LiveKitAudio] Android idle mode failed (non-fatal): $e');
    }
  }

  static Future<bool> _shouldPreferBuiltInSpeaker() async {
    // LiveKit's speaker preference is the intentional speaker prefer.
    if (AudioManager.instance.isSpeakerOutputPreferred) {
      return true;
    }
    // When headphones are already routed, omit defaultToSpeaker.
    if (await _hasExternalHeadphones()) {
      return false;
    }
    // Default: prefer built-in speaker for phone/glassless without headphones.
    return true;
  }

  static Future<bool> _hasExternalHeadphones() async {
    try {
      final session = await AudioSession.instance;
      final devices = await session.getDevices(includeInputs: false);
      for (final d in devices) {
        // Halo/Frame are BLE companions, not a phone audio sink.
        if (_isHaloOrFrameDevice(d.name)) {
          continue;
        }
        switch (d.type) {
          case AudioDeviceType.bluetoothA2dp:
          case AudioDeviceType.bluetoothSco:
          case AudioDeviceType.bluetoothLe:
          case AudioDeviceType.wiredHeadset:
          case AudioDeviceType.wiredHeadphones:
          case AudioDeviceType.usbAudio:
            return true;
          default:
            break;
        }
      }
    } catch (_) {
      // Fall through — assume no headphones.
    }
    return false;
  }

  static bool _isHaloOrFrameDevice(String? name) {
    final n = name?.toLowerCase() ?? '';
    if (n.isEmpty) {
      return false;
    }
    return n.contains('halo') || n.contains('frame') || n.contains('brilliant');
  }

  /// Pushes Noa's iOS session through LiveKit so WebRTC's shared
  /// `RTCAudioSessionConfiguration` matches it (playAndRecord + default mode,
  /// never voiceChat). LiveKit applies it immediately in manual mode.
  static Future<void> _applyIosLiveKitAudioSession() async {
    final preferSpeaker = await _shouldPreferBuiltInSpeaker();
    final options = <AppleAudioCategoryOption>{
      AppleAudioCategoryOption.allowBluetooth,
      AppleAudioCategoryOption.allowBluetoothA2DP,
      AppleAudioCategoryOption.allowAirPlay,
      AppleAudioCategoryOption.mixWithOthers,
      if (preferSpeaker) AppleAudioCategoryOption.defaultToSpeaker,
    };
    try {
      // Never force LiveKit's speaker output: that wins over connected
      // headphones and moves the mic to the phone too. `defaultToSpeaker`
      // already picks the loudspeaker over the earpiece without them.
      await AudioManager.instance.setAudioSessionOptions(
        AudioSessionOptions.communication(
          apple: AppleAudioSessionConfiguration(
            category: AppleAudioCategory.playAndRecord,
            categoryOptions: options,
            mode: AppleAudioMode.default_,
          ),
        ),
      );
    } catch (e) {
      _log.fine('[LiveKitAudio] iOS LiveKit session apply failed: $e');
    }
  }
}

/// Shared [AudioSessionConfiguration] for voice (LiveKit + Halo BLE + phone).
///
/// [preferSpeaker] gates `defaultToSpeaker` — omit when BT headphones are
/// connected so AirPods keep the route.
AudioSessionConfiguration noaVoiceAudioSessionConfiguration({
  bool preferSpeaker = true,
}) {
  return _noaVoiceConfiguration(
    avAudioSessionMode: AVAudioSessionMode.defaultMode,
    preferSpeaker: preferSpeaker,
    androidUsage: AndroidAudioUsage.voiceCommunication,
    androidContentType: AndroidAudioContentType.speech,
  );
}

/// Android Halo companion: media usage (avoid LE Audio host).
///
/// Uses may-duck focus (never exclusive GAIN) so backgrounding Noa does not
/// pause YouTube / Spotify when any Halo session is still linked.
AudioSessionConfiguration noaHaloCompanionAudioSessionConfiguration({
  bool preferSpeaker = true,
}) {
  return _noaVoiceConfiguration(
    avAudioSessionMode: AVAudioSessionMode.defaultMode,
    preferSpeaker: preferSpeaker,
    androidUsage: AndroidAudioUsage.media,
    androidContentType: AndroidAudioContentType.music,
    androidFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
  );
}

/// Phone-capture variant (phone mic + phone speaker route only) —
/// `voiceChat` engages Apple's voice-processing I/O (platform AEC).
AudioSessionConfiguration noaPhoneCaptureAudioSessionConfiguration({
  bool preferSpeaker = true,
}) {
  return _noaVoiceConfiguration(
    avAudioSessionMode: AVAudioSessionMode.voiceChat,
    preferSpeaker: preferSpeaker,
    androidUsage: AndroidAudioUsage.voiceCommunication,
    androidContentType: AndroidAudioContentType.speech,
  );
}

AudioSessionConfiguration _noaVoiceConfiguration({
  required AVAudioSessionMode avAudioSessionMode,
  required bool preferSpeaker,
  required AndroidAudioUsage androidUsage,
  required AndroidAudioContentType androidContentType,
  AndroidAudioFocusGainType androidFocusGainType =
      AndroidAudioFocusGainType.gain,
}) {
  var options =
      AVAudioSessionCategoryOptions.allowBluetooth |
      AVAudioSessionCategoryOptions.allowBluetoothA2dp |
      AVAudioSessionCategoryOptions.allowAirPlay |
      AVAudioSessionCategoryOptions.mixWithOthers;
  if (preferSpeaker) {
    options = options | AVAudioSessionCategoryOptions.defaultToSpeaker;
  }

  return AudioSessionConfiguration(
    avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
    avAudioSessionCategoryOptions: options,
    avAudioSessionMode: avAudioSessionMode,
    avAudioSessionRouteSharingPolicy:
        AVAudioSessionRouteSharingPolicy.defaultPolicy,
    avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
    androidAudioAttributes: AndroidAudioAttributes(
      contentType: androidContentType,
      flags: AndroidAudioFlags.none,
      usage: androidUsage,
    ),
    // Phone voice: exclusive GAIN. Halo companion: may-duck (see caller).
    androidAudioFocusGainType: androidFocusGainType,
    androidWillPauseWhenDucked: false,
  );
}
