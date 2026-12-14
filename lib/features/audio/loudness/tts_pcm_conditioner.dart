import 'dart:math' as math;
import 'dart:typed_data';

import 'package:noa/features/audio/loudness/tts_loudness_params.dart';

/// Streaming TTS loudness chain for Halo LC3 downlink (16 kHz mono PCM16 LE).
///
/// HPF → compressor → fixed makeup → lookahead brick-wall limiter.
/// Stateful across chunks; call [reset] on speaker start / invalidate.
class TtsPcmConditioner {
  TtsPcmConditioner({
    this.sampleRateHz = TtsLoudnessParams.sampleRateHz,
    this.highPassHz = TtsLoudnessParams.highPassHz,
    this.compressorAttackMs = TtsLoudnessParams.compressorAttackMs,
    this.compressorReleaseMs = TtsLoudnessParams.compressorReleaseMs,
    this.compressorThresholdDb = TtsLoudnessParams.compressorThresholdDb,
    this.compressorRatio = TtsLoudnessParams.compressorRatio,
    this.makeupGainDb = TtsLoudnessParams.makeupGainDb,
    this.limiterCeilingDb = TtsLoudnessParams.limiterCeilingDb,
    this.limiterLookaheadMs = TtsLoudnessParams.limiterLookaheadMs,
  }) : assert(sampleRateHz > 0),
       assert(compressorRatio >= 1.0),
       _attackCoef = math.exp(
         -1.0 / math.max(1.0, (compressorAttackMs / 1000.0) * sampleRateHz),
       ),
       _releaseCoef = math.exp(
         -1.0 / math.max(1.0, (compressorReleaseMs / 1000.0) * sampleRateHz),
       ),
       _thresholdLin = _dbToLin(compressorThresholdDb),
       _makeupLin = _dbToLin(makeupGainDb),
       _ceilingLin = _dbToLin(limiterCeilingDb),
       _hpfCoef = math.exp(-2.0 * math.pi * highPassHz / sampleRateHz),
       _lookaheadSamples = math.max(
         1,
         (limiterLookaheadMs / 1000.0 * sampleRateHz).round(),
       ) {
    _delay = Float64List(_lookaheadSamples);
  }

  final int sampleRateHz;
  final double highPassHz;
  final double compressorAttackMs;
  final double compressorReleaseMs;
  final double compressorThresholdDb;
  final double compressorRatio;
  final double makeupGainDb;
  final double limiterCeilingDb;
  final double limiterLookaheadMs;

  final double _attackCoef;
  final double _releaseCoef;
  final double _thresholdLin;
  final double _makeupLin;
  final double _ceilingLin;
  final double _hpfCoef;
  final int _lookaheadSamples;

  // HPF state
  double _hpfX1 = 0.0;
  double _hpfY1 = 0.0;

  // Compressor envelope
  double _env = 0.0;

  // Lookahead delay ring + peak tracker
  late Float64List _delay;
  int _delayWrite = 0;
  int _delayFilled = 0;
  double _limiterGain = 1.0;

  /// Clears all filter / envelope / delay state.
  void reset() {
    _hpfX1 = 0.0;
    _hpfY1 = 0.0;
    _env = 0.0;
    _delayWrite = 0;
    _delayFilled = 0;
    _limiterGain = 1.0;
    _delay = Float64List(_lookaheadSamples);
  }

  /// Processes mono PCM16 LE in place of a new buffer; returns conditioned PCM.
  ///
  /// Odd trailing bytes are dropped. Empty input returns empty output.
  Uint8List process(Uint8List pcm16Le) {
    final sampleCount = pcm16Le.length ~/ 2;
    if (sampleCount == 0) {
      return Uint8List(0);
    }

    final inView = ByteData.sublistView(pcm16Le, 0, sampleCount * 2);
    final out = ByteData(sampleCount * 2);

    for (var i = 0; i < sampleCount; i++) {
      final x = inView.getInt16(i * 2, Endian.little) / 32768.0;
      final y = _processSample(x);
      final clamped = y.clamp(-1.0, 1.0);
      out.setInt16(
        i * 2,
        (clamped * 32767.0).round().clamp(-32768, 32767),
        Endian.little,
      );
    }

    return out.buffer.asUint8List();
  }

  double _processSample(double x) {
    final hp = _highPass(x);
    final compressed = _compress(hp);
    final boosted = compressed * _makeupLin;
    return _limit(boosted);
  }

  double _highPass(double x) {
    // First-order HPF: y[n] = α · (y[n-1] + x[n] − x[n-1])
    final y = _hpfCoef * (_hpfY1 + x - _hpfX1);
    _hpfX1 = x;
    _hpfY1 = y;
    return y;
  }

  double _compress(double x) {
    final absX = x.abs();
    final coef = absX > _env ? _attackCoef : _releaseCoef;
    _env = coef * _env + (1.0 - coef) * absX;

    var gain = 1.0;
    if (_env > _thresholdLin && _env > 1e-12) {
      final envDb = 20.0 * math.log(_env) / math.ln10;
      final outDb =
          compressorThresholdDb +
          (envDb - compressorThresholdDb) / compressorRatio;
      final gainDb = outDb - envDb;
      gain = _dbToLin(gainDb);
    }
    return x * gain;
  }

  double _limit(double x) {
    // Priming: fill the delay line before emitting (lookahead latency).
    if (_delayFilled < _lookaheadSamples) {
      _delay[_delayWrite] = x;
      _delayWrite = (_delayWrite + 1) % _lookaheadSamples;
      _delayFilled++;
      return 0.0;
    }

    // Read oldest *before* overwriting — write-then-read dropped sample 0.
    final delayed = _delay[_delayWrite];
    _delay[_delayWrite] = x;
    _delayWrite = (_delayWrite + 1) % _lookaheadSamples;

    // Peak over delayed + remaining window (incl. the sample just written).
    var peak = delayed.abs();
    for (var i = 0; i < _lookaheadSamples; i++) {
      final a = _delay[i].abs();
      if (a > peak) {
        peak = a;
      }
    }

    final needed = peak > 1e-12 ? (_ceilingLin / peak).clamp(0.0, 1.0) : 1.0;
    // Instant attack toward needed; gentle release so we do not pump.
    if (needed < _limiterGain) {
      _limiterGain = needed;
    } else {
      _limiterGain = 0.995 * _limiterGain + 0.005 * needed;
    }

    return delayed * _limiterGain;
  }

  static double _dbToLin(double db) => math.pow(10.0, db / 20.0).toDouble();
}
