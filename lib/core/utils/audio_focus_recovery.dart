import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';

final _log = Logger('AudioFocusRecovery');

/// Recovers phone-speaker playback after Android notification / call focus loss.
///
/// Samsung (and others) often pause LiveKit / TTS / Encounter audio for a
/// notification chime and never resume. This listens to [AudioSession]
/// interruptions, re-asserts the voice session, resumes native TTS, and
/// notifies registered players (just_audio) + optional LiveKit hook.
abstract final class AudioFocusRecovery {
  static const _ttsChannel = MethodChannel('tts_audio_bridge');

  static StreamSubscription<AudioInterruptionEvent>? _sub;
  static bool _interrupted = false;
  static Timer? _resumeProbe;
  static Future<void>? _recoverInFlight;

  /// Nested suppress for phone-mic enrollment (and similar). While > 0, skip
  /// session re-assert / LiveKit recover so [AudioRecorder] is not yanked.
  static int _suppressRecoverCount = 0;

  static final List<VoidCallback> _resumeHandlers = <VoidCallback>[];

  /// Optional async recovery (LiveKit room / WebRTC playout).
  /// [reason] is `interruption_end`, `probe_after_loss`, `app_resumed`, etc.
  static Future<void> Function(String reason)? liveKitRecoverHook;

  /// Optional pause when another app takes audio focus (YouTube/Spotify/etc.).
  /// Cellular calls on Android use [PhoneCallAudioGate]; iOS uses interruption.
  static Future<void> Function()? onMediaFocusLost;

  /// True while [pushSuppressRecover] is active.
  static bool get isRecoverSuppressed => _suppressRecoverCount > 0;

  /// Pause focus recovery (ref-counted). Pair with [popSuppressRecover].
  static void pushSuppressRecover({String reason = 'manual'}) {
    _suppressRecoverCount++;
    _resumeProbe?.cancel();
    _resumeProbe = null;
    _interrupted = false;
    _log.info(
      '[AudioFocus] recover suppressed ($reason) depth=$_suppressRecoverCount',
    );
  }

  /// Resume focus recovery after a matching [pushSuppressRecover].
  static void popSuppressRecover({String reason = 'manual'}) {
    if (_suppressRecoverCount <= 0) {
      return;
    }
    _suppressRecoverCount--;
    _log.info(
      '[AudioFocus] recover unsuppressed ($reason) depth=$_suppressRecoverCount',
    );
  }

  /// Call once after [AudioSession.configure].
  static void install() {
    if (_sub != null) {
      return;
    }
    unawaited(_startListening());
  }

  /// Register a lightweight resume hook (e.g. just_audio [AudioPlayer.play]).
  static void addResumeHandler(VoidCallback handler) {
    if (!_resumeHandlers.contains(handler)) {
      _resumeHandlers.add(handler);
    }
  }

  static void removeResumeHandler(VoidCallback handler) {
    _resumeHandlers.remove(handler);
  }

