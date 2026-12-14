import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:maplibre/maplibre.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Caps / clears MapLibre ambient tile cache (keeps WorldPage mounted).
abstract final class MapAmbientCacheService {
  MapAmbientCacheService._();

  static final _log = Logger('MapAmbientCacheService');
  static bool _capApplied = false;
  static bool _oldCacheChecked = false;

  /// Call once after style load (idempotent).
  static Future<void> applyCap() async {
    if (_capApplied) {
      return;
    }
    if (!_oldCacheChecked) {
      _oldCacheChecked = true;
      unawaited(_deleteOldSdkCache());
    }
    if (!OfflineManager.isSupported) {
      _log.info('OfflineManager unsupported — skip ambient cache cap');
      return;
    }
    try {
      final manager = await OfflineManager.createInstance();
      await manager.setMaximumAmbientCacheSize(
        bytes: MapNativeLayerConstants.ambientCacheMaxBytes,
      );
      manager.dispose();
      _capApplied = true;
      _log.info(
        'Ambient cache capped at '
        '${MapNativeLayerConstants.ambientCacheMaxBytes} bytes',
      );
    } catch (e, st) {
      _log.warning('setMaximumAmbientCacheSize failed', e, st);
    }
  }

  /// MiniApp settle / logout — free tile RAM without destroying the map.
  static Future<void> clearAmbientCache() async {
    if (!OfflineManager.isSupported) {
      return;
    }
    try {
      final manager = await OfflineManager.createInstance();
      await manager.clearAmbientCache();
      manager.dispose();
      _log.info('Ambient cache cleared');
    } catch (e, st) {
      _log.warning('clearAmbientCache failed', e, st);
    }
  }

  /// The tile cache of the MapLibre Android and iOS SDKs that maplibre 0.3
  /// used. maplibre 0.4 caches in `maplibre_native.db` in the app support
  /// directory instead, so after an update the old file is never read or
  /// trimmed again. Deleted when found; nothing else in those folders is
  /// touched.
  static Future<void> _deleteOldSdkCache() async {
    try {
      final support = await getApplicationSupportDirectory();
      final List<FileSystemEntity> old;
      if (Platform.isAndroid) {
        // MapLibre Android: `mbgl-offline.db` in the app's files directory.
        old = [
          for (final suffix in const ['', '-journal', '-wal', '-shm'])
            File('${support.path}/mbgl-offline.db$suffix'),
        ];
      } else if (Platform.isIOS) {
        // MapLibre iOS: Application Support/<bundle id>/.mapbox/cache.db.
        final bundleId = (await PackageInfo.fromPlatform()).packageName;
        if (bundleId.isEmpty) {
          return;
        }
        old = [Directory('${support.path}/$bundleId/.mapbox')];
      } else {
        return;
      }
      for (final entity in old) {
        if (await entity.exists()) {
          await entity.delete(recursive: true);
          _log.info('Deleted the old map tile cache ${entity.path}');
        }
      }
    } catch (e, st) {
      _log.warning('Old map tile cache not deleted', e, st);
    }
  }
}
