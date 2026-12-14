// Developer Tools only (debug and dev-flavour builds): wake word test.

import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/audio/lc3/lc3_decoder_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/mic_pipeline_rms_graph.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

enum WwTestMicSource { phone, halo }

/// Dev Tools VAD + wake-word probe using production model slots @ 16 kHz.
///
/// Halo idle fire policy 0.5 × 3; phone 0.6 × 4 — same helpers as
/// [VoiceActivityService].
class WakeWordTestWidget extends ConsumerStatefulWidget {
  const WakeWordTestWidget({super.key});

  @override
  ConsumerState<WakeWordTestWidget> createState() => _WakeWordTestWidgetState();
}

class _WakeWordTestWidgetState extends ConsumerState<WakeWordTestWidget> {
  static final _log = Logger('WakeWordTest');

  static const _vadModel = ModelConstants.vadModelName;
  static const _wwModel = ModelConstants.wakeWordModelName;

  static const int _vadChunk = 512;
  static const int _wwChunk = 1280; // ~80 ms @ 16 kHz
  static const int _maxRecent = 32000;

  /// Off by default — mounting the full probe watches models + mic graphs.
  bool _panelEnabled = false;

  WwTestMicSource _micSource = WwTestMicSource.halo;

  bool _isRunning = false;
  bool _isBooting = false;
  bool _holdingPipeline = false;

  String _status = 'Idle';
  double _lastVadProb = 0.0;
  double _lastWwProb = 0.0;
  int _inferErrors = 0;

  int _attemptCount = 0;
  int _hitCount = 0;
  int _missCount = 0;
  final List<String> _logLines = [];

  PhoneMicService? _phoneMic;
  StreamSubscription? _audioSub;
  StreamSubscription? _lc3Sub;

  final List<double> _vadBuffer = [];
  final List<double> _wwBuffer = [];
  final List<double> _recentAudio = [];

  int _speechFrameCount = 0;
  int _silenceFrameCount = 0;
  int _wwConsecutive = 0;
  int _wwChunksThisAttempt = 0;
  double _wwPeakThisAttempt = 0.0;
  bool _vadNeedsReset = true;
  bool _wwNeedsReset = false;
  bool _inWakeWordMode = false;
  bool _attemptOpen = false;
  DateTime? _wwStartedAt;
  DateTime? _attemptStartedAt;
  bool _processing = false;

  final _graph = MicPipelineRmsGraphController();

  bool get _glasslessPhone => _micSource == WwTestMicSource.phone;

  double get _wwThreshold =>
      PipelineConfig.wwProbThresholdForSession(glasslessPhone: _glasslessPhone);

  int get _wwConsecutiveNeeded =>
      PipelineConfig.wwConsecutiveChunksToFireForSession(
        glasslessPhone: _glasslessPhone,
      );

  String get _policyLabel =>
      '${_wwThreshold.toStringAsFixed(1)}×$_wwConsecutiveNeeded';

  @override
  void dispose() {
    unawaited(_stop());
    _graph.dispose();
    super.dispose();
  }

  bool _canStart({
    required bool sessionReady,
    required bool vadReady,
    required bool wwReady,
    required bool glassless,
    required bool haloConnected,
  }) {
    if (_isRunning || _isBooting) {
      return false;
    }
    if (!sessionReady || !vadReady || !wwReady) {
      return false;
    }
    if (_micSource == WwTestMicSource.halo) {
      return !glassless && haloConnected;
    }
    return glassless;
  }

  String _blockedReason({
    required NoaSessionReadiness session,
    required bool vadReady,
    required bool wwReady,
    required bool glassless,
    required bool haloConnected,
  }) {
    if (!session.isSessionReady) {
      return 'Wait until NOA is ready (${session.fullLabel})';
    }
    if (!vadReady || !wwReady) {
      return 'VAD / Wake Word models not ready';
    }
    if (_micSource == WwTestMicSource.halo) {
      if (glassless) {
        return 'Switch to Halo mode to test glasses mic';
      }
      if (!haloConnected) {
        return 'Connect Halo first';
      }
    } else if (!glassless) {
      return 'Switch to Phone mode to test phone mic';
    }
    return '';
  }

