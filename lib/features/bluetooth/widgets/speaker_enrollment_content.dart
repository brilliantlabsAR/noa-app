import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/core/utils/audio_focus_recovery.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/theme/bluetooth_theme.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_ui.dart';
import 'package:noa/features/bluetooth/widgets/speaker_enrollment_level_meter.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_enrollment_recorder.dart';
import 'package:noa/features/speaker_id/services/speaker_enrollment_validator.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/features/onboarding/providers/coach_target_action_request_provider.dart';

enum _EnrollmentUiPhase {
  preparing,
  ready,
  recording,
  validating,
  takeComplete,
  success,
  fail,
}

/// One accepted enrollment take with the phrase the user was asked to read.
class _EnrollmentTake {
  const _EnrollmentTake({required this.samples, required this.expectedPhrase});

  final List<double> samples;
  final String expectedPhrase;
}

/// Mandatory voice calibration before the audio pipeline starts.
class SpeakerEnrollmentContent extends ConsumerStatefulWidget {
  const SpeakerEnrollmentContent({
    super.key,
    required this.bluetoothState,
    required this.onEnrollmentComplete,
  });

  final BluetoothControllerState bluetoothState;
  final VoidCallback onEnrollmentComplete;

  @override
  ConsumerState<SpeakerEnrollmentContent> createState() =>
      _SpeakerEnrollmentContentState();
}

