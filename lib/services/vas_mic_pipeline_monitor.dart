import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/bytes_to_wav.dart';
import 'package:noa/core/utils/save_file_directory.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/library/widgets/mic_pipeline_rms_graph.dart';

/// Dev-only mic pipeline monitor (level + VAD + WW), aec_compare-style.
///
/// Off by default — no VAS overhead until enabled in Developer Tools.
class VasMicPipelineMonitorState {
  const VasMicPipelineMonitorState({
    this.monitorEnabled = false,
    this.recordingEnabled = false,
    this.micPathLabel = '—',
    this.aecPathLabel = '—',
    this.lastLevel = 0.0,
    this.lastDc = 0.0,
    this.lastVad = 0.0,
    this.lastWw = 0.0,
    this.ttsActive = false,
    this.totalCapturedSec = 0.0,
    this.ttsSegmentCount = 0,
    this.ttsLevelMin = 0.0,
    this.ttsLevelMax = 0.0,
    this.ttsLevelMean = 0.0,
    this.ttsLevelSampleCount = 0,
    this.adaptiveRmsBaseline,
    this.adaptiveRmsGate,
    this.bargeRejectSid = 0,
    this.bargeRejectRmsGate = 0,
    this.bargeRejectConfirmWipe = 0,
    this.bargeRejectTtsGuard = 0,
    this.bargeStops = 0,
  });

  final bool monitorEnabled;
  final bool recordingEnabled;
  final String micPathLabel;

  /// Firmware vs TheStage path label for RMS-floor A/B.
  final String aecPathLabel;
  final double lastLevel;

  /// Chunk mean (DC). Large |DC| (~0.2) looks like a flat Level floor.
  final double lastDc;
  final double lastVad;
  final double lastWw;
  final bool ttsActive;
  final double totalCapturedSec;
  final int ttsSegmentCount;

  /// Min/max/mean Level while TTS was active (current capture session).
  final double ttsLevelMin;
  final double ttsLevelMax;
  final double ttsLevelMean;
  final int ttsLevelSampleCount;

  /// Adaptive RMS leak EMA (null = cold / feature OFF / not publishing).
  final double? adaptiveRmsBaseline;

  /// Effective adaptive (or static) gate last observed during TTS.
  final double? adaptiveRmsGate;

  /// Dev Tools barge reject counters (session while monitor enabled).
  final int bargeRejectSid;
  final int bargeRejectRmsGate;
  final int bargeRejectConfirmWipe;
  final int bargeRejectTtsGuard;

  /// Barge-ins that stopped Noa's reply (session while monitor enabled).
  final int bargeStops;

  bool get hasBargeRejectStats =>
      bargeRejectSid +
          bargeRejectRmsGate +
          bargeRejectConfirmWipe +
          bargeRejectTtsGuard >
      0;

  bool get hasCapture => totalCapturedSec > 0;

  bool get hasTtsLevelStats => ttsLevelSampleCount > 0;

