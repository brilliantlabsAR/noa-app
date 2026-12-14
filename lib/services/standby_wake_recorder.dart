import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/bytes_to_wav.dart';
import 'package:noa/core/utils/save_file_directory.dart';

/// Dev-only timeline event for a single standby → AAD/tap wake cycle.
class StandbyWakeTimelineEvent {
  const StandbyWakeTimelineEvent({
    required this.at,
    required this.label,
    this.detail,
  });

  final DateTime at;
  final String label;
  final String? detail;
}

/// One standby wake capture — PCM that actually reached the Hey Noa WW model.
class StandbyWakeCapture {
  StandbyWakeCapture({required this.id, required this.standbyEnteredAt});

  final String id;
  final DateTime standbyEnteredAt;
  DateTime? aadWakeAcceptedAt;
  DateTime? wakeupSourceAt;
  DateTime? micRestartAt;
  DateTime? resumeAt;
  String wakeSource = 'unknown';
  int pendingPacketsAtResume = 0;
  int prewakeRecentSamples = 0;
  bool wasPrewake = false;
  bool micAlreadyLive = false;
  bool prewakeWwProbe = false;
  bool liveWwChunks = false;
  double? wwPeakProbability;
  double? wwThresholdUsed;
  bool? wwDetected;

  /// When the prewake snapshot was taken — used as the gap start time.
  DateTime? prewakeSnappedAt;
  DateTime? liveArmedAt;
  int warmupDiscardSamples = 0;
  int vadSuppressFrames = 0;

  final List<StandbyWakeTimelineEvent> events = [];
  final BytesBuilder _wwModelPcm = BytesBuilder(copy: false);
  final BytesBuilder _prewakeLc3Pcm = BytesBuilder(copy: false);

  static const int maxPcmBytes = 16000 * 2 * 30;
  static const int maxPrewakeLc3Bytes = 16000 * 2 * 5; // 5s cap

  void addEvent(String label, {String? detail, DateTime? at}) {
    events.add(
      StandbyWakeTimelineEvent(
        at: at ?? DateTime.now(),
        label: label,
        detail: detail,
      ),
    );
  }

  void appendWwModelPcm(Uint8List pcm16Le, {bool fromPrewakeProbe = false}) {
    if (pcm16Le.isEmpty) {
      return;
    }
    _appendLimited(_wwModelPcm, pcm16Le);
    if (fromPrewakeProbe) {
      prewakeWwProbe = true;
    } else {
      liveWwChunks = true;
    }
  }

  void _appendLimited(BytesBuilder builder, Uint8List chunk) {
    builder.add(chunk);
    final bytes = builder.toBytes();
    if (bytes.length > maxPcmBytes) {
      builder.clear();
      builder.add(bytes.sublist(bytes.length - maxPcmBytes));
    }
  }

  double get wwModelSec =>
      _wwModelPcm.length / (StandbyWakeRecorder.sampleRateHz * 2);

  double get prewakeLc3Sec =>
      _prewakeLc3Pcm.length / (StandbyWakeRecorder.sampleRateHz * 2);

  /// ms from prewake snapshot to live pipeline armed (includes probe inference
  /// time + decoder reset — the full period where "Hey Noa" audio was lost).
  int get gapMs {
    if (prewakeSnappedAt == null || liveArmedAt == null) {
      return 0;
    }
    return liveArmedAt!.difference(prewakeSnappedAt!).inMilliseconds;
  }

  /// ms of audio dropped from live stream by post-standby warmup discard.
  int get warmupDiscardMs =>
      (warmupDiscardSamples * 1000) ~/ StandbyWakeRecorder.sampleRateHz;

  /// ms of live audio where VAD onset was suppressed after standby wake.
  int get vadSuppressMs => vadSuppressFrames * 32;

  Uint8List wwModelPcm() => _wwModelPcm.toBytes();
  Uint8List prewakeLc3Pcm() => _prewakeLc3Pcm.toBytes();

  void appendPrewakeLc3Pcm(Uint8List pcm16Le) {
    if (pcm16Le.isEmpty) {
      return;
    }
    _prewakeLc3Pcm.add(pcm16Le);
    final bytes = _prewakeLc3Pcm.toBytes();
    if (bytes.length > maxPrewakeLc3Bytes) {
      _prewakeLc3Pcm.clear();
      _prewakeLc3Pcm.add(bytes.sublist(bytes.length - maxPrewakeLc3Bytes));
    }
  }

  String summaryLine() {
    final parts = <String>['wake=$wakeSource'];
    if (prewakeLc3Sec > 0) {
      parts.add('pre=${prewakeLc3Sec.toStringAsFixed(2)}s');
    }
    if (gapMs > 0) {
      parts.add('gap=${gapMs}ms');
    }
    if (wwModelSec > 0) {
      parts.add('ww=${wwModelSec.toStringAsFixed(2)}s');
    } else {
      parts.add('ww=none');
    }
    if (prewakeWwProbe) {
      parts.add('prewake-probe');
    }
    if (liveWwChunks) {
      parts.add('live-ww');
    }
    if (wwPeakProbability != null && wwThresholdUsed != null) {
      parts.add(
        'peak=${wwPeakProbability!.toStringAsFixed(3)}/'
        '${wwThresholdUsed!.toStringAsFixed(2)}',
      );
      if (wwDetected == true) {
        parts.add('WW-HIT');
      } else if (wwDetected == false) {
        parts.add('WW-MISS');
      }
    }
    return parts.join(' ');
  }
}