  Future<void> _start({required bool canStart}) async {
    if (!canStart || _isRunning || _isBooting) {
      return;
    }

    setState(() {
      _isBooting = true;
      _status = 'Holding voice pipeline…';
      _logLines.clear();
      _attemptCount = 0;
      _hitCount = 0;
      _missCount = 0;
      _inferErrors = 0;
      _lastVadProb = 0.0;
      _lastWwProb = 0.0;
      _graph.clear();
    });

    try {
      final registry = ref.read(modelRegistryProvider.notifier);
      await registry.ensureReady(ModelId.vad);
      await registry.ensureReady(ModelId.wakeWord);

      ref.read(voiceActivityServiceProvider.notifier).suspendInference();
      _holdingPipeline = true;
      _resetRuntime();

      if (_micSource == WwTestMicSource.phone) {
        await ref.read(voiceActivityServiceProvider.notifier).stopGlassless();
        _phoneMic = PhoneMicService();
        final res = await _phoneMic!.startStreaming();
        if (res.stream == null) {
          throw Exception('Failed to start phone mic');
        }
        _audioSub = res.stream!.listen(_onAudioBytes);
      } else {
        final decoder = ref.read(lc3DecoderNotifierProvider.notifier);
        await decoder.ensureReady();
        final outStream = decoder.outputStream;
        if (outStream == null) {
          throw Exception('LC3 decoder not ready — Halo session must be live');
        }
        _lc3Sub = outStream.listen(_onAudioBytes);
      }

      setState(() {
        _isBooting = false;
        _isRunning = true;
        _status = 'Listening (VAD) · 16 kHz · $_policyLabel';
      });
      _log.info('WW test start mic=${_micSource.name} policy=$_policyLabel');
    } catch (e) {
      _log.severe('Failed to start WW test: $e');
      await _stopInternal();
      setState(() {
        _isBooting = false;
        _status = 'Error: $e';
      });
    }
  }

  Future<void> _stop() async {
    if (!_isRunning && !_isBooting && !_holdingPipeline) {
      return;
    }
    if (_attemptOpen) {
      _closeAttempt(outcome: 'STOPPED', hitProb: null);
    }
    await _reseedWwModel();
    setState(() {
      _isRunning = false;
      _status = 'Idle';
    });
    await _stopInternal();
  }

  Future<void> _stopInternal() async {
    await _audioSub?.cancel();
    _audioSub = null;
    await _lc3Sub?.cancel();
    _lc3Sub = null;

    if (_phoneMic != null) {
      await _phoneMic!.stop();
      _phoneMic!.dispose();
      _phoneMic = null;
    }

    if (_holdingPipeline) {
      _holdingPipeline = false;
      try {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .resumeInference(force: true);
      } catch (e) {
        _log.warning('[WW Test] resumeInference failed: $e');
      }
    }
  }

  Future<void> _reseedWwModel() async {
    try {
      final zeros = List<double>.filled(_wwChunk, 0.0);
      await QlipSdk.infer(
        modelName: _wwModel,
        inputJson: <String, dynamic>{
          'audio': qlipInferAudioInput(zeros),
          'reset_state': true,
        },
      );
    } catch (e) {
      _log.warning('[WW Test] reseed failed: $e');
    }
  }

  void _resetRuntime() {
    _vadBuffer.clear();
    _wwBuffer.clear();
    _recentAudio.clear();
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _wwConsecutive = 0;
    _wwChunksThisAttempt = 0;
    _wwPeakThisAttempt = 0.0;
    _vadNeedsReset = true;
    _wwNeedsReset = false;
    _inWakeWordMode = false;
    _attemptOpen = false;
    _wwStartedAt = null;
    _attemptStartedAt = null;
  }