  VasMicPipelineMonitorState copyWith({
    bool? monitorEnabled,
    bool? recordingEnabled,
    String? micPathLabel,
    String? aecPathLabel,
    double? lastLevel,
    double? lastDc,
    double? lastVad,
    double? lastWw,
    bool? ttsActive,
    double? totalCapturedSec,
    int? ttsSegmentCount,
    double? ttsLevelMin,
    double? ttsLevelMax,
    double? ttsLevelMean,
    int? ttsLevelSampleCount,
    double? adaptiveRmsBaseline,
    double? adaptiveRmsGate,
    int? bargeRejectSid,
    int? bargeRejectRmsGate,
    int? bargeRejectConfirmWipe,
    int? bargeRejectTtsGuard,
    int? bargeStops,
    bool clearAdaptiveRms = false,
    bool clearBargeRejects = false,
  }) {
    return VasMicPipelineMonitorState(
      monitorEnabled: monitorEnabled ?? this.monitorEnabled,
      recordingEnabled: recordingEnabled ?? this.recordingEnabled,
      micPathLabel: micPathLabel ?? this.micPathLabel,
      aecPathLabel: aecPathLabel ?? this.aecPathLabel,
      lastLevel: lastLevel ?? this.lastLevel,
      lastDc: lastDc ?? this.lastDc,
      lastVad: lastVad ?? this.lastVad,
      lastWw: lastWw ?? this.lastWw,
      ttsActive: ttsActive ?? this.ttsActive,
      totalCapturedSec: totalCapturedSec ?? this.totalCapturedSec,
      ttsSegmentCount: ttsSegmentCount ?? this.ttsSegmentCount,
      ttsLevelMin: ttsLevelMin ?? this.ttsLevelMin,
      ttsLevelMax: ttsLevelMax ?? this.ttsLevelMax,
      ttsLevelMean: ttsLevelMean ?? this.ttsLevelMean,
      ttsLevelSampleCount: ttsLevelSampleCount ?? this.ttsLevelSampleCount,
      adaptiveRmsBaseline: clearAdaptiveRms
          ? null
          : (adaptiveRmsBaseline ?? this.adaptiveRmsBaseline),
      adaptiveRmsGate: clearAdaptiveRms
          ? null
          : (adaptiveRmsGate ?? this.adaptiveRmsGate),
      bargeRejectSid: clearBargeRejects
          ? 0
          : (bargeRejectSid ?? this.bargeRejectSid),
      bargeRejectRmsGate: clearBargeRejects
          ? 0
          : (bargeRejectRmsGate ?? this.bargeRejectRmsGate),
      bargeRejectConfirmWipe: clearBargeRejects
          ? 0
          : (bargeRejectConfirmWipe ?? this.bargeRejectConfirmWipe),
      bargeRejectTtsGuard: clearBargeRejects
          ? 0
          : (bargeRejectTtsGuard ?? this.bargeRejectTtsGuard),
      bargeStops: clearBargeRejects ? 0 : (bargeStops ?? this.bargeStops),
    );
  }
}

class VasMicPipelineFrameContext {
  const VasMicPipelineFrameContext({
    required this.micPathLabel,
    required this.ttsActive,
    this.aecPathLabel = '—',
  });

  final String micPathLabel;
  final bool ttsActive;
  final String aecPathLabel;
}

class VasMicPipelineMonitor extends Notifier<VasMicPipelineMonitorState> {
  static const int sampleRateHz = 16000;
  static const int maxSessionBytes = sampleRateHz * 2 * 600;

  /// Keep recording briefly after TTS stops to catch echo tail in the mic path.
  static const int ttsLeakTailMs = 500;

  final MicPipelineRmsGraphController graphController =
      MicPipelineRmsGraphController();
  final BytesBuilder _capture = BytesBuilder(copy: true);

  bool _monitorEnabled = false;
  bool _recordingEnabled = false;
  bool _wasTtsActive = false;
  int _tailBytesRemaining = 0;
  int _segmentCount = 0;
  double _lastVad = 0.0;
  double _lastWw = 0.0;
  DateTime? _vadUpdatedAt;
  DateTime? _wwUpdatedAt;

  /// Hold last VAD/WW after inference so a wake peak is visible on the graph,
  /// then decay (hard-zero every publish made WW look broken / never topped out).
  static const int _probHoldMs = 450;
  static const double _probDecay = 0.72;

  double _ttsLevelMin = double.infinity;
  double _ttsLevelMax = 0.0;
  double _ttsLevelSum = 0.0;
  int _ttsLevelCount = 0;

  /// UI / graph publish throttle (audio arrives much faster than 10 Hz).
  static const int _uiPublishMinMs = 100;
  DateTime? _lastUiPublish;
  String _pendingMicLabel = '—';
  String _pendingAecLabel = '—';
  double _pendingLevel = 0.0;
  double _pendingDc = 0.0;
  bool _pendingTtsActive = false;

  @override
  VasMicPipelineMonitorState build() {
    _monitorEnabled = UserPrefs().vasMicPipelineMonitorEnabled;
    _recordingEnabled = UserPrefs().vasMicAnalyzerRecordingEnabled;
    return VasMicPipelineMonitorState(
      monitorEnabled: _monitorEnabled,
      recordingEnabled: _recordingEnabled,
    );
  }

