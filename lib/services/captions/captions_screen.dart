import 'dart:math' as math;

import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';

/// How a caption line is drawn on Halo (byte value on the wire).
enum CaptionLineKind {
  /// A finished sentence (or its translation): white.
  done(0),

  /// Words still being heard: grey, replaced as they change.
  inProgress(1),

  /// The original under a translation: dim.
  original(2);

  const CaptionLineKind(this.wire);
  final int wire;
}

/// One piece of caption text before wrapping (a sentence, a translation, the
/// words in progress).
class CaptionText {
  const CaptionText(this.kind, this.text);

  final CaptionLineKind kind;
  final String text;
}

/// One wrapped line as Halo draws it: printable ASCII, at most `cols` long.
class CaptionLine {
  const CaptionLine(this.kind, this.text);

  final CaptionLineKind kind;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is CaptionLine && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);
}

/// The visible caption screen: the same centred block as the Teleprompter
/// at a size and line count, with only the newest [geometry.rows] lines.
abstract final class CaptionsScreen {
  /// Wraps [texts] (oldest first) and keeps the last rows; text Halo cannot
  /// draw (non-Latin scripts) is dropped by the ASCII fold. Words in
  /// progress with nothing drawable left (Hindi folds to its "?") show
  /// [working] instead, once; other such lines are left out.
  static List<CaptionLine> build(
    List<CaptionText> texts,
    TeleprompterGeometry geometry, {
    String? working,
  }) {
    final lines = <CaptionLine>[];
    for (final text in texts) {
      if (text.text.trim().isNotEmpty && !isDrawable(text.text)) {
        final last = lines.isEmpty ? null : lines.last;
        if (working != null &&
            text.kind == CaptionLineKind.inProgress &&
            last?.text != working) {
          lines.add(CaptionLine(CaptionLineKind.inProgress, working));
        }
        continue;
      }
      for (final line in wrap(text.text, geometry.cols)) {
        lines.add(CaptionLine(text.kind, line));
      }
    }
    final start = math.max(0, lines.length - geometry.rows);
    return lines.sublist(start);
  }

  /// Whether Halo can draw a letter or digit of [text] (not only
  /// punctuation).
  static bool isDrawable(String text) =>
      _letterOrDigit.hasMatch(TeleprompterScript.asciiFold(text));

  static final RegExp _letterOrDigit = RegExp('[A-Za-z0-9]');

  /// [text] folded to ASCII and wrapped at [cols]; a word longer than a line
  /// is split over lines.
  static List<String> wrap(String text, int cols) {
    final words = TeleprompterScript.asciiFold(text)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    final lines = <String>[];
    var current = '';
    for (var word in words) {
      while (word.length > cols) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = '';
        }
        lines.add(word.substring(0, cols));
        word = word.substring(cols);
      }
      if (word.isEmpty) {
        continue;
      }
      if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= cols) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) {
      lines.add(current);
    }
    return lines;
  }
}