  static String _fmtTime(DateTime t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}.'
        '${(t.millisecond ~/ 10).toString().padLeft(2, '0')}';
  }

  void _pushLog(String line) {
    _log.info(line);
    if (!mounted) {
      return;
    }
    setState(() {
      _logLines.insert(0, line);
      if (_logLines.length > 16) {
        _logLines.removeLast();
      }
    });
  }

  void _closeAttempt({required String outcome, required double? hitProb}) {
    if (!_attemptOpen || _attemptStartedAt == null) {
      return;
    }
    final ended = DateTime.now();
    final ms = ended.difference(_attemptStartedAt!).inMilliseconds;
    if (outcome == 'HIT') {
      _hitCount++;
    } else if (outcome != 'STOPPED') {
      _missCount++;
    }
    _attemptOpen = false;

    final hitPart = hitProb == null
        ? 'peak=${_wwPeakThisAttempt.toStringAsFixed(2)}'
        : 'hit=${hitProb.toStringAsFixed(2)} '
              'peak=${_wwPeakThisAttempt.toStringAsFixed(2)}';

    _pushLog(
      '#$_attemptCount $outcome · tried ${_fmtTime(_attemptStartedAt!)} → '
      '${_fmtTime(ended)} (${ms}ms) · chunks=$_wwChunksThisAttempt · $hitPart · '
      '${_micSource.name}/16kHz/$_policyLabel · '
      'session $_hitCount H / $_missCount M'
      '${_inferErrors > 0 ? ' · errs=$_inferErrors' : ''}',
    );
  }

  void _onAudioBytes(Uint8List bytes) {
    if (!_isRunning) {
      return;
    }
    final samples = VoiceActivityService.pcm16ToFloat(bytes);
    if (samples.isEmpty) {
      return;
    }

    _recentAudio.addAll(samples);
    if (_recentAudio.length > _maxRecent) {
      _recentAudio.removeRange(0, _recentAudio.length - _maxRecent);
    }

    _vadBuffer.addAll(samples);
    if (_inWakeWordMode) {
      _wwBuffer.addAll(samples);
    }

    unawaited(_processPipeline());
  }

  Future<void> _processPipeline() async {
    if (_processing) {
      return;
    }
    _processing = true;
    try {
      await _runVAD();
      if (_inWakeWordMode) {
        await _runWakeWord();
      }
    } finally {
      _processing = false;
    }
  }

  Future<void> _runVAD() async {
    while (_vadBuffer.length >= _vadChunk) {
      final chunk = _vadBuffer.sublist(0, _vadChunk);
      _vadBuffer.removeRange(0, _vadChunk);

      final inputJson = <String, dynamic>{'audio': qlipInferAudioInput(chunk)};
      if (_vadNeedsReset) {
        inputJson['reset_state'] = true;
        _vadNeedsReset = false;
      }

      double prob = 0.0;
      try {
        final result = await QlipSdk.infer(
          modelName: _vadModel,
          inputJson: inputJson,
        );
        prob = (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
      } catch (e) {
        _log.warning('[VAD] infer error: $e');
      }

      if (mounted) {
        setState(() => _lastVadProb = prob);
        _graph.add(_rms(chunk), prob, _lastWwProb);
      }

      final isSpeech = prob >= PipelineConfig.vadThreshold;

      if (_inWakeWordMode) {
        final isSilence = prob < PipelineConfig.vadNegThreshold;
        if (isSilence) {
          _silenceFrameCount++;
          if (_silenceFrameCount >= PipelineConfig.silenceFrames) {
            _transitionToVAD(missReason: 'MISS(silence)');
          }
        } else {
          _silenceFrameCount = 0;
        }
      } else {
        if (isSpeech) {
          _speechFrameCount++;
          if (_speechFrameCount >= PipelineConfig.vadOnsetFrames) {
            _transitionToWW();
          }
        } else {
          _speechFrameCount = 0;
        }
      }
    }
  }

  Future<void> _runWakeWord() async {
    if (_wwStartedAt != null &&
        DateTime.now().difference(_wwStartedAt!) >=
            const Duration(seconds: PipelineConfig.wwTimeoutSec)) {
      _transitionToVAD(missReason: 'MISS(timeout)');
      return;
    }

    while (_wwBuffer.length >= _wwChunk) {
      final raw = _wwBuffer.sublist(0, _wwChunk);
      _wwBuffer.removeRange(0, _wwChunk);

      final gained = Float32List(_wwChunk);
      for (var i = 0; i < raw.length; i++) {
        gained[i] = (raw[i] * PipelineConfig.wwSoftwareGain).clamp(-1.0, 1.0);
      }

      final inputJson = <String, dynamic>{
        'audio': qlipInferAudioInputFromFloat32(gained),
        if (_wwNeedsReset) 'reset_state': true,
      };

      try {
        final result = await QlipSdk.infer(
          modelName: _wwModel,
          inputJson: inputJson,
        );
        _wwNeedsReset = false;

        final prob =
            (result.firstOrNull?['probability'] as num?)?.toDouble() ?? 0.0;
        _wwChunksThisAttempt++;
        if (prob > _wwPeakThisAttempt) {
          _wwPeakThisAttempt = prob;
        }

        if (mounted) {
          setState(() => _lastWwProb = prob);
          _graph.add(0, _lastVadProb, prob);
        }

        if (prob >= _wwThreshold) {
          _wwConsecutive++;
          if (_wwConsecutive >= _wwConsecutiveNeeded) {
            _closeAttempt(outcome: 'HIT', hitProb: prob);
            _transitionToVAD(missReason: null);
            return;
          }
        } else {
          _wwConsecutive = 0;
        }
      } catch (e) {
        _inferErrors++;
        _wwNeedsReset = true;
        _log.warning('[WW] infer error: $e');
        if (mounted) {
          setState(() {});
        }
      }
    }
  }

  void _transitionToWW() {
    _inWakeWordMode = true;
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _wwConsecutive = 0;
    _wwChunksThisAttempt = 0;
    _wwPeakThisAttempt = 0.0;
    _wwStartedAt = DateTime.now();
    _attemptStartedAt = _wwStartedAt;
    _attemptCount++;
    _attemptOpen = true;
    _wwBuffer
      ..clear()
      ..addAll(_recentAudio);
    if (mounted) {
      setState(() {
        _status =
            'Listening (WW) · try #$_attemptCount · 16 kHz · $_policyLabel';
      });
    }
  }

  void _transitionToVAD({required String? missReason}) {
    if (_attemptOpen && missReason != null) {
      _closeAttempt(outcome: missReason, hitProb: null);
    }
    _inWakeWordMode = false;
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _wwConsecutive = 0;
    _vadNeedsReset = true;
    _wwStartedAt = null;
    _wwBuffer.clear();
    if (mounted) {
      setState(() {
        _status = 'Listening (VAD) · 16 kHz · $_policyLabel';
      });
    }
  }

  static double _rms(List<double> samples) {
    if (samples.isEmpty) {
      return 0;
    }
    var sum = 0.0;
    for (final s in samples) {
      sum += s * s;
    }
    return (sum / samples.length).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return BaseContainerWithHeader(
      title: 'Wake Word Test',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Enable probe UI (off by default — heavy)',
                style: LibraryDevPanelTheme.panelBody(context),
              ),
            ),
            Switch(
              value: _panelEnabled,
              onChanged: (v) async {
                if (!v && (_isRunning || _isBooting)) {
                  await _stop();
                }
                if (!mounted) {
                  return;
                }
                setState(() => _panelEnabled = v);
              },
              activeThumbColor: Colors.green,
            ),
          ],
        ),
        if (!_panelEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Turn on only when testing wake word. Keeps Dev Tools light.',
              style: LibraryDevPanelTheme.panelBody(
                context,
              ).copyWith(fontStyle: FontStyle.italic, color: Colors.grey[700]),
            ),
          )
        else
          _buildProbeBody(context),
      ],
    );
  }

  Widget _buildProbeBody(BuildContext context) {
    final session = ref.watch(noaSessionReadinessProvider);
    final vadReady = ref.watch(modelStatusProvider(ModelId.vad)).isReady;
    final wwReady = ref.watch(modelStatusProvider(ModelId.wakeWord)).isReady;
    final glassless = ref.watch(glasslessModeNotifierProvider);
    final haloConnected = ref.watch(connectedBluetoothDeviceProvider) != null;
    final canStart = _canStart(
      sessionReady: session.isSessionReady,
      vadReady: vadReady,
      wwReady: wwReady,
      glassless: glassless,
      haloConnected: haloConnected,
    );
    final blocked = canStart
        ? ''
        : _blockedReason(
            session: session,
            vadReady: vadReady,
            wwReady: wwReady,
            glassless: glassless,
            haloConnected: haloConnected,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Production WW @ 16 kHz / 1280. Halo fire policy matches app: '
          '0.5×3. Phone uses 0.6×4.',
          style: LibraryDevPanelTheme.panelBody(context),
        ),
        const SizedBox(height: 12),
        Text('Mic', style: LibraryDevPanelTheme.panelLabel(context)),
        const SizedBox(height: 6),
        SegmentedButton<WwTestMicSource>(
          segments: const [
            ButtonSegment(value: WwTestMicSource.halo, label: Text('Halo')),
            ButtonSegment(value: WwTestMicSource.phone, label: Text('Phone')),
          ],
          selected: {_micSource},
          onSelectionChanged: _isRunning || _isBooting
              ? null
              : (set) => setState(() => _micSource = set.first),
        ),
        const SizedBox(height: 8),
        Text(
          'Policy: $_policyLabel (same as live VAS for this mic)',
          style: LibraryDevPanelTheme.panelBody(context),
        ),
        if (blocked.isNotEmpty && !_isRunning) ...[
          const SizedBox(height: 8),
          Text(
            blocked,
            style: LibraryDevPanelTheme.panelBody(context)
                .copyWith(color: Colors.orange),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Status: $_status',
                style: LibraryDevPanelTheme.panelValue(context).copyWith(
                  color: _inWakeWordMode ? Colors.orange : Colors.blue,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: _isBooting
                  ? null
                  : (_isRunning
                        ? _stop
                        : (canStart ? () => _start(canStart: true) : null)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _isRunning
                    ? Colors.red.withValues(alpha: 0.2)
                    : Colors.green.withValues(alpha: 0.2),
                foregroundColor: _isRunning ? Colors.red : Colors.green,
              ),
              child: Text(_isBooting ? '…' : (_isRunning ? 'Stop' : 'Start')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Session: tried $_attemptCount · hits $_hitCount · '
          'misses $_missCount · infer errs $_inferErrors',
          style: LibraryDevPanelTheme.panelLabel(context),
        ),
        const SizedBox(height: 12),
        _MeterRow(
          label: 'VAD',
          value: _lastVadProb,
          active: _lastVadProb >= PipelineConfig.vadThreshold,
          activeColor: Colors.green,
        ),
        const SizedBox(height: 8),
        _MeterRow(
          label: 'WW',
          value: _lastWwProb,
          active: _lastWwProb >= _wwThreshold,
          activeColor: Colors.purpleAccent,
        ),
        if (_isRunning) ...[
          const SizedBox(height: 12),
          MicPipelineRmsGraph(controller: _graph, height: 120),
        ],
        if (_logLines.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Recent attempts',
            style: LibraryDevPanelTheme.panelLabel(context),
          ),
          const SizedBox(height: 4),
          ..._logLines.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                line,
                style: LibraryDevPanelTheme.panelBody(context).copyWith(
                  fontSize: 11,
                  height: 1.3,
                  color: line.contains(' HIT ')
                      ? Colors.green
                      : (line.contains('MISS') ? Colors.orange : null),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({
    required this.label,
    required this.value,
    required this.active,
    required this.activeColor,
  });

  final String label;
  final double value;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 36,
          child: Text(label, style: LibraryDevPanelTheme.panelBody(context)),
        ),
        Expanded(
          child: LinearProgressIndicator(
            value: value.clamp(0.0, 1.0),
            backgroundColor: Colors.grey[300],
            valueColor: AlwaysStoppedAnimation<Color>(
              active ? activeColor : Colors.grey,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Text(
            value.toStringAsFixed(2),
            style: LibraryDevPanelTheme.panelValue(context),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