  bool get isEnabled => _monitorEnabled;

  Future<void> setMonitorEnabled(bool value) async {
    _monitorEnabled = value;
    await UserPrefs().saveVasMicPipelineMonitorEnabled(value);
    if (!value) {
      // Graph off → also stop buffering (heavy path).
      if (_recordingEnabled) {
        await setRecordingEnabled(false);
      }
      clear();
    }
    state = state.copyWith(
      monitorEnabled: value,
      recordingEnabled: _recordingEnabled,
    );
  }

  Future<void> setRecordingEnabled(bool value) async {
    if (value && !_monitorEnabled) {
      // Buffer needs the live path; turn graph on without clearing prefs mid-flight.
      _monitorEnabled = true;
      await UserPrefs().saveVasMicPipelineMonitorEnabled(true);
    }
    _recordingEnabled = value;
    await UserPrefs().saveVasMicAnalyzerRecordingEnabled(value);
    if (!value) {
      _capture.clear();
      _wasTtsActive = false;
      _tailBytesRemaining = 0;
      _segmentCount = 0;
      _resetTtsLevelStats();
    }
    state = state.copyWith(
      monitorEnabled: _monitorEnabled,
      recordingEnabled: value,
      totalCapturedSec: 0,
      ttsSegmentCount: 0,
      ttsLevelMin: 0,
      ttsLevelMax: 0,
      ttsLevelMean: 0,
      ttsLevelSampleCount: 0,
    );
  }

  void onMicChunk(Uint8List pcm16Le, VasMicPipelineFrameContext ctx) {
    if (!_monitorEnabled) {
      return;
    }

    final metrics = _metricsFromPcm16(pcm16Le);
    final level = metrics.acRms;
    final dc = metrics.dc;

    if (ctx.ttsActive) {
      _accumulateTtsLevel(level);
    }

    if (_recordingEnabled) {
      if (ctx.ttsActive) {
        if (!_wasTtsActive) {
          _segmentCount++;
        }
        _wasTtsActive = true;
        _tailBytesRemaining = 0;
        _appendCapture(pcm16Le);
      } else if (_wasTtsActive) {
        _wasTtsActive = false;
        _tailBytesRemaining = _tailByteBudget();
        _appendCapture(pcm16Le);
      } else if (_tailBytesRemaining > 0) {
        _appendCapture(pcm16Le);
        _tailBytesRemaining -= pcm16Le.length;
        if (_tailBytesRemaining < 0) {
          _tailBytesRemaining = 0;
        }
      }
    } else {
      _wasTtsActive = false;
      _tailBytesRemaining = 0;
    }

    _pendingMicLabel = ctx.micPathLabel;
    _pendingAecLabel = ctx.aecPathLabel;
    _pendingLevel = level;
    _pendingDc = dc;
    _pendingTtsActive = ctx.ttsActive;
    _publishUiIfDue(force: false);
  }

  void noteAdaptiveRmsGate({required double? baseline, required double gate}) {
    if (!_monitorEnabled) {
      return;
    }
    state = state.copyWith(
      adaptiveRmsBaseline: baseline,
      adaptiveRmsGate: gate,
    );
  }

  int _bargeRejectSid = 0;
  int _bargeRejectRmsGate = 0;
  int _bargeRejectConfirmWipe = 0;
  int _bargeRejectTtsGuard = 0;

  DateTime? _lastTtsGuardRejectAt;

