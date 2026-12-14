import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/audio_resampler.dart';
import 'package:noa/core/utils/livekit_native_audio_session.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/audio/output/audio_output_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/audio_management_service.dart';
import 'package:noa/core/utils/halo_ble_keep_alive.dart';
import 'package:noa/core/utils/phone_call_audio_gate.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_tts_capture.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/tts_stream_flush.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'tts_audio_service.g.dart';

/// Follows the language setting: on iOS each language has its own voice
/// model ([TtsEngine]).
String get _ttsModelName => VasPlatformModelSettings.ttsModelName;

// ── Timing constants — tune here, not scattered throughout code ──────────────
const _kActiveStreamResetDelay = Duration(milliseconds: 450);
const _kIdleSettleDelay = Duration(milliseconds: 80);
const _kVadSuspendDelay = Duration(milliseconds: 50);
const _kPostPlaybackDrainPad = Duration(milliseconds: 500);

final _log = Logger('TtsAudioService');

/// Tail for the per-sentence speed line: app fg/bg, iOS thermal state and
/// how generation compared with real time. rtf > 1 means TTS produced the
/// audio slower than it plays, which is the gap/garble users hear when the
/// phone is hot or the app is in the background. Logged every sentence so a
/// slow run can be tied to a cause instead of guessed.
String _ttsSpeedContext({
  required int genTok,
  required double tokSec,
  required int samples,
}) {
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  final app = lifecycle == null || lifecycle == AppLifecycleState.resumed
      ? 'fg'
      : 'bg';
  final thermal = AudioManagementService.instance.thermalState;
  final audioSec = samples / AecConstants.renderSampleRate;
  final rtf = genTok > 0 && tokSec > 0 && audioSec > 0
      ? (genTok / tokSec) / audioSec
      : null;
  final rtfText = rtf == null ? '' : ' rtf=${rtf.toStringAsFixed(2)}';
  final behind = rtf != null && rtf > 1.0 ? ' BEHIND_REALTIME' : '';
  return ' app=$app thermal=$thermal$rtfText$behind';
}

/// Native audio bridge — AVAudioEngine + AVAudioPlayerNode with
/// hardware-level buffer queueing. Identical to the SDK's native_bridge.
const _ttsBridge = MethodChannel('tts_audio_bridge');

// ─────────────────────────────────────────────────────────────────────────────
// TtsSpeechHandle
// ─────────────────────────────────────────────────────────────────────────────

/// A single-use TTS request handle returned by [TtsAudioService.speak].
/// Allows the caller to [cancel] playback mid-stream.
class TtsSpeechHandle {
  TtsSpeechHandle._();

  /// Already-completed handle when on-device TTS never spoke (unsupported / not ready).
  ///
  /// Not marked [isCancelled] — callers treat cancel as "abort readout", while
  /// no-op means "nothing to wait for" and should still fire `onTtsComplete`.
  factory TtsSpeechHandle.noOp() => TtsSpeechHandle._().._completer.complete();

  // A single stream ID — SDK handles chunking internally now.
  final List<String> _streamIds = [];
  bool _cancelled = false;
  final Completer<void> _completer = Completer<void>();

  /// Local TTS samples played for this utterance (set before [done] completes).
  int totalSamples = 0;

  bool get isCancelled => _cancelled;

  Future<void> get done => _completer.future;

  void _complete() {
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }

