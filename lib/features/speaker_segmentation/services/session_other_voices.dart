import 'dart:math' as math;

import 'package:qlip_sdk/qlip_sdk.dart';

/// Voices of other people heard during one memory-capture session.
///
/// Each offline pipeline run labels speakers `SPEAKER_NN` for that clip only.
/// Passing these voices back as enrolled speakers makes the pipeline return
/// the same `spk_N` id for the same person in every later clip — the SDK's
/// enrollment pattern.
class SessionOtherVoices {
  /// Cap on remembered voices; a new voice past it replaces the one heard
  /// longest ago.
  static const int maxVoices = 16;

  /// A voice embedded from less speech than this is too noisy to remember —
  /// that speaker stays unnamed.
  static const double minSpeechSec = 1.0;

  /// Least recently heard first.
  final List<EnrolledSpeaker> _voices = [];

  List<EnrolledSpeaker> get voices => List.unmodifiable(_voices);

  void reset() {
    _voices.clear();
  }

  /// Stores [vector] (unit-normalised) under [id], dropping the voice heard
  /// longest ago when full. False when [vector] is empty or all zero.
  bool add(String id, List<double> vector) {
    final unit = unitNormalize(vector);
    if (unit == null) {
      return false;
    }
    _voices.removeWhere((v) => v.id == id);
    if (_voices.length >= maxVoices) {
      _voices.removeAt(0);
    }
    _voices.add(EnrolledSpeaker.single(id: id, vector: unit));
    return true;
  }

  /// Marks [id] as just heard, so it is the last to be dropped.
  void touch(String id) {
    final index = _voices.indexWhere((v) => v.id == id);
    if (index < 0 || index == _voices.length - 1) {
      return;
    }
    _voices.add(_voices.removeAt(index));
  }

  /// The saved voice closest to [vector], or null when none is saved.
  ({String id, double score})? bestMatch(List<double> vector) {
    ({String id, double score})? best;
    for (final voice in _voices) {
      final score = cosine(vector, voice.vectors.first);
      if (best == null || score > best.score) {
        best = (id: voice.id, score: score);
      }
    }
    return best;
  }

  static List<double>? unitNormalize(List<double> v) {
    var norm = 0.0;
    for (final x in v) {
      norm += x * x;
    }
    if (v.isEmpty || norm == 0) {
      return null;
    }
    norm = math.sqrt(norm);
    return [for (final x in v) x / norm];
  }

  static double cosine(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) {
      return -1;
    }
    var dot = 0.0;
    var na = 0.0;
    var nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) {
      return -1;
    }
    return dot / (math.sqrt(na) * math.sqrt(nb));
  }
}