  void noteBargeReject(String reason) {
    if (!_monitorEnabled) {
      return;
    }
    // TTS guard hits every VAD frame — count at most ~5 Hz.
    if (reason == 'tts_guard') {
      final now = DateTime.now();
      final last = _lastTtsGuardRejectAt;
      if (last != null && now.difference(last).inMilliseconds < 200) {
        return;
      }
      _lastTtsGuardRejectAt = now;
      _bargeRejectTtsGuard++;
    } else if (reason.startsWith('sid')) {
      _bargeRejectSid++;
      if (reason == 'sid_rms') {
        _bargeRejectRmsGate++;
      }
    } else if (reason == 'rms_gate') {
      _bargeRejectRmsGate++;
    } else if (reason == 'confirm_wipe') {
      _bargeRejectConfirmWipe++;
    } else {
      return;
    }
    state = state.copyWith(
      bargeRejectSid: _bargeRejectSid,
      bargeRejectRmsGate: _bargeRejectRmsGate,
      bargeRejectConfirmWipe: _bargeRejectConfirmWipe,
      bargeRejectTtsGuard: _bargeRejectTtsGuard,
    );
  }

  int _bargeStops = 0;

  /// A barge-in stopped Noa's reply (hard stop or stop-then-verify).
  void noteBargeStop() {
    if (!_monitorEnabled) {
      return;
    }
    _bargeStops++;
    state = state.copyWith(bargeStops: _bargeStops);
  }

  void noteVad(double prob) {
    if (!_monitorEnabled) {
      return;
    }
    _lastVad = prob.clamp(0.0, 1.0);
    _vadUpdatedAt = DateTime.now();
  }

  void noteWakeWord(double prob) {
    if (!_monitorEnabled) {
      return;
    }
    _lastWw = prob.clamp(0.0, 1.0);
    _wwUpdatedAt = DateTime.now();
    // Land peaks immediately — mic-chunk throttle alone can miss a short WW crest.
    if (_lastWw >= 0.25) {
      _publishUiIfDue(force: true);
    }
  }

  double _heldOrDecayedProb({
    required double value,
    required DateTime? updatedAt,
    required DateTime now,
    required void Function(double) store,
  }) {
    if (updatedAt != null &&
        now.difference(updatedAt).inMilliseconds <= _probHoldMs) {
      return value;
    }
    final next = value < 0.02 ? 0.0 : value * _probDecay;
    store(next);
    return next;
  }

  void _publishUiIfDue({required bool force}) {
    final now = DateTime.now();
    final last = _lastUiPublish;
    if (!force &&
        last != null &&
        now.difference(last).inMilliseconds < _uiPublishMinMs) {
      return;
    }
    _lastUiPublish = now;
    final vadOut = _heldOrDecayedProb(
      value: _lastVad,
      updatedAt: _vadUpdatedAt,
      now: now,
      store: (v) {
        _lastVad = v;
        if (v == 0.0) {
          _vadUpdatedAt = null;
        }
      },
    );
    final wwOut = _heldOrDecayedProb(
      value: _lastWw,
      updatedAt: _wwUpdatedAt,
      now: now,
      store: (v) {
        _lastWw = v;
        if (v == 0.0) {
          _wwUpdatedAt = null;
        }
      },
    );
    graphController.add(_pendingLevel, vadOut, wwOut);
    state = state.copyWith(
      micPathLabel: _pendingMicLabel,
      aecPathLabel: _pendingAecLabel,
      lastLevel: _pendingLevel,
      lastDc: _pendingDc,
      lastVad: vadOut,
      lastWw: wwOut,
      ttsActive: _pendingTtsActive,
      recordingEnabled: _recordingEnabled,
      totalCapturedSec: _recordingEnabled
          ? _capture.length / (sampleRateHz * 2)
          : 0,
      ttsSegmentCount: _recordingEnabled ? _segmentCount : 0,
      ttsLevelMin: _ttsLevelCount == 0 ? 0.0 : _ttsLevelMin,
      ttsLevelMax: _ttsLevelCount == 0 ? 0.0 : _ttsLevelMax,
      ttsLevelMean: _ttsLevelCount == 0 ? 0.0 : _ttsLevelSum / _ttsLevelCount,
      ttsLevelSampleCount: _ttsLevelCount,
    );
  }