  static Future<void> _startListening() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }
    try {
      final session = await AudioSession.instance;
      _sub = session.interruptionEventStream.listen(
        _onInterruption,
        onError: (Object e) {
          _log.fine('[AudioFocus] interruption stream error: $e');
        },
      );
      _log.info('[AudioFocus] Interruption recovery installed');
    } catch (e) {
      _log.warning('[AudioFocus] Failed to install interruption listener: $e');
    }
  }

  static void _onInterruption(AudioInterruptionEvent event) {
    if (isRecoverSuppressed) {
      _log.fine(
        '[AudioFocus] interruption ignored while suppressed '
        '(begin=${event.begin} ${event.type.name})',
      );
      return;
    }
    if (event.begin) {
      if (event.type == AudioInterruptionType.duck) {
        // Ducking: keep playing quieter — no hard pause/resume cycle.
        _log.fine('[AudioFocus] duck begin');
        return;
      }
      if (LiveKitNativeAudioSession.isOwnFocusChange) {
        _log.fine('[AudioFocus] interruption ignored — own focus change');
        return;
      }
      // Yield to other media — pause Noa and do NOT reclaim focus.
      // Resume only when the interruption ends or the user returns to Noa.
      _interrupted = true;
      _log.info(
        '[AudioFocus] interruption begin (${event.type.name}) — yielding',
      );
      unawaited(_pauseNativeTts());
      final pauseHook = onMediaFocusLost;
      if (pauseHook != null) {
        unawaited(
          pauseHook().catchError((Object e) {
            _log.fine('[AudioFocus] onMediaFocusLost: $e');
          }),
        );
      }
      // Do not schedule probe_after_loss — that fights YouTube/Spotify.
      _resumeProbe?.cancel();
      _resumeProbe = null;
      return;
    }

    // Interruption ended (focus regained / unduck).
    if (event.type == AudioInterruptionType.duck) {
      _log.fine('[AudioFocus] duck end');
      return;
    }
    _resumeProbe?.cancel();
    _resumeProbe = null;
    if (!_interrupted) {
      return;
    }
    // Only auto-resume if Noa is foreground — otherwise wait for app_resumed.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.resumed) {
      unawaited(recover(reason: 'interruption_end'));
    } else {
      _log.info(
        '[AudioFocus] interruption end while backgrounded — defer recover',
      );
    }
  }

  /// Re-activate session and resume phone playback paths.
  static Future<void> recover({String reason = 'manual'}) {
    if (isRecoverSuppressed) {
      _log.fine('[AudioFocus] recover skipped — suppressed ($reason)');
      return Future<void>.value();
    }
    final existing = _recoverInFlight;
    if (existing != null) {
      return existing;
    }
    final future = _recoverImpl(reason);
    _recoverInFlight = future;
    return future.whenComplete(() {
      if (identical(_recoverInFlight, future)) {
        _recoverInFlight = null;
      }
    });
  }

  static Future<void> _recoverImpl(String reason) async {
    if (isRecoverSuppressed) {
      _log.fine('[AudioFocus] recover aborted — suppressed ($reason)');
      return;
    }
    _interrupted = false;
    _resumeProbe?.cancel();
    _resumeProbe = null;

    // Halo BLE LC3 TTS backgrounded: do not reclaim phone focus.
    // Speaker / AirPods with Halo still linked keep exclusive recover.
    if (LiveKitNativeAudioSession.isHaloBleAudioOutput) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        _log.info(
          '[AudioFocus] recover skipped — Halo BLE output backgrounded '
          '($reason, lifecycle=${lifecycle.name})',
        );
        return;
      }
    }

    _log.info('[AudioFocus] recover ($reason)');

    await LiveKitNativeAudioSession.ensureVoiceSessionActive();

    // Give Samsung AudioFlinger a beat after focus returns before play().
    await Future<void>.delayed(const Duration(milliseconds: 80));

    await _resumeNativeTts();

    for (final handler in List<VoidCallback>.from(_resumeHandlers)) {
      try {
        handler();
      } catch (e) {
        _log.fine('[AudioFocus] resume handler error: $e');
      }
    }

    // Skip LiveKit hard/soft kick on plain app resume — lifecycle already
    // re-asserts the session. Kick only after real focus loss/probe.
    final liveKitHook = liveKitRecoverHook;
    if (liveKitHook != null && reason != 'app_resumed') {
      try {
        await liveKitHook(reason);
      } catch (e) {
        _log.fine('[AudioFocus] LiveKit recover skipped: $e');
      }
    }
  }

  static Future<void> _pauseNativeTts() async {
    if (!Platform.isAndroid) {
      // iOS AppDelegate already pauses AVAudioPlayer on interruption.
      return;
    }
    try {
      await _ttsChannel.invokeMethod<void>('pausePlayback');
    } catch (e) {
      _log.fine('[AudioFocus] TTS pause: $e');
    }
  }

  static Future<void> _resumeNativeTts() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _ttsChannel.invokeMethod<void>('resumePlayback');
    } catch (e) {
      _log.fine('[AudioFocus] TTS resume: $e');
    }
  }
}
