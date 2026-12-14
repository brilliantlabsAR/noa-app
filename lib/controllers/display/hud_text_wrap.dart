/// On-device Dogica wrap contract (Lua [plain_text_view] mirrors this).
///
/// Halo firmware glyphs are 8px (16px at size 16). HUD cell size is
/// [HaloHudFont] (default 8). Body box is 182×120 on the text HUD
/// (encounter overlay is 146×60 — Lua uses the view's w/h).
import 'package:noa/core/constants/halo_hud_font.dart';

abstract final class HudTextWrap {
  HudTextWrap._();

  static const int textBodyWidth = 182;
  static const int textBodyHeight = 120;
  static const int maxLinesCap = 8;

  static int centeredLineX({
    required int boxX,
    required int boxW,
    required int charCount,
    int? cell,
  }) {
    final glyph = HaloHudFont.firmwareSize(cell ?? HaloHudFont.defaultSize);
    final textW = charCount * glyph;
    return boxX + ((boxW - textW) ~/ 2);
  }

  static int maxColsFor({required int width, int? charW}) {
    final cell = HaloHudFont.clamp(charW ?? HaloHudFont.defaultSize);
    final cols = width ~/ cell;
    if (cols < 1) {
      return 1;
    }
    return cols;
  }

  static int maxLinesFor({required int height, int? charH}) {
    final cell = HaloHudFont.clamp(charH ?? HaloHudFont.defaultSize);
    final lines = height ~/ cell;
    if (lines < 1) {
      return 1;
    }
    if (lines > maxLinesCap) {
      return maxLinesCap;
    }
    return lines;
  }

  /// Word-wrap [text] to [maxCols] × [maxLines]. Overflow clips with `…`.
  static List<String> wrap(
    String text, {
    required int maxCols,
    required int maxLines,
  }) {
    if (text.isEmpty || maxCols < 1 || maxLines < 1) {
      return const [];
    }
    final normalized = text.replaceAll('\n', ' ').trim();
    if (normalized.isEmpty) {
      return const [];
    }

    final lines = <String>[];
    var current = '';
    final tokens = normalized.split(RegExp(r'\s+'));
    var overflow = false;

    void pushLine(String line) {
      if (lines.length >= maxLines) {
        overflow = true;
        return;
      }
      lines.add(line);
    }

    void flushHard(String token) {
      var i = 0;
      while (i < token.length) {
        if (lines.length >= maxLines) {
          overflow = true;
          return;
        }
        final end = i + maxCols;
        if (end >= token.length) {
          pushLine(token.substring(i));
          return;
        }
        pushLine(token.substring(i, end));
        i = end;
      }
    }

    for (final token in tokens) {
      if (lines.length >= maxLines) {
        overflow = true;
        break;
      }
      if (token.length > maxCols) {
        if (current.isNotEmpty) {
          pushLine(current);
          current = '';
        }
        flushHard(token);
        continue;
      }
      if (current.isEmpty) {
        current = token;
        continue;
      }
      if (current.length + 1 + token.length <= maxCols) {
        current = '$current $token';
        continue;
      }
      pushLine(current);
      current = token;
    }
    if (current.isNotEmpty && lines.length < maxLines) {
      lines.add(current);
    } else if (current.isNotEmpty) {
      overflow = true;
    }

    if (overflow && lines.isNotEmpty) {
      final last = lines.last;
      if (last.endsWith('…')) {
        return lines;
      }
      if (last.length >= maxCols) {
        lines[lines.length - 1] = '${last.substring(0, maxCols - 1)}…';
      } else {
        lines[lines.length - 1] = '$last…';
      }
    }
    return lines;
  }
}
