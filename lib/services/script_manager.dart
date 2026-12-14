import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/services/package_version_service.dart';

final _log = Logger('ScriptManager');

class ScriptManager {
  static final RegExp _versionLineRe = RegExp(
    r'VERSION\s*=\s*"([0-9a-fA-F]{8,32})"',
  );

  Future<String?> getLocalAppVersion() async {
    // Only the minified file is declared in pubspec.yaml (assets/lua/min/).
    // Searching by 'app_version.lua' finds nothing → falls back to a wrong path
    // → "Unable to load asset" error → pkgHash always treated as mismatch.
    String? path = await _findAssetByBasename('app_version.min.lua');
    path ??= 'assets/lua/min/app_version.min.lua';
    try {
      final text = await rootBundle.loadString(path);
      final match = _versionLineRe.firstMatch(text);
      final version = match?.group(1);
      if (version == null) {
        _log.warning('VERSION not found in $path');
      } else {
        _log.info('Local app_version from $path = $version');
      }
      return version;
    } catch (e) {
      _log.warning('Failed to read $path: $e');
      return null;
    }
  }

  Future<String?> getLocalPkgVersion() async {
    try {
      final commit = await PackageVersionService.getFrameMsgCommit();
      _log.info('Local pkg_version (hardcoded frame_msg) = $commit');
      return commit;
    } catch (e) {
      _log.warning('Failed to get frame_msg commit: $e');
      return null;
    }
  }

  Future<List<ScriptFile>> loadLuaScripts() async {
    final manifestAssets = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets();
    final luaFiles = manifestAssets
        .where((name) => name.endsWith('.lua'))
        .toList();

    final scripts = <ScriptFile>[];
    for (final assetPath in luaFiles) {
      final filename = assetPath.split('/').last;
      try {
        final content = await rootBundle.loadString(assetPath);
        scripts.add(
          ScriptFile(
            filename: filename,
            content: content,
            assetPath: assetPath,
          ),
        );
      } catch (e) {
        _log.warning('Failed to load Lua script asset $assetPath: $e');
        rethrow;
      }
    }

    // Ensure main.lua uploads last
    scripts.sort((a, b) {
      if (a.filename == 'main.lua') return 1;
      if (b.filename == 'main.lua') return -1;
      return 0;
    });
    _log.info('Loaded ${scripts.length} Lua scripts from asset manifest');
    return scripts;
  }

  Future<String?> _findAssetByBasename(String basename) async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest.listAssets();
      final matches = assets
          .where((p) => p.split('/').last == basename)
          .toList();
      if (matches.isNotEmpty) return matches.first;
      final suffix = '/$basename';
      final suffixMatch = assets.firstWhere(
        (p) => p.endsWith(suffix),
        orElse: () => '',
      );
      return suffixMatch.isEmpty ? null : suffixMatch;
    } catch (e) {
      _log.warning('Failed to search asset manifest for $basename: $e');
      return null;
    }
  }
}