class _SpeakerEnrollmentContentState
    extends ConsumerState<SpeakerEnrollmentContent> {
  _EnrollmentUiPhase _phase = _EnrollmentUiPhase.preparing;
  Timer? _recordTimer;
  Timer? _progressTimer;
  double _recordProgress = 0.0;
  double _voiceLevel = 0.0;

  /// Bumped by the 50 ms recording tick so only the meter and the % label
  /// rebuild, not the whole card.
  final ValueNotifier<int> _meterTick = ValueNotifier<int>(0);
  String? _errorMessage;
  bool _completeDispatched = false;

  /// True while mic is live but the timed window has not started yet.
  bool _awaitingSpeech = false;

  /// True from Continue until first audio — status shows Starting… not Listening…
  bool _micStarting = false;
  bool _submitInFlight = false;
  bool _startInFlight = false;
  bool _prepareInFlight = false;

  int _postOnsetQuietMs = 0;
  double _postOnsetPeakRms = 0.0;

  /// After save quality fail with room for another take (4 or 5).
  bool _needsStrengtheningTake = false;
  late final SpeakerEnrollmentRecorder _recorder;

  /// Phone mic enrollment holds this so LiveKit/ExoPlayer focus recovery
  /// does not reconfigure the audio session mid-capture.
  bool _phoneFocusSuppressed = false;

  final List<_EnrollmentTake> _completedTakes = [];

  /// ~100 ms @ 16 kHz for live level meter.
  static const _levelWindowSamples = 1600;

  @override
  void initState() {
    super.initState();
    _recorder = ref.read(speakerEnrollmentRecorderProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepareEnrollmentModels());
    });
  }

  /// Warm VAD / SID / Whisper (+ Halo LC3). Take 1 stays manual so the user
  /// can read the phrase; takes 2+ still auto-start after submit.
  Future<void> _prepareEnrollmentModels() async {
    if (_prepareInFlight || _completeDispatched) {
      return;
    }
    _prepareInFlight = true;
    try {
      await _clearStaleHaloHint();
      if (!mounted) {
        return;
      }
      if (_phase == _EnrollmentUiPhase.preparing) {
        setState(() {
          _errorMessage = null;
        });
      }
      final glassless = ref.read(glasslessModeNotifierProvider);
      final warm = <Future<void>>[
        ref
            .read(speakerEnrollmentValidatorProvider)
            .ensureEnrollmentModelsReady()
            .then((_) {}),
      ];
      if (!glassless) {
        warm.add(_recorder.prepareHaloCapture());
      }
      await Future.wait(warm);
      if (!mounted || _completeDispatched) {
        return;
      }
      if (_phase == _EnrollmentUiPhase.preparing) {
        setState(() {
          _phase = _EnrollmentUiPhase.ready;
        });
        unawaited(_pushPhraseToHaloDisplay());
      }
    } finally {
      _prepareInFlight = false;
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _progressTimer?.cancel();
    _meterTick.dispose();
    _releasePhoneFocusSuppress();
    unawaited(_recorder.stop(discard: true));
    unawaited(_clearHaloDisplay());
    super.dispose();
  }

  void _beginPhoneFocusSuppress() {
    if (_phoneFocusSuppressed) {
      return;
    }
    _phoneFocusSuppressed = true;
    AudioFocusRecovery.pushSuppressRecover(reason: 'phone_speaker_enrollment');
  }

  void _releasePhoneFocusSuppress() {
    if (!_phoneFocusSuppressed) {
      return;
    }
    _phoneFocusSuppressed = false;
    AudioFocusRecovery.popSuppressRecover(reason: 'phone_speaker_enrollment');
  }

  void _noteEnrollmentFailed() {
    ref.read(onboardingJourneyProvider.notifier).recordFailedAttempt();
  }

  Future<void> _clearStaleHaloHint() async {
    try {
      await ref.read(displayControllerProvider.notifier).clearTextDisplay();
    } catch (_) {}
  }

  int get _takeTotal {
    const min = SpeakerIdConstants.enrollmentTakeCountMin;
    const max = SpeakerIdConstants.enrollmentTakeCountMax;
    final n = _completedTakes.length;
    if (n >= max) {
      return max;
    }
    if (_phase == _EnrollmentUiPhase.preparing ||
        _phase == _EnrollmentUiPhase.recording ||
        _phase == _EnrollmentUiPhase.fail ||
        _phase == _EnrollmentUiPhase.takeComplete ||
        _needsStrengtheningTake) {
      final next = n + 1;
      if (next < min) {
        return min;
      }
      if (next > max) {
        return max;
      }
      return next;
    }
    if (n < min) {
      return min;
    }
    return n;
  }

  int get _currentTakeNumber {
    if (_phase == _EnrollmentUiPhase.success) {
      return _takeTotal;
    }
    final next = _completedTakes.length + 1;
    if (next > _takeTotal) {
      return _takeTotal;
    }
    return next;
  }

  String get _currentPhrase =>
      SpeakerIdConstants.phraseForTake(_currentTakeNumber);

  String get _currentDisplayPrompt =>
      SpeakerIdConstants.displayPromptForTake(_currentTakeNumber);

  double _recentRms(List<double> samples) {
    if (samples.isEmpty) {
      return 0.0;
    }
    final start = math.max(0, samples.length - _levelWindowSamples);
    return SpeakerIdService.computeRms(samples.sublist(start));
  }

  double _displayVoiceLevel(double rms) {
    const floor = SpeakerIdConstants.minRms;
    const ceiling = 0.12;
    final mapped = ((rms - floor) / (ceiling - floor)).clamp(0.0, 1.0);
    // Soft curve so quiet speech still moves the orb.
    return math.sqrt(mapped);
  }

  Future<void> _pushPhraseToHaloDisplay() async {
    final device = widget.bluetoothState.connectedDevice;
    if (device == null) {
      return;
    }
    final haloText = _needsStrengtheningTake
        ? 'Extra take $_currentTakeNumber\n$_currentDisplayPrompt'
        : 'Take $_currentTakeNumber of '
              '${SpeakerIdConstants.enrollmentTakeCountMin}\n$_currentDisplayPrompt';
    try {
      await ref
          .read(displayControllerProvider.notifier)
          .sendPersistentText(haloText);
    } catch (_) {}
  }

  Future<void> _clearHaloDisplay() async {
    try {
      await ref.read(displayControllerProvider.notifier).clearTextDisplay();
    } catch (_) {}
  }

  Future<void> _onStartPressed() async {
    if (_startInFlight ||
        _phase == _EnrollmentUiPhase.preparing ||
        _phase == _EnrollmentUiPhase.recording ||
        _phase == _EnrollmentUiPhase.validating ||
        _phase == _EnrollmentUiPhase.success) {
      return;
    }

    _startInFlight = true;
    _recordTimer?.cancel();
    _progressTimer?.cancel();

    setState(() {
      _phase = _EnrollmentUiPhase.recording;
      _micStarting = true;
      _awaitingSpeech = false;
      _errorMessage = null;
      _recordProgress = 0.0;
      _voiceLevel = 0.0;
    });

    final glassless = ref.read(glasslessModeNotifierProvider);
    if (glassless) {
      _beginPhoneFocusSuppress();
    }

    // Phrase on glasses before mic opens (avoids speaking the previous line).
    await _pushPhraseToHaloDisplay();
    if (!mounted || _phase != _EnrollmentUiPhase.recording) {
      _startInFlight = false;
      return;
    }

    // Fast path when already warm; recovers Unknown-model after mode switch.
    final modelsOk = await ref
        .read(speakerEnrollmentValidatorProvider)
        .ensureEnrollmentModelsReady();
    if (!mounted || _phase != _EnrollmentUiPhase.recording) {
      _startInFlight = false;
      return;
    }
    if (!modelsOk) {
      _releasePhoneFocusSuppress();
      if (!mounted) {
        _startInFlight = false;
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _errorMessage =
            'Voice models still loading — wait a moment and try again';
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    }

    try {
      await _recorder.start(
        haloDevice: widget.bluetoothState.connectedDevice,
        glassless: glassless,
      );
    } on MicrophonePermissionDeniedException {
      _releasePhoneFocusSuppress();
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _errorMessage =
            'Microphone permission needed — allow it for Noa in Settings, '
            'then try again';
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    } on TimeoutException {
      _releasePhoneFocusSuppress();
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _errorMessage =
            'Mic decoder still starting — wait a moment and try again';
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    } catch (e) {
      _releasePhoneFocusSuppress();
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _errorMessage = 'Could not start microphone — try again';
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    }

    if (!mounted || _phase != _EnrollmentUiPhase.recording) {
      _startInFlight = false;
      return;
    }

    final gotAudio = await _recorder.waitForFirstAudioWithRetry();
    if (!mounted || _phase != _EnrollmentUiPhase.recording) {
      _startInFlight = false;
      return;
    }
    if (!gotAudio) {
      await _recorder.stop(discard: true);
      _releasePhoneFocusSuppress();
      if (!mounted) {
        _startInFlight = false;
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _errorMessage =
            "We didn't hear the mic — check Halo / phone mic and try again";
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    }

    if (mounted) {
      setState(() {
        _micStarting = false;
        _awaitingSpeech = true;
        _recordProgress = 0.0;
      });
    }
    final validator = ref.read(speakerEnrollmentValidatorProvider);
    final onsetSample = await validator.waitForSpeechOnset(
      samplesProvider: () => _recorder.capturedSamples,
      isActive: () =>
          mounted &&
          _phase == _EnrollmentUiPhase.recording &&
          _recorder.isRecording,
    );
    if (!mounted || _phase != _EnrollmentUiPhase.recording) {
      _startInFlight = false;
      return;
    }
    if (onsetSample == null) {
      await _recorder.stop(discard: true);
      _releasePhoneFocusSuppress();
      if (!mounted) {
        _startInFlight = false;
        return;
      }
      setState(() {
        _phase = _EnrollmentUiPhase.fail;
        _micStarting = false;
        _awaitingSpeech = false;
        _errorMessage = "We didn't hear you — read the phrase aloud clearly";
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
      });
      _noteEnrollmentFailed();
      _startInFlight = false;
      return;
    }

    final keepFrom =
        (onsetSample - SpeakerIdConstants.enrollmentSpeechPrerollSamples).clamp(
          0,
          _recorder.capturedSamples.length,
        );
    _recorder.trimLeadingTo(keepFrom);
    // Min/max/progress count from here — preroll must not burn the budget.
    _recorder.markTimedWindowStart();
    _postOnsetQuietMs = 0;
    _postOnsetPeakRms = 0.0;
    if (mounted) {
      setState(() {
        _awaitingSpeech = false;
        _recordProgress = _recorder.progress;
      });
    }

    final safetyMax = Duration(
      milliseconds: (SpeakerIdConstants.enrollmentMaxDurationSec * 1000)
          .round(),
    );
    final endSilenceMs = (SpeakerIdConstants.enrollmentEndSilenceSec * 1000)
        .round();

    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || _phase != _EnrollmentUiPhase.recording) {
        return;
      }
      final samples = _recorder.capturedSamples;
      final p = _recorder.progress;
      final rms = _recentRms(samples);
      final level = _displayVoiceLevel(rms);
      // Exponential smooth so the orb does not flicker.
      final smoothed = (_voiceLevel * 0.55) + (level * 0.45);
      _recordProgress = p;
      _voiceLevel = smoothed;
      _meterTick.value++;

      if (rms > _postOnsetPeakRms) {
        _postOnsetPeakRms = rms;
      }

      final silenceFloor = math.max(
        SpeakerIdConstants.minRms,
        _postOnsetPeakRms * SpeakerIdConstants.enrollmentSilenceRelativeOfPeak,
      );
      final heardSpeech =
          _postOnsetPeakRms >= SpeakerIdConstants.enrollmentOnsetMinRms;
      if (rms < silenceFloor) {
        _postOnsetQuietMs += 50;
      } else {
        _postOnsetQuietMs = 0;
      }

      final hitMax = _recorder.hasMaxDuration;
      final hitSilence =
          heardSpeech &&
          _recorder.hasMinCaptureDuration &&
          _postOnsetQuietMs >= endSilenceMs;
      if (hitMax || hitSilence) {
        _progressTimer?.cancel();
        _recordTimer?.cancel();
        unawaited(_submitRecording());
      }
    });

    _recordTimer?.cancel();
    _recordTimer = Timer(safetyMax, () {
      if (mounted && _phase == _EnrollmentUiPhase.recording) {
        unawaited(_submitRecording());
      }
    });
    _startInFlight = false;
  }

  Future<void> _onStopPressed() async {
    _recordTimer?.cancel();
    _progressTimer?.cancel();
    _startInFlight = false;
    await _recorder.stop(discard: true);
    _releasePhoneFocusSuppress();
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = _EnrollmentUiPhase.ready;
      _micStarting = false;
      _awaitingSpeech = false;
      _recordProgress = 0.0;
      _voiceLevel = 0.0;
      _errorMessage = 'Recording cancelled';
    });
  }

  Future<void> _submitRecording() async {
    if (_submitInFlight) {
      return;
    }
    _submitInFlight = true;
    _recordTimer?.cancel();
    _progressTimer?.cancel();
    try {
      if (!mounted) {
        return;
      }

      setState(() {
        _phase = _EnrollmentUiPhase.validating;
        _awaitingSpeech = false;
        _recordProgress = 1.0;
        _voiceLevel = 0.0;
      });

      final glassless = ref.read(glasslessModeNotifierProvider);
      await _recorder.stop(discard: false);
      final samples = List<double>.from(_recorder.capturedSamples);
      final expectedPhrase = _currentPhrase;

      if (!_recorder.hasMinimumDuration) {
        _releasePhoneFocusSuppress();
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _EnrollmentUiPhase.fail;
          _errorMessage = 'Recording too short — try again';
          _recordProgress = 0.0;
        });
        _noteEnrollmentFailed();
        return;
      }

      final validator = ref.read(speakerEnrollmentValidatorProvider);
      final takeCheck = await validator.validateTakeQuality(samples);
      if (!takeCheck.ok) {
        _releasePhoneFocusSuppress();
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _EnrollmentUiPhase.fail;
          _errorMessage = _messageForFailure(takeCheck);
          _recordProgress = 0.0;
        });
        _noteEnrollmentFailed();
        return;
      }

      final phraseCheck = await validator.validateTakePhrase(
        samples: samples,
        expectedPhrase: expectedPhrase,
      );
      if (!phraseCheck.ok) {
        _releasePhoneFocusSuppress();
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _EnrollmentUiPhase.fail;
          _errorMessage = _messageForFailure(phraseCheck);
          _recordProgress = 0.0;
        });
        _noteEnrollmentFailed();
        return;
      }

      _completedTakes.add(
        _EnrollmentTake(samples: samples, expectedPhrase: expectedPhrase),
      );
      _needsStrengtheningTake = false;
      final saved = _completedTakes.length;

      if (saved < SpeakerIdConstants.enrollmentTakeCountMin) {
        _releasePhoneFocusSuppress();
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = _EnrollmentUiPhase.takeComplete;
          _recordProgress = 1.0;
          _errorMessage = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 1400));
        if (!mounted) {
          return;
        }
        // Release submit lock before next take (avoid nested submit no-ops).
        _submitInFlight = false;
        await _onStartPressed();
        return;
      }

      // Brief check before save.
      if (mounted) {
        setState(() {
          _phase = _EnrollmentUiPhase.takeComplete;
          _recordProgress = 1.0;
        });
        await Future<void>.delayed(const Duration(milliseconds: 450));
      }
      if (!mounted) {
        return;
      }

      await _finishEnrollment(glassless: glassless, validator: validator);
    } finally {
      _submitInFlight = false;
    }
  }

  Future<void> _finishEnrollment({
    required bool glassless,
    required SpeakerEnrollmentValidator validator,
  }) async {
    setState(() {
      _phase = _EnrollmentUiPhase.validating;
      _recordProgress = 1.0;
    });
    final speakerService = ref.read(speakerIdNotifierProvider);
    final pcmTakes = _completedTakes.map((t) => t.samples).toList();
    final result = await validator.validateMultiTakeAndEnroll(
      takes: pcmTakes,
      expectedPhrase: _completedTakes.isNotEmpty
          ? _completedTakes.first.expectedPhrase
          : SpeakerIdConstants.calibrationPhrase,
      speakerService: speakerService,
      glasslessPhone: glassless,
      phraseAlreadyValidated: true,
    );
    _releasePhoneFocusSuppress();
    if (!mounted) {
      return;
    }
    if (!result.ok) {
      final badTakeNumber = _badTakeNumber(result);
      _dropWeakestTake(result);
      _needsStrengtheningTake = true;
      final nextTake = _completedTakes.length + 1;
      setState(() {
        _phase = _EnrollmentUiPhase.ready;
        _recordProgress = 0.0;
        _voiceLevel = 0.0;
        _errorMessage = _strengthenPrompt(
          result,
          badTakeNumber: badTakeNumber,
          nextTake: nextTake,
        );
      });
      _noteEnrollmentFailed();
      return;
    }
    _completedTakes.clear();
    _needsStrengtheningTake = false;
    AppHaptics.success();
    setState(() {
      _phase = _EnrollmentUiPhase.success;
      _voiceLevel = 0.0;
    });
    await _clearHaloDisplay();
    _dispatchComplete();
  }

  int? _badTakeNumber(SpeakerEnrollmentResult result) {
    final i = result.weakestTakeIndex;
    if (i != null && i >= 0 && i < _completedTakes.length) {
      return i + 1;
    }
    if (_completedTakes.isNotEmpty) {
      return _completedTakes.length;
    }
    return null;
  }

  void _dropWeakestTake(SpeakerEnrollmentResult result) {
    final i = result.weakestTakeIndex;
    if (i != null && i >= 0 && i < _completedTakes.length) {
      _completedTakes.removeAt(i);
      return;
    }
    if (_completedTakes.isNotEmpty) {
      _completedTakes.removeLast();
    }
  }

  String _strengthenPrompt(
    SpeakerEnrollmentResult result, {
    required int? badTakeNumber,
    required int nextTake,
  }) {
    final reason = switch (result.failure) {
      SpeakerEnrollmentValidationFailure.phraseMismatch =>
        badTakeNumber == null
            ? "That didn't match the phrase"
            : "Take $badTakeNumber didn't match the phrase",
      SpeakerEnrollmentValidationFailure.noSpeech =>
        badTakeNumber == null
            ? "We didn't hear enough speech"
            : "Take $badTakeNumber didn't have enough clear speech",
      SpeakerEnrollmentValidationFailure.tooQuiet =>
        badTakeNumber == null
            ? 'A take was too quiet'
            : 'Take $badTakeNumber was too quiet',
      SpeakerEnrollmentValidationFailure.embedFailed || null =>
        badTakeNumber == null
            ? 'Could not save voice profile'
            : 'Could not save voice profile — take $badTakeNumber '
                  "didn't match the others well enough",
    };
    final heard = result.transcript?.trim();
    final heardSuffix =
        (result.failure == SpeakerEnrollmentValidationFailure.phraseMismatch &&
            heard != null &&
            heard.isNotEmpty)
        ? ' Heard: "$heard".'
        : '';
    return '$reason$heardSuffix Record take $nextTake to strengthen your profile.';
  }

  String _messageForFailure(SpeakerEnrollmentResult result) {
    final heard = result.transcript?.trim();
    final heardSuffix = (heard != null && heard.isNotEmpty)
        ? ' Heard: "$heard"'
        : '';
    return switch (result.failure) {
      SpeakerEnrollmentValidationFailure.tooQuiet => 'Too quiet — try again',
      SpeakerEnrollmentValidationFailure.noSpeech =>
        "We didn't hear you — read the phrase aloud clearly",
      SpeakerEnrollmentValidationFailure.phraseMismatch =>
        "That didn't match — please read the phrase shown$heardSuffix",
      SpeakerEnrollmentValidationFailure.embedFailed =>
        'Could not save voice profile — try again',
      null => 'Something went wrong — try again',
    };
  }

  void _dispatchComplete() {
    if (_completeDispatched) {
      return;
    }
    _completeDispatched = true;
    final gate = ref.read(speakerEnrollmentGateProvider.notifier);
    final onComplete = widget.onEnrollmentComplete;
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      gate.completeEnrollment();
      if (mounted) {
        onComplete();
      }
    });
  }

  String get _stepLabel {
    if (_phase == _EnrollmentUiPhase.success) {
      return 'Voice profile saved';
    }
    if (_needsStrengtheningTake) {
      return 'Extra take $_currentTakeNumber of '
          '${SpeakerIdConstants.enrollmentTakeCountMax}';
    }
    return '$_currentTakeNumber of '
        '${SpeakerIdConstants.enrollmentTakeCountMin}';
  }

  String? get _statusLine {
    switch (_phase) {
      case _EnrollmentUiPhase.success:
        return null;
      case _EnrollmentUiPhase.preparing:
        return 'Getting ready…';
      case _EnrollmentUiPhase.takeComplete:
        return 'Nice — next phrase…';
      case _EnrollmentUiPhase.validating:
        return _completedTakes.length >=
                SpeakerIdConstants.enrollmentTakeCountMin
            ? 'Saving voice profile…'
            : 'Checking take…';
      case _EnrollmentUiPhase.recording:
        // Mic warm → wait for voice → timed capture (was Listening/Speak/Listening).
        if (_micStarting) {
          return 'Starting…';
        }
        if (_awaitingSpeech) {
          return 'Speak now…';
        }
        return 'Listening…';
      case _EnrollmentUiPhase.fail:
        return _errorMessage ?? 'Please try this take again';
      case _EnrollmentUiPhase.ready:
        if (_errorMessage != null && _errorMessage!.isNotEmpty) {
          return _errorMessage;
        }
        if (_completedTakes.isEmpty) {
          return 'This helps Noa recognize your voice';
        }
        return '${_completedTakes.length} of '
            '${SpeakerIdConstants.enrollmentTakeCountMin} takes saved';
    }
  }

  bool get _statusIsError {
    if (_phase == _EnrollmentUiPhase.fail) {
      return true;
    }
    if (_phase != _EnrollmentUiPhase.ready || _errorMessage == null) {
      return false;
    }
    final lower = _errorMessage!.toLowerCase();
    if (lower.contains('saved') || lower.contains('cancelled')) {
      return false;
    }
    return true;
  }

  /// Secondary cue under the phrase — wait vs speak.
  String? get _recordingCueLine {
    if (_phase != _EnrollmentUiPhase.recording) {
      return null;
    }
    if (_micStarting) {
      return 'Please wait — mic is warming up';
    }
    if (_awaitingSpeech) {
      return 'Read the phrase aloud now';
    }
    return null;
  }

  bool get _statusIsMutedWaiting {
    return _phase == _EnrollmentUiPhase.recording && _micStarting;
  }

  bool get _statusIsSpeakPrompt {
    return _phase == _EnrollmentUiPhase.recording &&
        _awaitingSpeech &&
        !_micStarting;
  }

  Widget _buildStatusLine(BuildContext context) {
    final line = _statusLine!;
    final Color color;
    final FontWeight weight;
    final double? fontSize;
    if (_statusIsError) {
      color = AppColors.accent;
      weight = FontWeight.w600;
      fontSize = null;
    } else if (_statusIsMutedWaiting) {
      color = AppColors.textSecondary(context);
      weight = FontWeight.w500;
      fontSize = AppTypography.captionSize;
    } else if (_statusIsSpeakPrompt) {
      color = AppColors.primary;
      weight = FontWeight.w700;
      fontSize = null;
    } else {
      color = AppColors.primary;
      weight = FontWeight.w600;
      fontSize = null;
    }

    final label = Text(
      line,
      textAlign: TextAlign.center,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: BluetoothTheme.progressLabel(context)
          .copyWith(color: color, fontWeight: weight, fontSize: fontSize),
    );

    if (!_statusIsMutedWaiting) {
      return label;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: AppColors.textSecondary(context),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(child: label),
      ],
    );
  }

  TextStyle _compactButtonTextStyle(BuildContext context) {
    return AppTypography.bodySmall(context).copyWith(
      fontWeight: FontWeight.w600,
      height: 1.0,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  ButtonStyle _compactFilledStyle(BuildContext context) {
    return FilledButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      minimumSize: const Size(0, HaloSetupUi.compactFooterSlotHeight),
      maximumSize: const Size(
        double.infinity,
        HaloSetupUi.compactFooterSlotHeight,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      textStyle: _compactButtonTextStyle(context),
    );
  }

  ButtonStyle _compactOutlinedStyle(BuildContext context) {
    return OutlinedButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      minimumSize: const Size(0, HaloSetupUi.compactFooterSlotHeight),
      maximumSize: const Size(
        double.infinity,
        HaloSetupUi.compactFooterSlotHeight,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      textStyle: _compactButtonTextStyle(context),
    );
  }

  Widget _compactButton({
    required BuildContext context,
    required String label,
    required VoidCallback onPressed,
    required bool filled,
  }) {
    final child = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );
    if (filled) {
      return SizedBox(
        height: HaloSetupUi.compactFooterSlotHeight,
        width: double.infinity,
        child: FilledButton(
          style: _compactFilledStyle(context),
          onPressed: onPressed,
          child: child,
        ),
      );
    }
    return SizedBox(
      height: HaloSetupUi.compactFooterSlotHeight,
      width: double.infinity,
      child: OutlinedButton(
        style: _compactOutlinedStyle(context),
        onPressed: onPressed,
        child: child,
      ),
    );
  }

  Widget? _buildFooter(BuildContext context) {
    if (_phase == _EnrollmentUiPhase.preparing ||
        _phase == _EnrollmentUiPhase.validating ||
        _phase == _EnrollmentUiPhase.success ||
        _phase == _EnrollmentUiPhase.takeComplete) {
      return null;
    }

    if (_phase == _EnrollmentUiPhase.recording) {
      return _compactButton(
        context: context,
        label: 'Stop',
        onPressed: _onStopPressed,
        filled: false,
      );
    }

    return _compactButton(
      context: context,
      label: _startButtonLabel,
      onPressed: _onStartPressed,
      filled: true,
    );
  }

  String get _startButtonLabel {
    if (_phase == _EnrollmentUiPhase.fail) {
      return 'Retry';
    }
    if (_needsStrengtheningTake) {
      return 'Continue';
    }
    if (_completedTakes.isEmpty) {
      return 'Continue';
    }
    return 'Continue';
  }

  Widget _buildDots(BuildContext context) {
    final count = _takeTotal.clamp(
      SpeakerIdConstants.enrollmentTakeCountMin,
      SpeakerIdConstants.enrollmentTakeCountMax,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 1; i <= count; i++) ...[
          if (i > 1) const SizedBox(width: 6),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= _completedTakes.length
                  ? AppColors.primary
                  : (i == _currentTakeNumber &&
                        _phase != _EnrollmentUiPhase.success)
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : AppColors.textSecondary(context).withValues(alpha: 0.35),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // The tutorial spotlight's tap on this card presses Start (one tap, not
    // two). _onStartPressed itself refuses while a take is running.
    ref.listen<int>(speakerEnrollStartRequestProvider, (previous, next) {
      if (previous != next) {
        unawaited(_onStartPressed());
      }
    });
    final footer = _buildFooter(context);
    final meterComplete =
        _phase == _EnrollmentUiPhase.takeComplete ||
        _phase == _EnrollmentUiPhase.success;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Set up your voice',
          textAlign: TextAlign.center,
          style: BluetoothTheme.stepTitle(context),
        ),
        const SizedBox(height: 6),
        Text(
          _stepLabel,
          textAlign: TextAlign.center,
          style: BluetoothTheme.deviceMeta(context),
        ),
        const SizedBox(height: 16),
        Center(
          child: ValueListenableBuilder<int>(
            valueListenable: _meterTick,
            builder: (context, _, _) => SpeakerEnrollmentLevelMeter(
              voiceLevel: _phase == _EnrollmentUiPhase.recording
                  ? _voiceLevel
                  : 0.0,
              complete: meterComplete,
              errorTint: _phase == _EnrollmentUiPhase.fail,
              promptToSpeak: _awaitingSpeech && !meterComplete,
              diameter: 112,
            ),
          ),
        ),
        if (_phase == _EnrollmentUiPhase.recording &&
            !_micStarting &&
            !_awaitingSpeech) ...[
          const SizedBox(height: 10),
          ValueListenableBuilder<int>(
            valueListenable: _meterTick,
            builder: (context, _, _) => Text(
              '${(_recordProgress * 100).round()}%',
              textAlign: TextAlign.center,
              style: BluetoothTheme.progressLabel(
                context,
              ).copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (_phase == _EnrollmentUiPhase.success)
          Text(
            'Voice profile saved',
            textAlign: TextAlign.center,
            style: BluetoothTheme.stepBody(context)
                .copyWith(color: AppColors.textSecondary(context)),
          )
        else ...[
          Text(
            'Say',
            textAlign: TextAlign.center,
            style: BluetoothTheme.deviceMeta(context),
          ),
          const SizedBox(height: 4),
          Text(
            '"$_currentPhrase"',
            textAlign: TextAlign.center,
            style: BluetoothTheme.stepBody(context).copyWith(
              color: AppColors.textPrimary(context),
              fontWeight: FontWeight.w700,
            ),
          ),
          if (_recordingCueLine != null) ...[
            const SizedBox(height: 6),
            Text(
              _recordingCueLine!,
              textAlign: TextAlign.center,
              style: AppTypography.caption(context).copyWith(
                color: AppColors.textSecondary(context),
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
          ],
        ],
        if (_statusLine != null && _statusLine!.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildStatusLine(context),
        ],
        const SizedBox(height: 12),
        _buildDots(context),
        const SizedBox(height: 12),
        SizedBox(
          height: HaloSetupUi.compactFooterSlotHeight,
          child: footer ?? const SizedBox.shrink(),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxHeight.isFinite) {
            return SingleChildScrollView(child: body);
          }
          return body;
        },
      ),
    );
  }
}