class StandbyWakeRecorderState {
  const StandbyWakeRecorderState({
    this.enabled = false,
    this.history = const [],
    this.active,
  });

  final bool enabled;
  final List<StandbyWakeCapture> history;
  final StandbyWakeCapture? active;

  StandbyWakeCapture? get latest => history.isNotEmpty ? history.first : active;

  StandbyWakeRecorderState copyWith({
    bool? enabled,
    List<StandbyWakeCapture>? history,
    StandbyWakeCapture? active,
    bool clearActive = false,
  }) {
    return StandbyWakeRecorderState(
      enabled: enabled ?? this.enabled,
      history: history ?? this.history,
      active: clearActive ? null : (active ?? this.active),
    );
  }
}

/// Records PCM fed to the Hey Noa wake-word model after standby wake (dev tools).
class StandbyWakeRecorder extends Notifier<StandbyWakeRecorderState> {
  static const int sampleRateHz = 16000;
  static const int maxHistory = 12;
  static const Duration postWakeCaptureWindow = Duration(seconds: 6);

  StandbyWakeCapture? _session;
  StandbyWakeCapture? _postWakeTarget;
  DateTime? _captureUntil;
  Timer? _captureTimer;

  @override
  StandbyWakeRecorderState build() {
    ref.onDispose(() {
      _captureTimer?.cancel();
    });
    return const StandbyWakeRecorderState();
  }

  void setEnabled(bool value) {
    if (!value) {
      _session = null;
      _postWakeTarget = null;
      _captureUntil = null;
      _captureTimer?.cancel();
      _captureTimer = null;
      state = state.copyWith(enabled: value, clearActive: true, history: []);
      return;
    }
    state = state.copyWith(enabled: value);
  }

  void clearHistory() {
    _session = null;
    _postWakeTarget = null;
    _captureUntil = null;
    _captureTimer?.cancel();
    _captureTimer = null;
    state = state.copyWith(clearActive: true, history: []);
  }

  void beginStandbySession() {
    if (!state.enabled) {
      return;
    }
    _session = StandbyWakeCapture(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      standbyEnteredAt: DateTime.now(),
    )..addEvent('Entering standby');
    _captureUntil = null;
    state = state.copyWith(active: _session);
  }

  void noteAadWakeAccepted(String detail) {
    if (!state.enabled || _session == null) {
      return;
    }
    _session!.aadWakeAcceptedAt ??= DateTime.now();
    _session!.addEvent('AAD wake accepted', detail: detail);
    state = state.copyWith(active: _session);
  }

  void noteWakeupSource(String source) {
    if (!state.enabled || _session == null) {
      return;
    }
    _session!.wakeupSourceAt = DateTime.now();
    _session!.wakeSource = source;
    _session!.addEvent('Wakeup source', detail: source);
    _armCaptureWindow();
    state = state.copyWith(active: _session);
  }

  void noteMicRestarted({required int attempts}) {
    if (!state.enabled || _session == null) {
      return;
    }
    _session!.micRestartAt = DateTime.now();
    _session!.addEvent('Mic restarted', detail: 'attempts=$attempts');
    _armCaptureWindow();
    state = state.copyWith(active: _session);
  }

  void notePrematureAadIgnored(String detail) {
    if (!state.enabled || _session == null) {
      return;
    }
    _session!.addEvent('Premature AAD ignored', detail: detail);
    state = state.copyWith(active: _session);
  }

  void _armCaptureWindow() {
    _captureUntil = DateTime.now().add(postWakeCaptureWindow);
  }

  bool get _shouldCaptureWwModel {
    if (!state.enabled) {
      return false;
    }
    if (_session != null &&
        (_session!.wakeupSourceAt != null ||
            _session!.aadWakeAcceptedAt != null ||
            _session!.micRestartAt != null)) {
      return true;
    }
    if (_postWakeTarget != null && _captureUntil != null) {
      return DateTime.now().isBefore(_captureUntil!);
    }
    return false;
  }

  /// PCM passed to [_scoreWakeWordOnAudio] (prewake probe or live WW buffer).
  void appendWwModelPcm(Uint8List pcm16Le, {bool fromPrewakeProbe = false}) {
    if (!_shouldCaptureWwModel) {
      return;
    }
    final target = _session ?? _postWakeTarget;
    if (target == null) {
      return;
    }
    target.appendWwModelPcm(pcm16Le, fromPrewakeProbe: fromPrewakeProbe);
    state = state.copyWith(
      active: _session,
      history: List<StandbyWakeCapture>.from(state.history),
    );
  }

