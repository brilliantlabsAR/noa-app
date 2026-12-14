import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:logging/logging.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('ModelUpdateService');

/// Takes Android model updates. From AndroidSDK 0.3 a load never replaces a
/// staged bundle — a moved pin, a new AI pack tag or a route change is only
/// reported ([QlipSdk.updateAvailable]) — so without this an installed
/// model would never change again.
///
/// Runs right before a model's cold start, so the slot being replaced is
/// never loaded. Wi-Fi only: on cellular the installed copy loads and the
/// update waits for the next start on Wi-Fi. A failed transfer leaves the
/// working bundle in place (the SDK verifies before it swaps), and the load
/// goes ahead either way.
abstract final class ModelUpdateService {
  ModelUpdateService._();

  /// [enginesPath] / [startConfig] are exactly what the start will use (an
  /// `aipack://` path with its pack keys, or the HF repo).
  static Future<void> takeBeforeLoad({
    required String modelType,
    required String enginesPath,
    Map<String, dynamic>? startConfig,
  }) async {
    if (!Platform.isAndroid || enginesPath.isEmpty) {
      return;
    }
    final ModelUpdate? update;
    try {
      update = await QlipSdk.updateAvailable(modelType: modelType);
    } catch (e) {
      _log.fine('[MODEL_UPDATE] $modelType check failed: $e');
      return;
    }
    if (update == null) {
      return;
    }
    final what =
        '$modelType/${update.variant} ${update.kind.name} '
        '${update.installed} -> ${update.available}';
    if (!await _onUnmeteredNetwork()) {
      _log.info('[MODEL_UPDATE] $what — waiting for Wi-Fi');
      return;
    }
    _log.info('[MODEL_UPDATE] taking $what');
    final sw = Stopwatch()..start();
    try {
      await QlipSdk.prefetchModel(
        modelType: modelType,
        repoId: enginesPath,
        config: startConfig,
        replaceExisting: true,
      );
      _log.info(
        '[MODEL_UPDATE] $modelType updated in ${sw.elapsedMilliseconds} ms',
      );
    } catch (e) {
      _log.warning(
        '[MODEL_UPDATE] $modelType update failed after '
        '${sw.elapsedMilliseconds} ms — loading the installed copy: $e',
      );
    }
  }

  static Future<bool> _onUnmeteredNetwork() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }
}
