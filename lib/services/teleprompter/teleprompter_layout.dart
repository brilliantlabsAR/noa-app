import 'dart:math' as math;

/// Where Teleprompter text sits on Halo's round 256 x 256 panel, and how it
/// wraps. Mirrors `assets/lua/src/view/teleprompter_view.lua` line for line,
/// so the phone preview and the "next line" button match the glass.
///
/// Dogica is monospaced: every glyph advances by the font size, so a word's
/// x is its column times the size. The block is centred and kept inside the
/// battery ring (inner radius 110, 2 px margin): its corners decide how many
/// columns fit at a given size and line count.
class TeleprompterGeometry {
  const TeleprompterGeometry._({
    required this.fontPx,
    required this.rows,
    required this.cols,
    required this.lineHeight,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  factory TeleprompterGeometry.of({required int fontPx, required int rows}) {
    final font = normalizeFont(fontPx);
    final rowCount = clampRows(font, rows);
    final lineHeight = font + gapFor(font);
    final height = rowCount * lineHeight;
    final half = height / 2;
    final halfWidth = math
        .sqrt(innerRadius * innerRadius - half * half)
        .floor();
    final cols = math.max(
      1,
      math.min(maxBlockWidth ~/ font, (2 * halfWidth) ~/ font),
    );
    final width = cols * font;
    return TeleprompterGeometry._(
      fontPx: font,
      rows: rowCount,
      cols: cols,
      lineHeight: lineHeight,
      x: center - width ~/ 2,
      y: center - height ~/ 2,
      width: width,
      height: height,
    );
  }

  /// Word colours on the glass (Lua READ / CURRENT / AHEAD), RGB.
  static const int readRgb = 0x5A5A5A;
  static const int currentRgb = 0x3C8CFF;
  static const int aheadRgb = 0xFFFFFF;

  static const int panel = 256;
  static const int center = 128;
  static const int innerRadius = 108;
  static const int maxBlockWidth = 192;

  /// Halo `set_font` sizes (multiples of 8), smallest first.
  static const List<int> fontSizes = [8, 16, 24, 32];
  static const int defaultFont = 16;
  static const int defaultRows = 4;
  static const int minRows = 2;

  final int fontPx;
  final int rows;
  final int cols;
  final int lineHeight;
  final int x;
  final int y;
  final int width;
  final int height;

  static int normalizeFont(int? fontPx) {
    return fontSizes.contains(fontPx) ? fontPx! : defaultFont;
  }

  static int maxRows(int fontPx) {
    return switch (normalizeFont(fontPx)) {
      8 => 8,
      16 => 5,
      24 => 4,
      _ => 3,
    };
  }

  static int clampRows(int fontPx, int? rows) {
    return (rows ?? defaultRows).clamp(minRows, maxRows(fontPx));
  }

  static int gapFor(int fontPx) => math.max(4, fontPx ~/ 4);
}

/// One drawn piece of a word: a word longer than a line is split over lines.
class TeleprompterPiece {
  const TeleprompterPiece({
    required this.word,
    required this.text,
    required this.line,
    required this.col,
  });

  /// 0-based word index in the script.
  final int word;
  final String text;

  /// 1-based line, as in Lua.
  final int line;
  final int col;
}

/// Word wrap and scrolling for one script at one [TeleprompterGeometry].
class TeleprompterLayout {
  TeleprompterLayout._(this.geometry, this.pieces, this.lineCount);

  factory TeleprompterLayout.of(
    List<String> words,
    TeleprompterGeometry geometry,
  ) {
    final cols = geometry.cols;
    final pieces = <TeleprompterPiece>[];
    var line = 1;
    var col = 0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.length > cols) {
        if (col > 0) {
          line++;
          col = 0;
        }
        for (var start = 0; start < word.length; start += cols) {
          final end = math.min(word.length, start + cols);
          if (start > 0) {
            line++;
          }
          pieces.add(
            TeleprompterPiece(
              word: i,
              text: word.substring(start, end),
              line: line,
              col: 0,
            ),
          );
          col = end - start;
        }
        continue;
      }
      var need = word.length + (col > 0 ? 1 : 0);
      if (col > 0 && col + need > cols) {
        line++;
        col = 0;
        need = word.length;
      }
      if (col > 0) {
        col++;
      }
      pieces.add(TeleprompterPiece(word: i, text: word, line: line, col: col));
      col += word.length;
    }
    return TeleprompterLayout._(geometry, pieces, words.isEmpty ? 0 : line);
  }

  final TeleprompterGeometry geometry;
  final List<TeleprompterPiece> pieces;
  final int lineCount;

  /// First line of 0-based [word].
  int lineOf(int word) {
    for (final piece in pieces) {
      if (piece.word == word) {
        return piece.line;
      }
    }
    return lineCount;
  }

  /// First visible line when 1-based [currentWord] is highlighted: the
  /// current word sits on the second row, and the last screen never
  /// scrolls past the end.
  int topFor(int currentWord) {
    final line = currentWord > 0 ? lineOf(currentWord - 1) : 1;
    final lastTop = lineCount - geometry.rows + 1;
    return math.max(1, math.min(line - 1, lastTop));
  }

  /// Words read when jumping to the start of the line after the one holding
  /// 1-based [currentWord]; the word count at the last line.
  int nextLineStart(int currentWord, int wordCount) {
    final line = currentWord > 0 && currentWord <= wordCount
        ? lineOf(currentWord - 1)
        : lineCount;
    for (final piece in pieces) {
      if (piece.line > line && piece.word > currentWord - 1) {
        return piece.word;
      }
    }
    return wordCount;
  }
}