  /// Raw prewake LC3 PCM before WW chunking — fills the gap before live audio.
  void notePrewakeLc3Pcm(Uint8List pcm16Le) {
    if (!state.enabled || _session == null || pcm16Le.isEmpty) {
      return;
    }
    _session!.appendPrewakeLc3Pcm(pcm16Le);
    // Stamp the snapshot time — this is the start of the gap timeline.
    _session!.prewakeSnappedAt ??= DateTime.now();
    state = state.copyWith(active: _session);
  }

  void noteLiveArmed({
    required int warmupDiscardSamples,
    required int vadSuppressFrames,
  }) {
    if (!state.enabled) {
      return;
    }
    final target = _session ?? _postWakeTarget;
    if (target == null) {
      return;
    }
    target.liveArmedAt = DateTime.now();
    target.warmupDiscardSamples = warmupDiscardSamples;
    target.vadSuppressFrames = vadSuppressFrames;
    state = state.copyWith(
      active: _session,
      history: List<StandbyWakeCapture>.from(state.history),
    );
  }

  void noteWwWindowResult({
    required double peakProbability,
    required double threshold,
    required bool detected,
  }) {
    if (!state.enabled) {
      return;
    }
    final target = _session ?? _postWakeTarget;
    if (target == null) {
      return;
    }
    target.wwPeakProbability = peakProbability;
    target.wwThresholdUsed = threshold;
    target.wwDetected = detected;
    target.addEvent(
      detected ? 'WW detected' : 'WW missed',
      detail:
          'peak=${peakProbability.toStringAsFixed(3)} '
          'threshold=${threshold.toStringAsFixed(2)}',
    );
    state = state.copyWith(
      active: _session,
      history: List<StandbyWakeCapture>.from(state.history),
    );
  }

  void finalizeWake({
    required int pendingPacketsAtResume,
    required int prewakeRecentSamples,
    required bool wasPrewake,
    required bool deviceMicAlreadyLive,
  }) {
    if (!state.enabled || _session == null) {
      return;
    }
    final cap = _session!;
    cap.resumeAt = DateTime.now();
    cap.pendingPacketsAtResume = pendingPacketsAtResume;
    cap.prewakeRecentSamples = prewakeRecentSamples;
    cap.wasPrewake = wasPrewake;
    cap.micAlreadyLive = deviceMicAlreadyLive;
    cap.addEvent(
      'VAS resume',
      detail:
          'pending=$pendingPacketsAtResume '
          'prewakeRecent=$prewakeRecentSamples '
          'prewake=$wasPrewake micLive=$deviceMicAlreadyLive',
    );

    final nextHistory = [cap, ...state.history];
    while (nextHistory.length > maxHistory) {
      nextHistory.removeLast();
    }
    _session = null;
    _postWakeTarget = cap;
    _captureUntil = DateTime.now().add(postWakeCaptureWindow);
    _captureTimer?.cancel();
    _captureTimer = Timer(postWakeCaptureWindow, () {
      _postWakeTarget = null;
      _captureUntil = null;
      state = state.copyWith(
        history: List<StandbyWakeCapture>.from(state.history),
      );
    });
    state = state.copyWith(history: nextHistory, clearActive: true);
  }

  void cancelStandbySession() {
    _session = null;
    _postWakeTarget = null;
    _captureUntil = null;
    _captureTimer?.cancel();
    _captureTimer = null;
    state = state.copyWith(clearActive: true);
  }

  Future<String?> exportWwModelWav(StandbyWakeCapture capture) async {
    final pcm = capture.wwModelPcm();
    if (pcm.isEmpty) {
      return null;
    }
    return _writeWav(pcm, 'standby-wake-ww-${capture.id}.wav');
  }

  Future<String?> exportPrewakeLc3Wav(StandbyWakeCapture capture) async {
    final pcm = capture.prewakeLc3Pcm();
    if (pcm.isEmpty) {
      return null;
    }
    return _writeWav(pcm, 'standby-prewake-lc3-${capture.id}.wav');
  }

  Future<String?> _writeWav(Uint8List pcm, String filename) async {
    final wav = bytesToWav(pcm, 16, sampleRateHz);
    final dir = await SaveFileDirectory.resolve('documents');
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(wav, flush: true);
    return file.path;
  }

  static Uint8List floatSamplesToPcm16(List<double> samples) {
    final out = ByteData(samples.length * 2);
    for (var i = 0; i < samples.length; i++) {
      final clipped = samples[i].clamp(-1.0, 1.0);
      out.setInt16(i * 2, (clipped * 32767).round(), Endian.little);
    }
    return out.buffer.asUint8List();
  }

  static double rmsFromPcm16(Uint8List bytes) {
    final count = bytes.lengthInBytes ~/ 2;
    if (count == 0) {
      return 0;
    }
    final view = ByteData.sublistView(bytes, 0, count * 2);
    var sumSq = 0.0;
    for (var i = 0; i < count; i++) {
      final s = view.getInt16(i * 2, Endian.little) / 32768.0;
      sumSq += s * s;
    }
    return math.sqrt(sumSq / count);
  }
}

final standbyWakeRecorderProvider =
    NotifierProvider<StandbyWakeRecorder, StandbyWakeRecorderState>(
      StandbyWakeRecorder.new,
    );
