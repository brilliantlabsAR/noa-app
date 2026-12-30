import 'dart:math' as math;
import 'dart:typed_data';

/// Finds which of a cloud note's speakers is the enrolled user.
///
/// The agent only numbers the voices; the voiceprint never leaves the phone.
/// So the phone keeps the note's recent audio, cuts out each finished line by
/// its times and scores it against the voiceprint.
class CloudNoteOwnerVoice {
  CloudNoteOwnerVoice({required this.score, required this.threshold});

  /// Cosine of a clip against the voiceprint; null when it cannot be scored
  /// (nobody enrolled, or the voice model is not ready).
  final Future<double?> Function(List<double> clip) score;

  /// Lowest cosine that counts as the user.
  final double threshold;

  static const int _samplesPerMs = 16;

  /// The voice model reads 2 s.
  static const int clipSamples = 32000;

  /// Clips scored per voice; more would not change a clear answer.
  static const int maxClips = 3;

  /// Shorter lines ("Yeah.") are mostly the edges of someone else's speech.
  static const int _minLineMs = 500;

  /// Lines arrive a second or two after the words, so a minute is plenty.
  static const int _ringSamples = 60 * 16000;

  /// Null until the agent sends words: other notes need no audio kept.
  Float32List? _ring;
  int _total = 0;
  int _clockZero = 0;

  final Map<int, List<double>> _pending = {};
  final Map<int, List<double>> _scores = {};
  Future<void> _work = Future<void>.value();

  /// Bumped by [startClock]; a clip cut before it must not name a voice after.
  int _generation = 0;

  /// The speaker who is the user, once a clip matched.
  int? get owner => _owner;
  int? _owner;

  void addSamples(List<double> samples) {
    final ring = _ring;
    if (ring == null) {
      return;
    }
    for (final sample in samples) {
      ring[_total % _ringSamples] = sample;
      _total++;
    }
  }

  /// The agent starts hearing the note now: its line times count from here.
  void startClock() {
    _ring ??= Float32List(_ringSamples);
    _clockZero = _total;
    _generation++;
    _owner = null;
    _pending.clear();
    _scores.clear();
  }

  /// No more lines are coming for this note.
  void stop() {
    _ring = null;
  }

  /// Scores a finished line. Completes with [owner], new or unchanged.
  Future<int?> addLine(int speaker, int startMs, int endMs) {
    if (endMs - startMs < _minLineMs ||
        (_scores[speaker]?.length ?? 0) >= maxClips) {
      return Future<int?>.value(_owner);
    }
    final clip = _cut(startMs, endMs);
    final generation = _generation;
    final result = _work.then((_) => _score(speaker, clip, generation));
    _work = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  List<double> _cut(int startMs, int endMs) {
    final ring = _ring;
    if (ring == null) {
      return const [];
    }
    final oldest = math.max(0, _total - _ringSamples);
    final from = math.max(oldest, _clockZero + startMs * _samplesPerMs);
    final end = math.min(_total, _clockZero + endMs * _samplesPerMs);
    final to = math.min(end, from + clipSamples);
    return [for (var i = from; i < to; i++) ring[i % _ringSamples]];
  }

  Future<int?> _score(int speaker, List<double> clip, int generation) async {
    if (generation != _generation) {
      return _owner;
    }
    final pending = _pending.putIfAbsent(speaker, () => <double>[])
      ..addAll(clip);
    if (pending.length < clipSamples) {
      return _owner;
    }
    _pending.remove(speaker);
    final value = await score(pending.sublist(0, clipSamples));
    if (value != null && generation == _generation) {
      (_scores[speaker] ??= []).add(value);
      _owner = _best();
    }
    return _owner;
  }

  /// The best match at or over the bar. One person: two voices the agent
  /// told apart cannot both be the user.
  int? _best() {
    int? best;
    var bestScore = threshold;
    for (final MapEntry(key: speaker, value: scores) in _scores.entries) {
      final mean = scores.reduce((a, b) => a + b) / scores.length;
      if (mean >= bestScore) {
        best = speaker;
        bestScore = mean;
      }
    }
    return best;
  }
}
