// Regenerates the shipped Lua under assets/lua/min/ from assets/lua/src/.
//
//   dart run tool/strip_lua.dart
//
// main.lua ships comment-free so the whole script set stays well under the
// Halo file-system budget (~100 KB). Only whole-line comments, blank lines
// and indentation are dropped; code and inline comments are byte-identical,
// so the output needs no Lua parser to be safe. The view/layout modules
// keep their existing minified copies; files listed in [modules] are
// stripped the same way as main.lua.
import 'dart:io';

const String srcDir = 'assets/lua/src';
const String minDir = 'assets/lua/min';

/// src path → min path for files stripped by this tool.
const Map<String, String> modules = {
  'main.lua': 'main.lua',
  'view/xp_coin.lua': 'view/xp_coin.min.lua',
  'view/plain_text_view.lua': 'view/plain_text_view.min.lua',
  'view/teleprompter_view.lua': 'view/teleprompter_view.min.lua',
  'layout/teleprompter_layout.lua': 'layout/teleprompter_layout.min.lua',
  'view/captions_view.lua': 'view/captions_view.min.lua',
  'layout/captions_layout.lua': 'layout/captions_layout.min.lua',
};

String strip(String source) {
  final out = StringBuffer();
  for (final raw in source.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('--')) {
      continue;
    }
    out.writeln(line);
  }
  return out.toString();
}

void main() {
  var total = 0;
  for (final entry in modules.entries) {
    final src = File('$srcDir/${entry.key}');
    if (!src.existsSync()) {
      stderr.writeln('missing ${src.path}');
      exitCode = 1;
      return;
    }
    final stripped = strip(src.readAsStringSync());
    final dst = File('$minDir/${entry.value}')..createSync(recursive: true);
    dst.writeAsStringSync(stripped);
    final before = src.lengthSync();
    final after = dst.lengthSync();
    total += after;
    stdout.writeln('${entry.key}: $before → $after bytes');
  }
  stdout.writeln('stripped total: $total bytes');
}