  void clear() {
    _bargeRejectSid = 0;
    _bargeRejectRmsGate = 0;
    _bargeRejectConfirmWipe = 0;
    _bargeRejectTtsGuard = 0;
    _bargeStops = 0;
    _lastTtsGuardRejectAt = null;
    _capture.clear();
    _wasTtsActive = false;
    _tailBytesRemaining = 0;
    _segmentCount = 0;
    _lastVad = 0.0;
    _lastWw = 0.0;
    _vadUpdatedAt = null;
    _wwUpdatedAt = null;
    _lastUiPublish = null;
    _pendingLevel = 0.0;
    _pendingDc = 0.0;
    _pendingTtsActive = false;
    _resetTtsLevelStats();
    graphController.clear();
    state = VasMicPipelineMonitorState(
      monitorEnabled: _monitorEnabled,
      recordingEnabled: _recordingEnabled,
    );
  }

  Future<String?> exportWav() async {
    final pcm = _capture.toBytes();
    if (pcm.isEmpty) {
      return null;
    }

    final wav = bytesToWav(pcm, 16, sampleRateHz);
    final dir = await SaveFileDirectory.resolve('documents');
    final name =
        'noa-tts-leak-${DateTime.now().toIso8601String().replaceAll(':', '-')}.wav';
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(wav, flush: true);
    return file.path;
  }

  /// Echo level while Noa spoke and barge-in counts, for the AEC A/B report.
  String aecTestSummary() {
    final lines = <String>[];
    if (_ttsLevelCount == 0) {
      lines.add('Echo during replies: no samples yet');
    } else {
      final mean = _ttsLevelSum / _ttsLevelCount;
      lines.add(
        'Echo during replies (mic RMS): '
        'min ${_dbfs(_ttsLevelMin)} / mean ${_dbfs(mean)} / '
        'max ${_dbfs(_ttsLevelMax)} dBFS, n=$_ttsLevelCount',
      );
    }
    lines.add(
      'Barge-ins: stopped Noa $_bargeStops; rejected '
      'speaker check $_bargeRejectSid, level gate $_bargeRejectRmsGate, '
      'confirm wipe $_bargeRejectConfirmWipe, TTS guard $_bargeRejectTtsGuard',
    );
    return lines.join('\n');
  }

  static String _dbfs(double rms) {
    if (rms <= 0) {
      return '-inf';
    }
    return (20 * math.log(rms) / math.ln10).toStringAsFixed(1);
  }

  void _accumulateTtsLevel(double level) {
    if (level < _ttsLevelMin) {
      _ttsLevelMin = level;
    }
    if (level > _ttsLevelMax) {
      _ttsLevelMax = level;
    }
    _ttsLevelSum += level;
    _ttsLevelCount++;
  }

  void _resetTtsLevelStats() {
    _ttsLevelMin = double.infinity;
    _ttsLevelMax = 0.0;
    _ttsLevelSum = 0.0;
    _ttsLevelCount = 0;
  }

  void _appendCapture(Uint8List chunk) {
    _capture.add(chunk);
    // Avoid toBytes() on every chunk — only trim when over the session cap.
    if (_capture.length <= maxSessionBytes) {
      return;
    }
    final bytes = _capture.toBytes();
    _capture.clear();
    _capture.add(bytes.sublist(bytes.length - maxSessionBytes));
  }

  int _tailByteBudget() {
    return (sampleRateHz * ttsLeakTailMs ~/ 1000) * 2;
  }

  static ({double acRms, double dc}) _metricsFromPcm16(Uint8List bytes) {
    final count = bytes.lengthInBytes ~/ 2;
    if (count == 0) {
      return (acRms: 0.0, dc: 0.0);
    }
    final view = ByteData.sublistView(bytes, 0, count * 2);
    var sum = 0.0;
    for (var i = 0; i < count; i++) {
      sum += view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    final dc = sum / count;
    var sumSq = 0.0;
    for (var i = 0; i < count; i++) {
      final d = view.getInt16(i * 2, Endian.little) / 32768.0 - dc;
      sumSq += d * d;
    }
    return (acRms: math.sqrt(sumSq / count), dc: dc);
  }
}

final vasMicPipelineMonitorProvider =
    NotifierProvider<VasMicPipelineMonitor, VasMicPipelineMonitorState>(
      VasMicPipelineMonitor.new,
    );