  /// Cancel this TTS utterance. Safe to call multiple times.
  Future<void> cancel() async {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    _complete();
    // Fire all SDK cancellations concurrently rather than serially.
    // Android: naming the model also aborts the engine for a stream whose
    // native job had not registered yet (interrupt racing the first chunk).
    await Future.wait(
      _streamIds.map(
        (id) => QlipSdk.cancelInferStream(
          streamId: id,
          modelName: Platform.isAndroid ? _ttsModelName : null,
        ).catchError((_) {}),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TtsAudioService
// ─────────────────────────────────────────────────────────────────────────────

@Riverpod(keepAlive: true)
class TtsAudioService extends _$TtsAudioService {
  bool _isSpeaking = false;
  TtsSpeechHandle? _activeHandle;

  /// Monotonically-increasing generation counter.
  /// Allows stale whenComplete() closures to bail early.
  int _generation = 0;

  /// True when stopSpeaking() actually cancelled an active stream,
  /// signalling speak() that a full KV-cache reset delay is needed.
  bool _didStopActiveStream = false;

  /// Sequential mutex — chains speak() calls so they never overlap.
  Future<void> _speakLock = Future<void>.value();

  /// Set by [prepareForAgentResponse] while the agent is thinking — skips
  /// redundant bridge stop / settle delay / component swap in [speak].
  bool _agentResponsePrepared = false;

  Future<void>? _prepareInFlight;

  /// Halo speaker arm started during thinking or speak; awaited only at enqueue.
  Future<void>? _haloArmInFlight;

  /// Set after a successful Halo arm so later PCM chunks do not re-kick warmup.
  bool _haloArmSucceeded = false;

  /// After barge/stopSpeaking: next arm must re-send startPlayback (firmware
  /// can stay "armed" while TX is underrunning comfort silence — no audible TTS).
  bool _haloForcePlaybackRearm = false;

  /// Bumped on cancel/stop so a stale thinking arm cannot mark Halo ready.
  int _haloArmGeneration = 0;

  /// The next Halo PCM of this reply gets [_kHaloLeadInSilence] in front.
  ///
  /// Field 2026-09-17: re-arm (startPlayback → `frame.speaker.start`) runs
  /// 1–4 s before the first chunk, long past the pacer's 800 ms comfort grace,
  /// so firmware starts the speaker and then gets nothing until a burst — the
  /// first word was occasionally clipped. Cold start pads the same way.
  bool _haloLeadInPending = false;
  static const Duration _kHaloLeadInSilence = Duration(milliseconds: 200);

  /// Phone AVAudioEngine / AudioTrack arm; awaited only before first appendChunk.
  Future<void>? _phoneEngineInFlight;

  /// Set after a successful phone startStream so later chunks do not rebuild the track.
  bool _phoneEngineReady = false;

  /// Bumped on stopStream so a stale thinking arm cannot mark the engine ready.
  int _phoneEngineGeneration = 0;

  /// True while phone TTS holds [LiveKitNativeAudioSession] acquire.
  bool _phoneTtsVoiceHeld = false;

  @override
  bool build() => false; // state = isSpeaking

  // ── Public API ──────────────────────────────────────────────────────────────

  /// True while TTS prep/playback is in flight for the current agent reply.
  /// When the current reply's first Halo audio (the lead-in) was queued.
  DateTime? _replyAudioStartedAt;

  /// Ms since this reply's Halo audio started, null before the first reply.
  int? get msSinceReplyAudioStart => _replyAudioStartedAt == null
      ? null
      : DateTime.now().difference(_replyAudioStartedAt!).inMilliseconds;

  /// Last sentences handed to synthesis — the echo reference for a suspect
  /// barge. Halo playout runs seconds behind synthesis, so the sentence the
  /// mic heard can be one or two before the newest.
  final List<String> _recentSpokenSentences = [];
  static const int _kRecentSpokenSentenceCount = 3;

  String get recentSpokenText => _recentSpokenSentences.join(' ');

  void _noteSpokenText(String text) {
    _recentSpokenSentences.add(text);
    while (_recentSpokenSentences.length > _kRecentSpokenSentenceCount) {
      _recentSpokenSentences.removeAt(0);
    }
  }

  bool get isExpectingAgentSpeech =>
      _isSpeaking || _agentResponsePrepared || _prepareInFlight != null;

  /// Drop sticky TTS prep without stopping an active speak stream.
  ///
  /// Thinking→listening with no local TTS left `_agentResponsePrepared=true`,
  /// which blocked Smart Turn / Whisper finish until the user spoke again.
  void clearPreparedAgentResponse({required String reason}) {
    if (!_agentResponsePrepared && _prepareInFlight == null) {
      return;
    }
    _agentResponsePrepared = false;
    _log.info('[TTS] Cleared agent-response prep ($reason)');
    if (!_isSpeaking) {
      unawaited(_invokeBridgeStop());
    }
  }

  /// Pre-load the voice model and audio output while the agent is thinking.
  void prepareForAgentResponse() {
    if (!ref.mounted) {
      return;
    }
    _prepareInFlight ??= _prepareForAgentResponseInternal().whenComplete(() {
      _prepareInFlight = null;
    });
  }

  Future<void> _prepareForAgentResponseInternal() async {
    if (!ref.mounted) {
      return;
    }
    _log.info('[TTS] Preparing for agent response (thinking window)…');
    // New reply: [msSinceReplyAudioStart] must not report the last reply.
    _replyAudioStartedAt = null;
    // Guard: if the speaker is already successfully armed from an earlier
    // prep call this turn, do NOT reset arm state. prepareForAgentResponse()
    // can be called twice per turn: once from SttAudioService at EOT and once
    // from LiveKitRoomManager on `agent_state → thinking`. The first prep
    // completes quickly (voice model already loaded), so _prepareInFlight is null
    // by the time the second call arrives. Without this guard the second call
    // resets _haloArmSucceeded and kicks a redundant startPlayback to Halo,
    // which causes a brief audio gap / re-arm stutter.
    // True when Halo speaker arm succeeded this turn, or a Halo/phone arm is
    // still in-flight. Either way: do NOT reset and re-kick the speaker.
    final haloAlreadyArmed = _haloArmSucceeded || _haloArmInFlight != null;
    final phoneAlreadyArmed = _phoneEngineReady || _phoneEngineInFlight != null;
    final alreadyArmed = _isHaloBlePlaybackRoute()
        ? haloAlreadyArmed
        : phoneAlreadyArmed;
    if (!alreadyArmed) {
      _haloArmSucceeded = false;
      _phoneEngineReady = false;
    }
    // Cloud / hybrid must not start on-device voice output (Halo TX or phone AudioTrack)
    // during agent thinking — WebRTC already owns the speaker.
    if (!alreadyArmed && VasCapability.isOnDeviceSpeechSupported()) {
      if (_shouldPreWarmLocalPlayback()) {
        // Pre-warm native engine AND voice session concurrently during thinking window
        // so playout starts immediately with zero delay once 1st PCM chunk arrives.
        _kickPhonePlayback();
      } else if (_isHaloBlePlaybackRoute()) {
        _kickHaloBlePlayback();
      }
    } else if (alreadyArmed) {
      _log.fine('[TTS] prepare: speaker already armed — skipping re-arm');
    }

    final registry = ref.read(modelRegistryProvider.notifier);
    final prepTasks = <Future<void>>[];

    if (!ref.read(modelRegistryProvider)[ModelId.tts]!.isReady) {
      prepTasks.add(
        registry.ensureReady(ModelId.tts).catchError((Object e) {
          _log.warning('[TTS] prepare: TTS ensureReady failed: $e');
        }),
      );
    }

    if (prepTasks.isNotEmpty) {
      await Future.wait(prepTasks);
    }

    if (!ref.mounted) {
      return;
    }

    _agentResponsePrepared = true;
    _log.info('[TTS] Agent-response prep complete');
  }

  bool _shouldPreWarmLocalPlayback() {
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    return _shouldPlayOnPhoneSpeaker(route, isHalo);
  }

  bool _shouldPlayOnPhoneSpeaker(String route, bool isHalo) {
    return route == AudioConstants.speaker ||
        route == AudioConstants.headphones ||
        (!isHalo && route != AudioConstants.none);
  }

  bool _isHaloBlePlaybackRoute() {
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    return !_shouldPlayOnPhoneSpeaker(route, isHalo) &&
        route != AudioConstants.none &&
        isHalo;
  }

  /// Starts Halo speaker warmup without blocking TTS infer.
  void _kickHaloBlePlayback() {
    if (!ref.mounted || !_isHaloBlePlaybackRoute() || _haloArmSucceeded) {
      return;
    }
    HaloAudioTxBridge.beginTtsPlaybackHold();
    _haloArmInFlight ??= _armHaloBlePlayback().whenComplete(() {
      _haloArmInFlight = null;
    });
  }

  Future<void> _armHaloBlePlayback() async {
    final gen = _haloArmGeneration;
    _log.info('[TTS] Arming Halo speaker…');
    try {
      await ref.read(standbyCoordinatorProvider.notifier).wakeForSpeech();
    } catch (e) {
      _log.fine('[TTS] wakeForSpeech (non-fatal): $e');
    }
    try {
      // Always poke startPlayback for a new utterance. After barge/clear/standby
      // Dart can stay "armed" while firmware TX is underrun-comfort (silent).
      _haloForcePlaybackRearm = false;
      await ref
          .read(deviceControllerProvider.notifier)
          .ensureHaloSpeakerPlayback(forcePlaybackRearm: true);
      if (gen != _haloArmGeneration) {
        return;
      }
      _haloArmSucceeded = true;
      _haloLeadInPending = true;
      _log.info('[TTS] Halo speaker playback armed (startPlayback)');
    } catch (e) {
      if (gen == _haloArmGeneration) {
        HaloAudioTxBridge.endTtsPlaybackHold();
      }
      rethrow;
    }
  }

  /// Blocks only until Halo TX is ready — call before first PCM enqueue.
  Future<void> _awaitHaloBlePlaybackIfNeeded() async {
    if (!_isHaloBlePlaybackRoute()) {
      return;
    }
    // If a prior arm "succeeded" but TX was later cleared/drained into comfort
    // silence, force a fresh startPlayback before the first PCM of this speak.
    if (_haloForcePlaybackRearm || !_haloArmSucceeded) {
      _haloArmSucceeded = false;
      _kickHaloBlePlayback();
    }
    final pending = _haloArmInFlight;
    if (pending != null) {
      await pending;
    }
  }

  /// Starts phone AVAudioEngine / AudioTrack without blocking TTS infer.
  void _kickPhonePlayback() {
    if (!ref.mounted || !_shouldPreWarmLocalPlayback() || _phoneEngineReady) {
      return;
    }
    if (_phoneEngineInFlight != null) {
      return;
    }
    final arm = _armPhonePlayback();
    _phoneEngineInFlight = arm;
    unawaited(
      arm.whenComplete(() {
        if (identical(_phoneEngineInFlight, arm)) {
          _phoneEngineInFlight = null;
        }
      }),
    );
  }

  Future<void> _armPhonePlayback() async {
    final gen = _phoneEngineGeneration;
    _log.info('[TTS] Arming phone speaker…');
    try {
      await _acquireTtsVoiceSession(reason: 'phone_tts');
      final diag = await _ttsBridge.invokeMethod<String>(
        'startStream',
        AecConstants.renderSampleRate,
      );
      if (diag != null) {
        _log.info('[TTS] phone engine (arm): $diag');
      }
      if (gen != _phoneEngineGeneration) {
        return;
      }
      _phoneEngineReady = true;
    } catch (e) {
      _log.fine('[TTS] phone startStream (non-fatal): $e');
    }
  }

  Future<void> _ensurePhoneOutputReady() async {
    await _acquireTtsVoiceSession(reason: 'phone_tts');
    final gen = _phoneEngineGeneration;
    try {
      final diag = await _ttsBridge.invokeMethod<String>(
        'startStream',
        AecConstants.renderSampleRate,
      );
      if (diag != null) {
        _log.info('[TTS] phone engine (first_pcm): $diag');
      }
      if (gen == _phoneEngineGeneration) {
        _phoneEngineReady = true;
      }
    } catch (e) {
      _log.fine('[TTS] phone startStream at first PCM (non-fatal): $e');
    }
  }

  /// Enqueues a new TTS utterance, cancelling any in-flight speech first.
  Future<TtsSpeechHandle> speak(String text) {
    if (PhoneCallAudioGate.isActive) {
      _log.info('[TTS] speak skipped — phone call active');
      return Future<TtsSpeechHandle>.value(TtsSpeechHandle.noOp());
    }
    final previousLock = _speakLock;
    final myGeneration = ++_generation;
    final completer = Completer<TtsSpeechHandle>();

    // Become the new tail of the lock chain.
    _speakLock = completer.future.then((_) {}).catchError((_) {});

    previousLock.whenComplete(() async {
      try {
        completer.complete(await _speakInternal(text, myGeneration));
      } catch (_) {
        completer.complete(TtsSpeechHandle.noOp());
      }
    });

    return completer.future;
  }

  /// Plays a 16 kHz mono WAV (cloud MiniApp TTS). Same Halo / phone route as on-device TTS.
  ///
  /// Does not run on-device TTS and does not publish LiveKit `user_audio`.
  Future<TtsSpeechHandle> playWavBytes(Uint8List wav) {
    if (PhoneCallAudioGate.isActive) {
      _log.info('[TTS] playWavBytes skipped — phone call active');
      return Future<TtsSpeechHandle>.value(TtsSpeechHandle.noOp());
    }
    if (wav.isEmpty) {
      return Future<TtsSpeechHandle>.error(
        StateError('Cloud TTS WAV is empty'),
      );
    }
    final previousLock = _speakLock;
    final myGeneration = ++_generation;
    final completer = Completer<TtsSpeechHandle>();

    _speakLock = completer.future.then((_) {}).catchError((_) {});

    previousLock.whenComplete(() async {
      try {
        completer.complete(await _playWavInternal(wav, myGeneration));
      } catch (e, st) {
        _log.warning('[TTS] playWavBytes failed: $e', e, st);
        completer.completeError(e, st);
      }
    });

    return completer.future;
  }

  /// Stream lk.chat deltas into local TTS — speaks each completed sentence as
  /// soon as it arrives instead of waiting for the full agent reply.
  Future<TtsSpeechHandle> speakStream(Stream<String> textDeltas) {
    if (PhoneCallAudioGate.isActive) {
      _log.info('[TTS] speakStream skipped — phone call active');
      return Future<TtsSpeechHandle>.value(TtsSpeechHandle.noOp());
    }
    // Pin Halo speech layout immediately (before speak-lock / model load) so
    // transcript UI cannot flap textLayout↔speechLayout over BLE.
    //
    // Guard: only hold GATT for the Halo BLE route. On the phone speaker route
    // beginTtsPlaybackHold() makes _audioTxOwnsGatt() return true, which
    // silently defers ALL display HUD updates (showConversingThinking,
    // showNoaSpeaking, etc.) for the entire TTS duration — the glass stays
    // frozen on "Listening" throughout thinking and speaking states.
    if (_isHaloBlePlaybackRoute()) {
      HaloAudioTxBridge.beginTtsPlaybackHold();
    }
    unawaited(_armHaloSpeechPinEarly());

    final previousLock = _speakLock;
    final myGeneration = ++_generation;
    final completer = Completer<TtsSpeechHandle>();

    _speakLock = completer.future.then((_) {}).catchError((_) {});

    previousLock.whenComplete(() async {
      try {
        completer.complete(
          await _speakStreamInternal(textDeltas, myGeneration),
        );
      } catch (_) {
        completer.complete(TtsSpeechHandle.noOp());
      }
    });

    return completer.future;
  }

  Future<void> _armHaloSpeechPinEarly() async {
    if (!ref.mounted) {
      return;
    }
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    if (!_shouldPlayOnPhoneSpeaker(route, isHalo) &&
        route != AudioConstants.none &&
        isHalo) {
      try {
        await ref
            .read(displayControllerProvider.notifier)
            .armSpeechPresentationBeforeTx();
      } catch (_) {}
    }
  }

  /// Blocks until the full TTS pipeline is idle (playback + post-processing).
  Future<void> waitForCompletion({
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (_isSpeaking) {
      if (DateTime.now().isAfter(deadline)) {
        _log.warning(
          '[TTS] waitForCompletion timed out waiting for speaking flag',
        );
        _isSpeaking = false;
        _safeSetState(false);
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    // Drain the speak() mutex chain so a follow-up run cannot overlap cleanup.
    try {
      await _speakLock.timeout(const Duration(seconds: 120));
    } on TimeoutException {
      _log.warning('[TTS] waitForCompletion timed out on speak lock');
    }
  }

  /// Soft barge-in: ramp phone TTS playback gain (0..1) over [rampMs].
  ///
  /// No-op for Halo LC3 — barge uses hard-stop + TX flush, not FW volume duck.
  Future<void> setDuck(double gain, int rampMs) async {
    final g = gain.clamp(0.0, 1.0);
    final ms = rampMs.clamp(1, 2000);
    try {
      await _ttsBridge.invokeMethod<void>('setTtsDuck', {
        'gain': g,
        'rampMs': ms,
      });
    } catch (e) {
      _log.fine('[TTS] setTtsDuck non-fatal: $e');
    }
  }

  Future<void> stopSpeaking() async {
    final wasSpeaking = _isSpeaking;
    // Invalidate any in-flight speak() setup.
    _generation++;
    _agentResponsePrepared = false;
    _haloArmGeneration++;
    _haloArmSucceeded = false;
    _haloArmInFlight = null;
    _haloLeadInPending = false;
    // Match cloud barge: next TTS arm must poke startPlayback so Halo
    // does not stay in underrun-comfort silence after TX flush.
    if (_isHaloBlePlaybackRoute()) {
      _haloForcePlaybackRearm = true;
    }
    // Phone path: force next speak to rebuild AVAudioEngine / AudioTrack.
    // Generation bump happens in _invokeBridgeStop below.
    _phoneEngineReady = false;
    _phoneEngineInFlight = null;
    HaloAudioTxBridge.endTtsPlaybackHold();

    final handle = _activeHandle;
    _activeHandle = null;

    if (wasSpeaking) {
      _isSpeaking = false;
      _didStopActiveStream = true;
      _safeSetState(false);

      // Signal agentSpeakingProvider immediately so the Halo display and input
      // gate react without waiting for _onPlaybackDone's stale whenComplete.
      if (ref.mounted) {
        ref.read(agentSpeakingProvider.notifier).setLocalTtsState(false);
      }
    }

    await Future.wait([
      if (handle != null && !handle.isCancelled) handle.cancel(),
      _invokeBridgeStop(),
    ]);

    _resumeVadAfterTts();

    if (wasSpeaking && ref.mounted) {
      ref.read(agentSpeakingProvider.notifier).reset();
    }
  }

  // ── Core pipeline ────────────────────────────────────────────────────────────

  Future<TtsSpeechHandle> _speakInternal(String text, int myGeneration) async {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return TtsSpeechHandle.noOp();
    }
    _didStopActiveStream = false;
    final prepared = _agentResponsePrepared;
    _agentResponsePrepared = false;

    final hasWarmEngine =
        prepared ||
        _prepareInFlight != null ||
        _phoneEngineInFlight != null ||
        _phoneEngineReady;

    // Always hit the native stopStream so the MLX KV-cache is clean.
    // Run stopSpeaking + bridgeStop concurrently when already speaking.
    if (_isSpeaking) {
      await Future.wait([stopSpeaking(), _invokeBridgeStop()]);
    } else if (!hasWarmEngine) {
      await _invokeBridgeStop();
    }

    // KV-cache reset delay (see detailed comment in original source).
    if (_didStopActiveStream) {
      await Future<void>.delayed(_kActiveStreamResetDelay);
    } else if (!hasWarmEngine) {
      await Future<void>.delayed(_kIdleSettleDelay);
    }

    if (_isSuperseded(myGeneration)) {
      return TtsSpeechHandle.noOp();
    }

    if (!ref.read(modelRegistryProvider)[ModelId.tts]!.isReady) {
      _log.info('[TTS] $_ttsModelName not ready — loading for speak');
      try {
        await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.tts);
      } catch (e, st) {
        _log.warning(
          '[TTS] $_ttsModelName load failed — cannot speak: $e',
          e,
          st,
        );
        return TtsSpeechHandle.noOp();
      }
      if (!ref.read(modelRegistryProvider)[ModelId.tts]!.isReady) {
        // One short retry covers a narrow invalidate/load race after connect.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (_isSuperseded(myGeneration)) {
          return TtsSpeechHandle.noOp();
        }
        try {
          await ref
              .read(modelRegistryProvider.notifier)
              .ensureReady(ModelId.tts);
        } catch (e, st) {
          _log.warning(
            '[TTS] $_ttsModelName retry failed — cannot speak: $e',
            e,
            st,
          );
          return TtsSpeechHandle.noOp();
        }
      }
      if (!ref.read(modelRegistryProvider)[ModelId.tts]!.isReady) {
        _log.warning('[TTS] $_ttsModelName still not ready — cannot speak.');
        return TtsSpeechHandle.noOp();
      }
    }

    ref
        .read(voiceActivityServiceProvider.notifier)
        .suspendInference(isTts: true);
    await Future<void>.delayed(_kVadSuspendDelay);

    if (_isSuperseded(myGeneration)) {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .resumeInference(afterTts: true);
      return TtsSpeechHandle.noOp();
    }

    final handle = TtsSpeechHandle._();
    _activeHandle = handle;
    _isSpeaking = true;
    _safeSetState(true);
    ref.read(agentSpeakingProvider.notifier).setLocalTtsState(true);

    // Phase 2: fire-and-forget playback; cleanup attached via whenComplete.
    _runPlayback(text, handle)
        .catchError((Object e) {
          _log.warning('TTS playback error: $e');
          // The SDK dropped the voice model: restore it for the next reply.
          scheduleUnknownNativeRecover(e, fallbackId: ModelId.tts);
        })
        .whenComplete(() => _onPlaybackDone(myGeneration, handle));

    return handle;
  }

  Future<TtsSpeechHandle> _speakStreamInternal(
    Stream<String> textDeltas,
    int myGeneration,
  ) async {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return TtsSpeechHandle.noOp();
    }
    _didStopActiveStream = false;
    final prepared = _agentResponsePrepared;
    _agentResponsePrepared = false;

    final hasWarmEngine =
        prepared ||
        _prepareInFlight != null ||
        _phoneEngineInFlight != null ||
        _phoneEngineReady;

    if (_isSpeaking) {
      await Future.wait([stopSpeaking(), _invokeBridgeStop()]);
    } else if (!hasWarmEngine) {
      await _invokeBridgeStop();
    }

    if (_didStopActiveStream) {
      await Future<void>.delayed(_kActiveStreamResetDelay);
    } else if (!hasWarmEngine) {
      await Future<void>.delayed(_kIdleSettleDelay);
    }

    if (_isSuperseded(myGeneration)) {
      return TtsSpeechHandle.noOp();
    }

    if (!ref.read(modelRegistryProvider)[ModelId.tts]!.isReady) {
      _log.info('[TTS] $_ttsModelName not ready — loading for speakStream');
      try {
        await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.tts);
      } catch (e, st) {
        _log.warning(
          '[TTS] $_ttsModelName load failed — cannot speakStream: $e',
          e,
          st,
        );
        return TtsSpeechHandle.noOp();
      }
    }

    ref
        .read(voiceActivityServiceProvider.notifier)
        .suspendInference(isTts: true);
    await Future<void>.delayed(_kVadSuspendDelay);

    if (_isSuperseded(myGeneration)) {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .resumeInference(afterTts: true);
      return TtsSpeechHandle.noOp();
    }

    final handle = TtsSpeechHandle._();
    _activeHandle = handle;
    _isSpeaking = true;
    _safeSetState(true);
    ref.read(agentSpeakingProvider.notifier).setLocalTtsState(true);

    _runStreamingPlayback(textDeltas, handle)
        .catchError((Object e) {
          _log.warning('TTS streaming playback error: $e');
          scheduleUnknownNativeRecover(e, fallbackId: ModelId.tts);
        })
        .whenComplete(() => _onPlaybackDone(myGeneration, handle));

    return handle;
  }

  Future<void> _onPlaybackDone(int myGeneration, TtsSpeechHandle handle) async {
    try {
      if (_isSuperseded(myGeneration)) {
        _log.fine('[TTS] Skipping stale whenComplete (gen $_generation)');
        return;
      }
      if (!ref.mounted) {
        return;
      }

      final durationMs = handle.totalSamples > 0
          ? (handle.totalSamples / AecConstants.renderSampleRate * 1000).round()
          : 0;
      if (durationMs > 0) {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .noteLastTtsPlaybackDuration(durationMs);
      }
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordPlaybackComplete(totalSamples: handle.totalSamples);

      _log.info('[TTS] Playback done — arming echo guard and resuming VAD');
      ref
          .read(modelRegistryProvider.notifier)
          .prepareWhisperForListeningInBackground();

      // End agent-speaking before resuming VAD so coordinator arms postResponse
      // and the speaker echo guard is active before mic inference runs.
      if (!handle.isCancelled) {
        ref.read(agentSpeakingProvider.notifier).setLocalTtsState(false);
        await Future<void>.delayed(Duration.zero);
      }
      _resumeVadAfterTts();
    } finally {
      // Always unblock awaiters on this handle (including superseded/cancelled).
      if (!handle.isCancelled) {
        handle._complete();
      }
      // Do not clear global speaking state if a newer utterance superseded this one.
      if (!_isSuperseded(myGeneration)) {
        _isSpeaking = false;
        _safeSetState(false);
        HaloAudioTxBridge.endTtsPlaybackHold();
        if (ref.mounted && handle.isCancelled) {
          ref.read(agentSpeakingProvider.notifier).setLocalTtsState(false);
        }
      }
    }
  }

  Future<TtsSpeechHandle> _playWavInternal(
    Uint8List wav,
    int myGeneration,
  ) async {
    _didStopActiveStream = false;
    _agentResponsePrepared = false;

    if (_isSpeaking) {
      await Future.wait([stopSpeaking(), _invokeBridgeStop()]);
    } else {
      await _invokeBridgeStop();
    }

    if (_isSuperseded(myGeneration)) {
      return TtsSpeechHandle.noOp();
    }

    final pcm = AudioResampler.isWav(wav)
        ? AudioResampler.extractWavPcm(wav)
        : wav;
    if (pcm == null || pcm.isEmpty || pcm.length.isOdd) {
      throw StateError('Cloud TTS WAV has no playable PCM');
    }

    if (VasCapability.isOnDeviceSpeechSupported()) {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .suspendInference(isTts: true);
      await Future<void>.delayed(_kVadSuspendDelay);
    }

    if (_isSuperseded(myGeneration)) {
      _resumeVadAfterTts();
      return TtsSpeechHandle.noOp();
    }

    final handle = TtsSpeechHandle._();
    _activeHandle = handle;
    _isSpeaking = true;
    _safeSetState(true);
    ref.read(agentSpeakingProvider.notifier).setLocalTtsState(true);

    unawaited(
      _runWavPlayback(pcm, handle)
          .catchError((Object e) {
            _log.warning('WAV playback error: $e');
          })
          .whenComplete(() => _onPlaybackDone(myGeneration, handle)),
    );

    return handle;
  }

  Future<void> _runWavPlayback(Uint8List pcm, TtsSpeechHandle handle) async {
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    final shouldPlayLocal = _shouldPlayOnPhoneSpeaker(route, isHalo);
    _kickHaloBlePlayback();

    final floats = AudioResampler.pcm16LeToFloat64(pcm);
    var totalSamples = 0;
    DateTime? firstChunkAt;
    var localStreamStarted = false;
    var keepAliveHeld = false;

    try {
      if (handle.isCancelled || !_isSpeaking) {
        return;
      }

      if (shouldPlayLocal) {
        _kickPhonePlayback();
        unawaited(_acquireTtsVoiceSession(reason: 'phone_tts'));
        await _ensurePhoneOutputReady();
        localStreamStarted = true;
        const chunk = 4096;
        for (var i = 0; i < floats.length; i += chunk) {
          if (handle.isCancelled || !_isSpeaking) {
            break;
          }
          final end = (i + chunk < floats.length) ? i + chunk : floats.length;
          final slice = Float64List.sublistView(floats, i, end);
          firstChunkAt ??= DateTime.now();
          await _ttsBridge.invokeMethod('appendChunk', slice);
          totalSamples += slice.length;
          handle.totalSamples = totalSamples;
        }
      } else if (isHalo &&
          ref.read(audioOutputProvider) != AudioConstants.none) {
        keepAliveHeld = true;
        await HaloBleKeepAlive.acquire(
          reason: 'tts_wav',
          sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
        );
        firstChunkAt = DateTime.now();
        // Half-second chunks like TTS sentences: each waits for TX space.
        // One whole-WAV enqueue overran the 500-frame native queue and
        // dropped thousands of frames (garbled audio on long WAVs).
        const chunkBytes = DeviceController.haloSpeakerLc3SampleRateHz ~/ 2 * 2;
        for (var i = 0; i < pcm.length; i += chunkBytes) {
          if (handle.isCancelled || !_isSpeaking) {
            break;
          }
          final end = (i + chunkBytes < pcm.length)
              ? i + chunkBytes
              : pcm.length;
          await _enqueueHaloAudio(
            Uint8List.sublistView(pcm, i, end),
            sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
          );
          totalSamples = end ~/ 2;
          handle.totalSamples = totalSamples;
        }
      }

      if (!handle.isCancelled && _isSpeaking && totalSamples > 0) {
        final timeoutMs =
            (totalSamples / AecConstants.renderSampleRate * 1000).ceil() +
            _kPostPlaybackDrainPad.inMilliseconds;
        if (shouldPlayLocal) {
          try {
            await Future.any([
              _ttsBridge.invokeMethod<void>('waitForPlaybackComplete'),
              Future<void>.delayed(Duration(milliseconds: timeoutMs)),
            ]);
          } catch (e) {
            _log.fine('[TTS] waitForPlaybackComplete error (non-fatal): $e');
          }
        } else if (ref.read(audioOutputProvider) != AudioConstants.none) {
          await _waitForHaloPlaybackDrain(
            totalSamples: totalSamples,
            playbackStartedAt: firstChunkAt,
          );
        }
      }
    } finally {
      handle.totalSamples = totalSamples;
      _log.info(
        '[TTS] WAV playback finished — samples: $totalSamples, '
        'duration: ${(totalSamples / AecConstants.renderSampleRate * 1000).toStringAsFixed(0)}ms',
      );
      unawaited(HaloTtsCapture.finish());
      if (localStreamStarted) {
        await _invokeBridgeStop();
      }
      if (keepAliveHeld) {
        await HaloBleKeepAlive.release(reason: 'tts_wav');
      }
    }
  }

  // ── Playback ─────────────────────────────────────────────────────────────────

  Future<void> _runStreamingPlayback(
    Stream<String> textDeltas,
    TtsSpeechHandle handle,
  ) async {
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    final shouldPlayLocal = _shouldPlayOnPhoneSpeaker(route, isHalo);
    _kickHaloBlePlayback();
    if (shouldPlayLocal) {
      _kickPhonePlayback();
      unawaited(_acquireTtsVoiceSession(reason: 'phone_tts'));
    }

    final pending = StringBuffer();
    final sentenceQueue = StreamController<String>();
    var hasFlushedOnce = false;

    Future<void> reader() async {
      try {
        await for (final delta in textDeltas) {
          if (handle.isCancelled || !_isSpeaking) {
            break;
          }
          if (delta.isEmpty) {
            continue;
          }
          pending.write(delta);
          final ready = TtsStreamFlush.takeReady(
            pending: pending,
            hasFlushedOnce: hasFlushedOnce,
          );
          if (ready == null) {
            continue;
          }
          final clean = ready.replaceAll(_kMarkdownPattern, '').trim();
          if (clean.isNotEmpty) {
            hasFlushedOnce = true;
            sentenceQueue.add(clean);
          }
        }
        final tail = pending.toString();
        if (tail.trim().isNotEmpty) {
          final clean = tail.replaceAll(_kMarkdownPattern, '').trim();
          if (clean.isNotEmpty) {
            sentenceQueue.add(clean);
          }
        }
      } finally {
        await sentenceQueue.close();
      }
    }

    var localStreamStarted = false;
    var totalSamples = 0;
    var firstSentenceLogged = false;
    DateTime? firstChunkAt;

    Future<void> ensureAudioStarted() async {
      if (localStreamStarted || !shouldPlayLocal) {
        return;
      }
      final pending = _phoneEngineInFlight;
      if (pending != null) {
        // Arm was kicked during prep — just await it, don't call startStream again.
        await pending;
      } else if (!_phoneEngineReady) {
        // Engine was not pre-warmed (cold path) — call startStream now.
        await _ensurePhoneOutputReady();
      }
      // If _phoneEngineReady is already true, skip _ensurePhoneOutputReady entirely.
      // The redundant startStream method-channel call costs ~400ms even when the
      // AVAudioEngine is already running — this is the source of the measured
      // 'Hardware Playout Start' delay on the phone speaker route.
      localStreamStarted = true;
    }

    // Below ~100 ms @ 16 kHz → treat as a dead TTS infer.
    const deadSentenceMinSamples = 1600;

    Future<int> inferOneSentence(String text, {required int attempt}) async {
      final streamId = 'tts_${DateTime.now().microsecondsSinceEpoch}_a$attempt';
      handle._streamIds.add(streamId);
      var sentenceSamples = 0;
      var sentenceChunks = 0;
      var genTok = 0;
      var tokSec = 0.0;

      await for (final audioChunk in QlipSdk.inferStream(
        modelName: _ttsModelName,
        inputJson: VasPlatformModelSettings.ttsInferInputJson(text: text),
        streamId: streamId,
      )) {
        if (handle.isCancelled || !_isSpeaking) {
          break;
        }
        if (audioChunk['was_cancelled'] == true) {
          break;
        }

        final audio = audioChunk['audio'] as Float64List?;
        final isFinal = audioChunk['is_final'] as bool? ?? false;

        if (audio != null && audio.isNotEmpty) {
          if (firstChunkAt == null) {
            firstChunkAt = DateTime.now();
            ref
                .read(voiceTurnLatencyTrackerProvider.notifier)
                .recordTtsFirstChunk(samples: audio.length);
          }
          sentenceChunks++;
          ref.read(agentSpeakingProvider.notifier).setLocalTtsState(true);

          if (shouldPlayLocal) {
            await ensureAudioStarted();
            ref
                .read(voiceTurnLatencyTrackerProvider.notifier)
                .recordPlayoutStart();
            await _ttsBridge.invokeMethod('appendChunk', audio);
          } else if (ref.read(audioOutputProvider) != AudioConstants.none) {
            // Keep encode from outrunning the 10ms BLE pacer (overflow drops
            // sounded like TTS eating words mid-sentence).
            if (handle.isCancelled || !_isSpeaking) {
              break;
            }
            ref
                .read(voiceTurnLatencyTrackerProvider.notifier)
                .recordPlayoutStart();
            await _enqueueHaloAudio(
              _float64ToInt16Bytes(audio),
              sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
            );
          }

          sentenceSamples += audio.length;
          totalSamples += audio.length;
          handle.totalSamples = totalSamples;
        }

        if (isFinal) {
          genTok = (audioChunk['generated_tokens'] as num?)?.toInt() ?? 0;
          tokSec = (audioChunk['tokens_per_second'] as num?)?.toDouble() ?? 0.0;
          _log.info(
            '[TTS] Sentence stream complete — $sentenceChunks chunk(s), '
            '$sentenceSamples samples'
            '${genTok > 0 ? ", $genTok tok @ ${tokSec.toStringAsFixed(1)} tok/s" : ""}'
            '${attempt > 0 ? " (retry $attempt)" : ""}'
            '${_ttsSpeedContext(genTok: genTok, tokSec: tokSec, samples: sentenceSamples)}',
          );
        }
      }
      return sentenceSamples;
    }

    Future<void> emitSentence(String text) async {
      if (text.isEmpty || handle.isCancelled || !_isSpeaking) {
        return;
      }
      _noteSpokenText(text);

      if (!firstSentenceLogged) {
        firstSentenceLogged = true;
        _log.info('[VAS_LATENCY] t_tts_first_sentence');
        ref
            .read(voiceTurnLatencyTrackerProvider.notifier)
            .recordTtsInferStart();
      }

      _log.info(
        '[TTS] Streaming sentence "${text.substring(0, text.length.clamp(0, 60))}" '
        'on "$route"',
      );

      for (var attempt = 0; attempt < 2; attempt++) {
        if (handle.isCancelled || !_isSpeaking) {
          return;
        }
        final sentenceSamples = await inferOneSentence(text, attempt: attempt);
        final looksDead =
            sentenceSamples < deadSentenceMinSamples && text.trim().length > 8;
        if (!looksDead || handle.isCancelled || !_isSpeaking) {
          return;
        }
        _log.warning(
          '[TTS] Dead sentence ($sentenceSamples samples) — retry once',
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }

    Future<void> writer() async {
      await for (final sentence in sentenceQueue.stream) {
        if (handle.isCancelled || !_isSpeaking) {
          break;
        }
        await emitSentence(sentence);
      }
    }

    final haloBlePath =
        !shouldPlayLocal &&
        isHalo &&
        ref.read(audioOutputProvider) != AudioConstants.none;
    // Per-playback hold: refcounted so a superseded utterance's cleanup never
    // releases the lock-screen audio session under the next utterance.
    var keepAliveHeld = false;

    try {
      if (haloBlePath) {
        keepAliveHeld = true;
        await HaloBleKeepAlive.acquire(
          reason: 'tts_stream',
          sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
        );
      }
      await Future.wait([reader(), writer()]);

      if (!handle.isCancelled && _isSpeaking && totalSamples > 0) {
        final timeoutMs =
            (totalSamples / AecConstants.renderSampleRate * 1000).ceil() +
            _kPostPlaybackDrainPad.inMilliseconds;

        if (shouldPlayLocal) {
          try {
            await Future.any([
              _ttsBridge.invokeMethod<void>('waitForPlaybackComplete'),
              Future<void>.delayed(Duration(milliseconds: timeoutMs)),
            ]);
          } catch (e) {
            _log.fine('[TTS] waitForPlaybackComplete error (non-fatal): $e');
          }
        } else if (ref.read(audioOutputProvider) != AudioConstants.none) {
          await _waitForHaloPlaybackDrain(
            totalSamples: totalSamples,
            playbackStartedAt: firstChunkAt,
          );
        }
      }
    } finally {
      handle.totalSamples = totalSamples;
      _log.info(
        '[TTS] Streaming finished — samples: $totalSamples, '
        'duration: ${(totalSamples / AecConstants.renderSampleRate * 1000).toStringAsFixed(0)}ms',
      );
      unawaited(HaloTtsCapture.finish());
      if (localStreamStarted) {
        await _invokeBridgeStop();
      }
      if (keepAliveHeld) {
        await HaloBleKeepAlive.release(reason: 'tts_stream');
      }
      // Next utterance must re-arm — drain often leaves TX in comfort underrun.
      if (haloBlePath) {
        _haloForcePlaybackRearm = true;
        _haloArmSucceeded = false;
      }
      // Phone: next speak must re-startStream even if this turn was Halo-routed
      // (route can flip) or localStreamStarted was false after a failed arm.
      _phoneEngineReady = false;
    }
  }

  Future<void> _runPlayback(String text, TtsSpeechHandle handle) async {
    final route = ref.read(audioOutputProvider);
    final isHalo =
        ref.read(deviceControllerProvider).device?.type ==
        BrilliantDeviceType.halo;
    final shouldPlayLocal = _shouldPlayOnPhoneSpeaker(route, isHalo);
    _kickHaloBlePlayback();

    // Strip markdown in a single compiled-regex pass.
    final cleanText = text.replaceAll(_kMarkdownPattern, '').trim();
    if (cleanText.isEmpty) {
      return;
    }
    _noteSpokenText(cleanText);

    // The SDK now handles internal sentence-splitting and chunking.
    // We pass the full text in a single inferStream call and the SDK
    // streams audio chunks back progressively — no client-side
    // sentence accumulator needed.
    final streamId = 'tts_${DateTime.now().microsecondsSinceEpoch}';
    handle._streamIds.add(streamId);

    int totalSamples = 0;
    int chunkCount = 0;
    DateTime? firstChunkAt;
    bool localStreamStarted = false;
    bool keepAliveHeld = false;

    _log.info(
      '[TTS] Starting "${cleanText.substring(0, cleanText.length.clamp(0, 60))}" '
      'on "$route"',
    );

    try {
      if (handle.isCancelled || !_isSpeaking) {
        return;
      }

      if (shouldPlayLocal) {
        _kickPhonePlayback();
        unawaited(_acquireTtsVoiceSession(reason: 'phone_tts'));
      } else if (isHalo &&
          ref.read(audioOutputProvider) != AudioConstants.none) {
        keepAliveHeld = true;
        await HaloBleKeepAlive.acquire(
          reason: 'tts_single',
          sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
        );
      }

      await for (final audioChunk in QlipSdk.inferStream(
        modelName: _ttsModelName,
        inputJson: VasPlatformModelSettings.ttsInferInputJson(text: cleanText),
        streamId: streamId,
      )) {
        if (handle.isCancelled || !_isSpeaking) {
          break;
        }
        if (audioChunk['was_cancelled'] == true) {
          break;
        }

        final audio = audioChunk['audio'] as Float64List?;
        final isFinal = audioChunk['is_final'] as bool? ?? false;

        if (audio != null && audio.isNotEmpty) {
          firstChunkAt ??= DateTime.now();
          chunkCount++;

          // Idempotent — safe to call per audio chunk.
          ref.read(agentSpeakingProvider.notifier).setLocalTtsState(true);

          if (shouldPlayLocal) {
            if (!localStreamStarted) {
              final pending = _phoneEngineInFlight;
              if (pending != null) {
                await pending;
              } else if (!_phoneEngineReady) {
                // Cold path — engine not pre-warmed, call startStream now.
                await _ensurePhoneOutputReady();
              }
              // Skip _ensurePhoneOutputReady if already ready — same as
              // _runStreamingPlayback to avoid the ~400ms startStream stall.
              localStreamStarted = true;
            }
            await _ttsBridge.invokeMethod('appendChunk', audio);
          } else if (ref.read(audioOutputProvider) != AudioConstants.none) {
            // Bluetooth / auto → Halo BLE (route re-read per chunk so a
            // mid-utterance mute is respected immediately).
            await _enqueueHaloAudio(
              _float64ToInt16Bytes(audio),
              sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
            );
          }

          totalSamples += audio.length;
          handle.totalSamples = totalSamples;
        }

        if (isFinal) {
          // Log SDK-reported token stats from the final sentinel chunk.
          final genTok = (audioChunk['generated_tokens'] as num?)?.toInt();
          final tokSec = (audioChunk['tokens_per_second'] as num?)?.toDouble();
          _log.info(
            '[TTS] Stream complete — $chunkCount chunk(s), $totalSamples samples'
            '${genTok != null ? ", $genTok tok @ ${tokSec?.toStringAsFixed(1)} tok/s" : ""}'
            '${_ttsSpeedContext(genTok: genTok ?? 0, tokSec: tokSec ?? 0, samples: totalSamples)}',
          );
        }
      }

      // Wait for audio to finish on the active output route.
      if (!handle.isCancelled && _isSpeaking && totalSamples > 0) {
        final timeoutMs =
            (totalSamples / AecConstants.renderSampleRate * 1000).ceil() +
            _kPostPlaybackDrainPad.inMilliseconds;

        if (shouldPlayLocal) {
          // Native AVAudioPlayerNode: sentinel buffer resolves when drained.
          // Safety: reset() does not fire completion — cap with duration + pad.
          try {
            await Future.any([
              _ttsBridge.invokeMethod<void>('waitForPlaybackComplete'),
              Future<void>.delayed(Duration(milliseconds: timeoutMs)),
            ]);
          } catch (e) {
            _log.fine('[TTS] waitForPlaybackComplete error (non-fatal): $e');
          }
        } else if (ref.read(audioOutputProvider) != AudioConstants.none) {
          // Halo / BLE: chunks enqueue during generation — wait remaining only.
          await _waitForHaloPlaybackDrain(
            totalSamples: totalSamples,
            playbackStartedAt: firstChunkAt,
          );
        }
      }
    } finally {
      handle.totalSamples = totalSamples;
      _log.info(
        '[TTS] Finished — samples: $totalSamples, '
        'duration: ${(totalSamples / AecConstants.renderSampleRate * 1000).toStringAsFixed(0)}ms',
      );
      unawaited(HaloTtsCapture.finish());
      if (localStreamStarted) {
        await _invokeBridgeStop();
      }
      if (keepAliveHeld) {
        await HaloBleKeepAlive.release(reason: 'tts_single');
      }
    }
  }

  // ── Small helpers ────────────────────────────────────────────────────────────

  /// Compiled once at class level — never rebuilt on each speak() call.
  static final _kMarkdownPattern = RegExp(r'[*#`~]');

  bool _isSuperseded(int gen) => gen != _generation;

  void _safeSetState(bool value) {
    if (ref.mounted) state = value;
  }

  void _resumeVadAfterTts() {
    if (!ref.mounted) {
      return;
    }
    try {
      ref
          .read(voiceActivityServiceProvider.notifier)
          .resumeInference(afterTts: true);
    } catch (_) {}
  }

  Future<void> _invokeBridgeStop() async {
    _phoneEngineGeneration++;
    _phoneEngineReady = false;
    _phoneEngineInFlight = null;
    try {
      await _ttsBridge.invokeMethod('stopStream');
    } catch (e) {
      _log.warning('[TTS] Bridge stop error: $e');
    } finally {
      // Restore Android MODE_NORMAL / release iOS session when hold hits 0.
      await _releasePhoneTtsSession();
    }
  }

  Future<void> _acquireTtsVoiceSession({required String reason}) async {
    if (_phoneTtsVoiceHeld) {
      return;
    }
    await LiveKitNativeAudioSession.acquireVoiceSession(reason: reason);
    _phoneTtsVoiceHeld = true;
  }

  Future<void> _releasePhoneTtsSession() async {
    if (!_phoneTtsVoiceHeld) {
      return;
    }
    _phoneTtsVoiceHeld = false;
    await LiveKitNativeAudioSession.releaseVoiceSession(reason: 'phone_tts');
  }

  /// Stops TTS engines after a BLE disconnect.
  Future<void> teardownNativePlayback() async {
    try {
      await _ttsBridge.invokeMethod('teardownAudio');
    } catch (e) {
      _log.warning('[TTS] Bridge teardown error (non-fatal): $e');
    } finally {
      // BLE is gone — drop every keep-alive hold, not just this service's.
      await HaloBleKeepAlive.forceStop(reason: 'ble_teardown');
      await _releasePhoneTtsSession();
    }
  }

  // ── Halo BLE helpers ─────────────────────────────────────────────────────────

  /// Waits only for audio still left to play on Halo.
  ///
  /// Chunks are enqueued during generation; a full-duration sleep after the
  /// stream ends double-counts wall time already spent playing and kept
  /// [agentSpeakingProvider] true (hiding encounter text input) for tens of
  /// seconds after speech had already finished on-device.
  Future<void> _waitForHaloPlaybackDrain({
    required int totalSamples,
    required DateTime? playbackStartedAt,
  }) async {
    if (totalSamples <= 0) {
      return;
    }
    final totalMs =
        (totalSamples / AecConstants.haloSpeakerRenderSampleRate * 1000)
            .ceil() +
        _kPostPlaybackDrainPad.inMilliseconds;
    final elapsedMs = playbackStartedAt == null
        ? 0
        : DateTime.now().difference(playbackStartedAt).inMilliseconds;
    // BLE / LC3 pacer head latency + small slack after the last packet.
    const bleSlackMs = 300;
    final remainingMs = (totalMs - elapsedMs + bleSlackMs).clamp(
      0,
      totalMs + bleSlackMs,
    );
    _log.info(
      '[TTS] Halo drain remaining=${remainingMs}ms '
      '(total=${totalMs}ms elapsed=${elapsedMs}ms samples=$totalSamples)',
    );
    if (remainingMs <= 0) {
      return;
    }
    // Prefer native pacer-empty when bound; fall back to open-loop remaining.
    if (HaloAudioTxBridge.isBound) {
      await HaloAudioTxBridge.waitUntilEmpty(
        timeout: Duration(milliseconds: remainingMs),
      );
      return;
    }
    await Future<void>.delayed(Duration(milliseconds: remainingMs));
  }

  Future<void> _enqueueHaloAudio(
    Uint8List pcmBytes, {
    required int sampleRateHz,
  }) async {
    // Both awaits below can park this chunk for seconds behind a full TX
    // queue. Field 2026-09-17: a chunk parked there was enqueued after the
    // Halo button ended the turn, re-arming and cold-starting the speaker so
    // Noa kept talking past the stop.
    final gen = _generation;
    try {
      await _awaitHaloBlePlaybackIfNeeded();
      // Backpressure before + inside encode (device_audio_section) so LC3
      // never rides the native 500-frame ceiling.
      await HaloAudioTxBridge.awaitSpaceIfNeeded();
      if (gen != _generation || !_isSpeaking) {
        _log.info('[TTS] Halo enqueue dropped — turn ended while queued');
        return;
      }
      if (_haloLeadInPending) {
        _haloLeadInPending = false;
        _replyAudioStartedAt = DateTime.now();
        final padBytes =
            sampleRateHz * _kHaloLeadInSilence.inMilliseconds ~/ 1000 * 2;
        _log.info(
          '[TTS] Halo lead-in silence '
          '(${_kHaloLeadInSilence.inMilliseconds}ms, $padBytes bytes)',
        );
        _log.info(
          '[SPK_FIRST_AUDIO] last speaker restart '
          '${ref.read(deviceControllerProvider.notifier).haloSpeakerRestartAge()}'
          ' ago; queuedFrames=${HaloAudioTxBridge.speechFramesQueued}',
        );
        final pad = Uint8List(padBytes);
        HaloTtsCapture.begin();
        HaloTtsCapture.add(pad, sampleRateHz: sampleRateHz);
        await ref
            .read(deviceControllerProvider.notifier)
            .enqueueHaloSpeakerAudio(pad, inputSampleRate: sampleRateHz);
      }
      HaloTtsCapture.add(pcmBytes, sampleRateHz: sampleRateHz);
      await ref
          .read(deviceControllerProvider.notifier)
          .enqueueHaloSpeakerAudio(
            pcmBytes,
            inputSampleRate: sampleRateHz,
            conditionLoudness: true,
          );
    } catch (e) {
      _log.warning('[TTS] Halo enqueue error: $e');
    }
  }

  static Uint8List _float64ToInt16Bytes(Float64List samples) {
    final out = ByteData(samples.length * 2);
    for (int i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      out.setInt16(
        i * 2,
        (clamped * 32767).round().clamp(-32768, 32767),
        Endian.little,
      );
    }
    return out.buffer.asUint8List();
  }
}
