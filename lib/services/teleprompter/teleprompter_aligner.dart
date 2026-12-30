import 'dart:math' as math;

import 'package:noa/services/teleprompter/teleprompter_script.dart';

/// Where the running transcript has reached in the script.
typedef TeleprompterAlignment = ({int read, int score, bool searchedAll});

/// Finds how far into a [TeleprompterScript] the reader has got from the
/// running speech-to-text text.
///
/// Speech-to-text gives no word times and rewrites its open tail, so every
/// update aligns only the last few transcript words against a window of
/// script around the current spot (local alignment, word similarity allows
/// a mis-heard or half-heard word). It moves forward freely, back only a
/// little and only on a strong match, and after several updates with no
/// match it searches the rest of the script (the reader skipped ahead).
class TeleprompterAligner {
  TeleprompterAligner(this.script)
    : _content = [
        for (var i = 0; i < script.length; i++)
          if (script.keys[i].isNotEmpty) i,
      ];

  static const int tailWords = 8;
  static const int windowBack = 4;
  static const int windowAhead = 24;
  static const int minScore = 3;
  static const int searchAllScore = 6;
  static const int missesBeforeSearch = 3;
  static const int maxStepBack = 3;
  static const int stepBackScore = 5;

  static const int _exact = 2;
  static const int _fuzzy = 1;
  static const int _mismatch = -2;
  static const int _gap = -1;

  final TeleprompterScript script;

  /// Script indices of words that have a match key.
  final List<int> _content;

  /// Words read so far: the next word to say is `script.words[read]`.
  int read = 0;

  int _misses = 0;

  /// Updates [read] from the full running [transcript]. Returns the new
  /// alignment when [read] changed, else null.
  TeleprompterAlignment? update(String transcript) {
    final hyp = transcript
        .split(RegExp(r'\s+'))
        .map(TeleprompterScript.matchKey)
        .where((k) => k.isNotEmpty)
        .toList();
    if (hyp.isEmpty || _content.isEmpty) {
      return null;
    }
    final tail = hyp.length > tailWords
        ? hyp.sublist(hyp.length - tailWords)
        : hyp;

    final here = _contentIndexAtOrAfter(read);
    var searchedAll = false;
    var best = _align(
      tail,
      math.max(0, here - windowBack),
      math.min(_content.length, here + windowAhead),
      here,
    );
    if (best == null || best.score < minScore) {
      _misses++;
      if (_misses < missesBeforeSearch) {
        return null;
      }
      searchedAll = true;
      best = _align(tail, here, _content.length, here);
      if (best == null || best.score < searchAllScore) {
        return null;
      }
    }
    _misses = 0;

    final next = _content[best.end] + 1;
    if (next == read) {
      return null;
    }
    if (next < read &&
        (read - next > maxStepBack || best.score < stepBackScore)) {
      return null;
    }
    read = next;
    return (read: next, score: best.score, searchedAll: searchedAll);
  }

  /// First [_content] position whose script index is >= [scriptIndex].
  int _contentIndexAtOrAfter(int scriptIndex) {
    var lo = 0;
    var hi = _content.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_content[mid] < scriptIndex) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Local alignment of [tail] against content `[from, to)`, ending on the
  /// last transcript word (or the one before it, for a garbled last word).
  /// Ties go to the end nearest the current spot.
  ({int end, int score})? _align(
    List<String> tail,
    int from,
    int to,
    int here,
  ) {
    final m = to - from;
    final n = tail.length;
    if (m <= 0) {
      return null;
    }
    var prev = List<int>.filled(m + 1, 0);
    var cur = List<int>.filled(m + 1, 0);
    List<int>? rowBeforeLast;
    for (var i = 1; i <= n; i++) {
      final word = tail[i - 1];
      final isLast = i == n;
      cur[0] = 0;
      for (var j = 1; j <= m; j++) {
        final key = script.keys[_content[from + j - 1]];
        final diag = prev[j - 1] + _similarity(word, key, isLast: isLast);
        final up = prev[j] + _gap;
        final left = cur[j - 1] + _gap;
        cur[j] = math.max(0, math.max(diag, math.max(up, left)));
      }
      if (i == n - 1) {
        rowBeforeLast = List<int>.of(cur);
      }
      final swap = prev;
      prev = cur;
      cur = swap;
    }
    final last = prev;
    var bestEnd = -1;
    var bestScore = 0;
    void consider(List<int> row, int penalty) {
      for (var j = 1; j <= m; j++) {
        final score = row[j] - penalty;
        if (score <= 0 || score < bestScore) {
          continue;
        }
        final nearer =
            bestEnd < 0 ||
            (from + j - 1 - here).abs() < (from + bestEnd - 1 - here).abs();
        if (score > bestScore || nearer) {
          bestScore = score;
          bestEnd = j;
        }
      }
    }

    consider(last, 0);
    if (rowBeforeLast != null) {
      consider(rowBeforeLast, 1);
    }
    if (bestEnd < 0) {
      return null;
    }
    return (end: from + bestEnd - 1, score: bestScore);
  }

  static int _similarity(String hyp, String key, {required bool isLast}) {
    if (hyp == key) {
      return _exact;
    }
    // The open tail may hold half a word ("presen" for "presentation").
    if (isLast && hyp.length >= 3 && key.startsWith(hyp)) {
      return _fuzzy;
    }
    final longest = math.max(hyp.length, key.length);
    if (longest >= 4 && _editDistance(hyp, key) / longest <= 0.3) {
      return _fuzzy;
    }
    return _mismatch;
  }

  static int _editDistance(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (j) => j);
    var cur = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = math.min(
          math.min(prev[j] + 1, cur[j - 1] + 1),
          prev[j - 1] + cost,
        );
      }
      final swap = prev;
      prev = cur;
      cur = swap;
    }
    return prev[b.length];
  }
}
